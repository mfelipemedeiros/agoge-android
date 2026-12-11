package br.com.agoge.agoge

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.os.CountDownTimer
import android.os.SystemClock
import android.util.Log
import android.view.Gravity
import android.graphics.drawable.GradientDrawable
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * Tela de bloqueio nativa (rápida, sem depender do Flutter). Texto neutro, sem
 * nomes de apps adultos (ADR-018). Pornografia não tem botão de desbloqueio.
 */
class BlockActivity : Activity() {

    private var timer: CountDownTimer? = null

    private var focus: AudioFocusRequest? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        silenceBlockedApp()
        render()
    }

    /**
     * Pega o foco de áudio: o vídeo ou a música do app bloqueado para (o Android
     * 14+ não deixa fechar o processo de outro app).
     */
    private fun silenceBlockedApp() {
        if (android.os.Build.VERSION.SDK_INT < 26) return
        val am = getSystemService(AUDIO_SERVICE) as AudioManager
        val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).build())
            .setOnAudioFocusChangeListener { }
            .build()
        am.requestAudioFocus(req)
        focus = req
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent) // singleTask reaproveita a activity
        render()
    }

    private fun render() {
        timer?.cancel()
        val pkg = intent.getStringExtra(EXTRA_PKG).orEmpty()
        val decision = runCatching { Decision.valueOf(intent.getStringExtra(EXTRA_DECISION) ?: "") }
            .getOrDefault(Decision.BLOCK_FOCUS)
        val pad = (24 * resources.displayMetrics.density).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(pad, pad, pad, pad)
            setBackgroundColor(0xFF0A0F14.toInt())
        }
        fun text(s: String, size: Float, color: Int, bottom: Int) = TextView(this).apply {
            text = s; textSize = size; setTextColor(color); gravity = Gravity.CENTER
            setPadding(0, 0, 0, bottom)
        }
        fun button(s: String, enabled: Boolean = true, onClick: () -> Unit) = Button(this).apply {
            text = s; isEnabled = enabled; setOnClickListener { onClick() }
            isAllCaps = false
            textSize = 16f
            stateListAnimator = null
            val primary = s == "Voltar"
            setTextColor(if (primary) 0xFF06141F.toInt() else 0xFFE3EAF2.toInt())
            background = GradientDrawable().apply {
                cornerRadius = pad * 0.66f
                setColor(if (primary) 0xFF7DB9E8.toInt() else 0xFF1A2430.toInt())
            }
            alpha = if (enabled) 1f else 0.5f
            minHeight = (52 * resources.displayMetrics.density).toInt()
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { setMargins(0, pad / 4, 0, pad / 4) }
        }

        val expired = intent.getBooleanExtra(EXTRA_EXPIRED, false)
        val (title, body) = when (decision) {
            Decision.PAUSE -> (if (expired) "O tempo combinado acabou" else "Respire antes de abrir") to
                (minutesLeftText() ?: "Escolha com calma.")
            Decision.BLOCK_BUDGET -> "O tempo de distração de hoje acabou" to
                "Amanhã o limite recomeça. Tudo bem parar por aqui."
            Decision.BLOCK_ADULT -> "Bloqueado" to "Este conteúdo não está disponível. Tudo bem sentir vontade; ela passa."
            Decision.BLOCK_ALWAYS -> "App bloqueado" to "Você bloqueou este app. Para liberar, mude em Proteção → Apps no Agoge."
            Decision.BLOCK_NO_VPN -> "Proteção desligada" to "Ative a proteção do Agoge para usar o navegador."
            Decision.BLOCK_SCHEDULE -> {
                val t = intent.getStringExtra(EXTRA_LOCK_TITLE).orEmpty().ifBlank { "Horário de bloqueio" }
                val end = intent.getIntExtra(EXTRA_LOCK_END, -1)
                val until = if (end >= 0) " até %02d:%02d".format(end / 60 % 24, end % 60) else ""
                t to "Bloqueado$until. Só essenciais e apps liberados."
            }
            else -> "Agora é hora de focar" to "Este app volta quando o foco terminar."
        }
        root.addView(text(title, 26f, 0xFFE3EAF2.toInt(), pad / 4))
        root.addView(text(body, 16f, 0xFF8A9BAE.toInt(), pad))

        when (decision) {
            Decision.PAUSE -> intention(root, pkg, pad, ::text, ::button)
            Decision.BLOCK_FOCUS, Decision.BLOCK_SCHEDULE -> {
                root.addView(button("Voltar") { goHome() })
                val snap = ProtectionStore.snapshot(this)
                val left = (snap?.unlocksPerDay ?: 3) - ProtectionStore.unlocksUsedToday(this)
                if (left > 0) {
                    val need = button("Preciso abrir ($left restantes hoje)", enabled = false) {
                        allow(pkg, 5, countUnlock = true)
                    }
                    root.addView(need)
                    timer = countdown(15, need, "Preciso abrir ($left restantes hoje)")
                }
                // Noite protegida (ADR-031): a madrugada é a hora de mais risco.
                if (intent.getStringExtra(EXTRA_LOCK_TITLE) == "Noite protegida") {
                    root.addView(button("Respirar com calma (SOS)") { openAgoge("/sos") })
                    root.addView(button("Oração da noite") { openAgoge("/igreja/oracoes") })
                }
            }
            Decision.BLOCK_BUDGET -> {
                root.addView(button("Voltar") { goHome() })
                root.addView(button("Respirar um pouco") { openAgoge("/sos") })
            }
            Decision.BLOCK_ADULT -> {
                root.addView(button("Voltar") { goHome() })
                root.addView(button("Preciso de ajuda agora (SOS)") { openAgoge("/sos") })
                root.addView(button("Rezar uma Ave-Maria") { openAgoge("/igreja/oracoes") })
            }
            Decision.BLOCK_NO_VPN -> {
                root.addView(button("Voltar") { goHome() })
                root.addView(button("Ativar proteção") { openAgoge("/protecao") })
            }
            else -> root.addView(button("Voltar") { goHome() })
        }
        setContentView(ScrollView(this).apply {
            isFillViewport = true
            setBackgroundColor(0xFF0A0F14.toInt())
            addView(root)
        })
    }

    /** "Restam N min de distração hoje." (ou null sem limite). */
    private fun minutesLeftText(): String? {
        val left = minutesLeft() ?: return null
        return if (left == 1) "Resta 1 min de distração hoje." else "Restam $left min de distração hoje."
    }

    private fun minutesLeft(): Int? {
        val snap = ProtectionStore.snapshot(this) ?: return null
        return PolicyEvaluator.distractionMinutesLeft(snap, ProtectionStore.usageMinutes(this))
    }

    /**
     * Intenção antes de abrir (ADR-027): para quê, por quanto tempo e uma
     * respiração curta. "Só passar o tempo" e "Estou ansioso" oferecem antes, com
     * calma, uma alternativa; seguir continua possível, sem culpa.
     */
    private fun intention(
        root: LinearLayout,
        pkg: String,
        pad: Int,
        text: (String, Float, Int, Int) -> TextView,
        button: (String, Boolean, () -> Unit) -> Button,
    ) {
        fun reset() {
            while (root.childCount > 2) root.removeViewAt(2)
        }

        fun breatheThenOpen(minutes: Int) {
            reset()
            root.addView(text("Inspire enquanto o círculo cresce, solte devagar enquanto ele diminui.", 15f, 0xFF8A9BAE.toInt(), pad / 2))
            root.addView(breathingCircle(pad))
            val go = button("Abrir por $minutes min", false) { allow(pkg, minutes, countUnlock = false) }
            root.addView(go)
            root.addView(button("Voltar", true) { goHome() })
            timer = countdown(10, go, "Abrir por $minutes min")
        }

        fun chooseMinutes() {
            reset()
            val left = minutesLeft()
            val options = listOf(2, 5, 10).filter { left == null || it <= left }
                .ifEmpty { listOfNotNull(left?.takeIf { it > 0 }) }
            root.addView(text("Por quanto tempo?", 18f, 0xFFE3EAF2.toInt(), pad / 2))
            for (m in options) root.addView(button("$m min", true) { breatheThenOpen(m) })
            root.addView(button("Voltar", true) { goHome() })
        }

        fun offerCalm() {
            ProtectionStore.incImpulses(this)
            reset()
            root.addView(text("Tudo bem sentir isso. Que tal um minuto para você antes?", 17f, 0xFFE3EAF2.toInt(), pad / 2))
            root.addView(button("Respirar com calma", true) { openAgoge("/sos") })
            root.addView(button("Uma oração curta", true) { openAgoge("/igreja/oracoes") })
            root.addView(button("Ver a rotina de agora", true) { openAgoge("/inicio") })
            root.addView(button("Abrir mesmo assim", true) { chooseMinutes() })
            root.addView(button("Voltar", true) { goHome() })
        }

        root.addView(text("Para que você vai abrir?", 18f, 0xFFE3EAF2.toInt(), pad / 2))
        root.addView(button("Responder alguém", true) { chooseMinutes() })
        root.addView(button("Algo específico", true) { chooseMinutes() })
        root.addView(button("Só passar o tempo", true) { offerCalm() })
        root.addView(button("Estou ansioso", true) { offerCalm() })
        root.addView(button("Voltar", true) { goHome() })
    }

    /** Círculo que cresce em 4 s e diminui em 6 s (expiração longa acalma). */
    private fun breathingCircle(pad: Int): View {
        val size = pad * 5
        val circle = View(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(0x557DB9E8)
            }
            layoutParams = LinearLayout.LayoutParams(size, size).apply {
                gravity = Gravity.CENTER_HORIZONTAL
                setMargins(0, pad / 2, 0, pad)
            }
            scaleX = 0.5f
            scaleY = 0.5f
        }
        fun cycle() {
            circle.animate().scaleX(1f).scaleY(1f).setDuration(4_000).withEndAction {
                circle.animate().scaleX(0.5f).scaleY(0.5f).setDuration(6_000).withEndAction {
                    if (!isFinishing) cycle()
                }.start()
            }.start()
        }
        cycle()
        return circle
    }

    private fun countdown(seconds: Int, b: Button, label: String): CountDownTimer =
        object : CountDownTimer(seconds * 1000L, 1000) {
            override fun onTick(ms: Long) { b.text = "$label (${ms / 1000 + 1}s)" }
            override fun onFinish() { b.text = label; b.isEnabled = true; b.alpha = 1f }
        }.also { it.start() }

    private fun allow(pkg: String, minutes: Int, countUnlock: Boolean) {
        ProtectionStore.grant(this, pkg, minutes)
        if (countUnlock) ProtectionStore.incUnlocks(this)
        packageManager.getLaunchIntentForPackage(pkg)?.let {
            startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        finish()
    }

    private fun openAgoge(route: String) {
        startActivity(
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra(MainActivity.EXTRA_ROUTE, route),
        )
        finish()
    }

    @Deprecated("Back também leva à home, nunca de volta ao app bloqueado")
    override fun onBackPressed() = goHome()

    private fun goHome() {
        startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
    }

    override fun onResume() {
        super.onResume()
        val eventTime = intent.getLongExtra(EXTRA_EVENT_TIME, 0L)
        if (eventTime > 0) {
            Log.i(AgogeAccessibilityService.TAG, "tela de bloqueio visivel; evento->tela=${SystemClock.uptimeMillis() - eventTime}ms")
        }
    }

    override fun onDestroy() {
        timer?.cancel()
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            focus?.let { (getSystemService(AUDIO_SERVICE) as AudioManager).abandonAudioFocusRequest(it) }
        }
        super.onDestroy()
    }

    companion object {
        const val EXTRA_PKG = "pkg"
        const val EXTRA_DECISION = "decision"
        const val EXTRA_EVENT_TIME = "event_time"
        const val EXTRA_LOCK_TITLE = "lock_title"
        const val EXTRA_LOCK_END = "lock_end"
        const val EXTRA_EXPIRED = "expired"
    }
}
