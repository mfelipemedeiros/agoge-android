package br.com.agoge.agoge

import android.accessibilityservice.AccessibilityService
import android.app.ActivityManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Telephony
import android.telecom.TelecomManager
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.inputmethod.InputMethodManager
import android.widget.Toast
import java.util.Calendar

/**
 * Detecta o app em primeiro plano e aplica a política (ADR-015): bloqueio de
 * apps, pausa, orçamento de uso e vídeos curtos (Shorts/Reels). Só lê nomes de
 * pacote e ids/textos de nós; nada sai do aparelho.
 */
class AgogeAccessibilityService : AccessibilityService() {

    private var curPkg: String? = null
    private var curSince = 0L
    private var lastShortCheck = 0L
    private var lastShortSeen = 0L
    private val recentBlocks = ArrayDeque<Long>() // circuit breaker
    private var breakerUntil = 0L
    private var essentialsAt = 0L
    private var essentialsCache: Set<String> = emptySet()
    private val main = Handler(Looper.getMainLooper())

    /**
     * Reavalia o app em primeiro plano a cada [TICK_MS] (ADR-027): o horário pode
     * começar, o limite pode acabar e o tempo combinado pode expirar com o app
     * aberto, sem nenhuma troca de janela.
     */
    private val tick = object : Runnable {
        override fun run() {
            try {
                recheck()
            } catch (e: Exception) {
                Log.w(TAG, "tique falhou", e)
            }
            main.postDelayed(this, TICK_MS)
        }
    }

    /** Ids de view da janela atual, para descobrir regras de vídeo curto (modo diagnóstico). */
    fun dumpIds(): List<String> {
        val root = rootInActiveWindow ?: return emptyList()
        val pkg = root.packageName?.toString().orEmpty()
        val ids = collect(root).mapNotNull { it.viewId?.substringAfter(":id/") }.distinct().sorted()
        root.recycle()
        return listOf("pacote: $pkg") + ids
    }

    /** Conta desbloqueios (só o número por dia, ADR-032). USER_PRESENT não chega a receivers do manifesto. */
    private val unlockReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            if (i.action == Intent.ACTION_USER_PRESENT) ProtectionStore.incScreenUnlocks(c)
        }
    }
    private var unlockRegistered = false

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        if (!unlockRegistered) {
            registerReceiver(unlockReceiver, IntentFilter(Intent.ACTION_USER_PRESENT))
            unlockRegistered = true
        }
        ProtectionStore.clearA11yLost(this)
        main.removeCallbacks(tick)
        main.postDelayed(tick, TICK_MS)
        Log.i(TAG, "acessibilidade conectada")
    }

    /** Conta o uso e decide de novo para o app atual (tique ou snapshot novo). */
    fun recheck() {
        // A janela ativa é a fonte mais confiável (um evento pode ter se perdido,
        // ex.: logo depois de o serviço ligar).
        val active = try { rootInActiveWindow?.packageName?.toString() } catch (_: Exception) { null }
        if (active != null && active != curPkg && active !in IGNORED) {
            flushUsage()
            curPkg = active
            curSince = SystemClock.uptimeMillis()
        }
        val pkg = curPkg ?: return
        vpnForeground(pkg)
        val interactive = (getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive
        if (!interactive) {
            curSince = SystemClock.uptimeMillis() // tela apagada não conta como uso
            return
        }
        flushUsage()
        if (pkg in SettingsGuard.PACKAGES) guardSettings(null)
        if (pkg == packageName || pkg in IGNORED) return
        enforce(pkg, SystemClock.uptimeMillis(), fromTick = true)
    }

    override fun onUnbind(intent: Intent?): Boolean {
        instance = null
        if (unlockRegistered) {
            try { unregisterReceiver(unlockReceiver) } catch (_: Exception) {}
            unlockRegistered = false
        }
        main.removeCallbacks(tick)
        main.removeCallbacks(guardLater)
        main.removeCallbacks(guardSlow)
        flushUsage()
        if (ProtectionStore.enabled(this)) {
            ProtectionStore.markA11yLost(this)
            ProtectionAlerts.lost(this, "O bloqueio de apps")
        }
        return super.onUnbind(intent)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        val pkg = event.packageName?.toString() ?: return
        if (pkg in SettingsGuard.PACKAGES) {
            if (event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
                // Ajustes abrindo a frio pode levar segundos para mostrar o conteúdo.
                guardPolls = 15 // até ~15 s: Ajustes a frio pode levar 5 s para mostrar o texto
                main.removeCallbacks(guardSlow)
                main.postDelayed(guardSlow, 1_000)
            }
            guardSettings(pkg)
        }
        when (event.eventType) {
            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED -> onWindow(pkg, event.eventTime)
            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> maybeShortForm(pkg)
        }
    }

    private fun ctx(pkg: String? = null): PolicyContext {
        val cal = Calendar.getInstance()
        val wd = (cal.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1 // Calendar: dom=1 -> 7, seg=2 -> 1
        val snap = ProtectionStore.snapshot(this)
        val pkgs = (snap?.rules?.map { it.pkg } ?: emptyList()) + listOfNotNull(pkg)
        return PolicyContext(
            weekday = wd,
            minuteOfDay = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE),
            vpnActive = AgogeVpnService.running,
            usedMinutesToday = ProtectionStore.usageMinutes(this),
            grantedPackages = ProtectionStore.grantedPackages(this, pkgs),
        )
    }

    private fun onWindow(pkg: String, eventTime: Long) {
        if (pkg in IGNORED) return
        if (pkg != curPkg) {
            flushUsage()
            curPkg = pkg
            curSince = SystemClock.uptimeMillis()
        }
        // Antes de decidir: sair de um banco religa a VPN, e o navegador vê o filtro ativo.
        vpnForeground(pkg)
        if (pkg == packageName) return
        enforce(pkg, eventTime, fromTick = false)
    }

    private fun vpnForeground(pkg: String) {
        val vpn = AgogeVpnService.instance ?: return
        val launchable = pkg == packageName || packageManager.getLaunchIntentForPackage(pkg) != null
        vpn.onForeground(pkg, launchable)
    }

    private fun enforce(pkg: String, eventTime: Long, fromTick: Boolean) {
        val now = SystemClock.uptimeMillis()
        if (now < breakerUntil) return
        val snap = ProtectionStore.snapshot(this)
        val ctx = ctx(pkg)
        var decision = PolicyEvaluator.evaluate(snap, pkg, ctx, essentials())
        // Bloqueio total só vale para apps abríveis pela gaveta: diálogos do sistema,
        // chamadas e telas de permissão (sem atividade de launcher) passam.
        if (decision == Decision.BLOCK_SCHEDULE && packageManager.getLaunchIntentForPackage(pkg) == null) {
            decision = Decision.ALLOW
        }
        if (decision == Decision.ALLOW && ProtectionStore.enabled(this) &&
            PolicyEvaluator.looksAdult(pkg) && pkg !in essentials()) {
            decision = Decision.BLOCK_ADULT // heurística para apps novos suspeitos
        }
        if (decision == Decision.ALLOW) return
        if (tripBreaker(now)) return
        // A tela de bloqueio cobre o app (não usar GLOBAL_ACTION_HOME antes: depois do
        // Home o Android segura aberturas de tela por alguns segundos). Se o app
        // estava em uso ou o bloqueio é de verdade, ele é fechado em seguida.
        val close = fromTick || decision != Decision.PAUSE
        startActivity(
            Intent(this, BlockActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra(BlockActivity.EXTRA_PKG, pkg)
                .putExtra(BlockActivity.EXTRA_DECISION, decision.name)
                .putExtra(BlockActivity.EXTRA_LOCK_TITLE, snap?.let { PolicyEvaluator.activeLock(it, ctx.weekday, ctx.minuteOfDay)?.block?.title })
                .putExtra(BlockActivity.EXTRA_LOCK_END, snap?.let { PolicyEvaluator.activeLock(it, ctx.weekday, ctx.minuteOfDay)?.block?.end } ?: -1)
                .putExtra(BlockActivity.EXTRA_EVENT_TIME, eventTime)
                .putExtra(BlockActivity.EXTRA_EXPIRED, fromTick && ProtectionStore.grantExpiredRecently(this, pkg)),
        )
        if (close) main.postDelayed({ kill(pkg) }, KILL_DELAY_MS)
        Log.i(TAG, "bloqueio: ${decision.name}; tique=$fromTick; evento->acao=${now - eventTime}ms")
    }

    /**
     * Fecha o processo do app bloqueado (já em segundo plano atrás da tela de
     * bloqueio). No Android 14+ o sistema só deixa um app fechar os próprios
     * processos: lá o app vai para segundo plano, perde o áudio (a tela de
     * bloqueio pega o foco de áudio) e é barrado sempre que voltar.
     */
    private fun kill(pkg: String) {
        if (android.os.Build.VERSION.SDK_INT >= 34) return
        try {
            (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).killBackgroundProcesses(pkg)
        } catch (e: Exception) {
            Log.w(TAG, "não foi possível fechar $pkg", e)
        }
    }

    /** Muitos bloqueios em poucos segundos = algo errado: recua por 60 s (ADR-015). */
    private fun tripBreaker(now: Long): Boolean {
        recentBlocks.addLast(now)
        while (recentBlocks.isNotEmpty() && now - recentBlocks.first() > 10_000) recentBlocks.removeFirst()
        if (recentBlocks.size > 8) {
            breakerUntil = now + 60_000
            recentBlocks.clear()
            Log.w(TAG, "circuit breaker: bloqueios pausados por 60s")
            return true
        }
        return false
    }

    private fun flushUsage() {
        val p = curPkg ?: return
        ProtectionStore.addUsageMs(this, "app", p, SystemClock.uptimeMillis() - curSince)
        curSince = SystemClock.uptimeMillis()
    }

    // ----- brechas nos Ajustes (ADR-030) -----------------------------------

    private var lastGuardCheck = 0L
    private var lastGuardToast = 0L

    /** Checagem final depois da rajada de eventos: telas em Compose carregam o texto depois. */
    private val guardLater = Runnable { guardSettings(null) }
    private var guardPolls = 0
    private val guardSlow: Runnable = object : Runnable {
        override fun run() {
            guardSettings(null)
            if (--guardPolls > 0) main.postDelayed(this, 1_000)
        }
    }

    private fun guardSettings(pkg: String?) {
        if (!ProtectionStore.enabled(this)) return
        val now = SystemClock.uptimeMillis()
        if (pkg != null) {
            main.removeCallbacks(guardLater)
            main.postDelayed(guardLater, 500)
            if (now - lastGuardCheck < 300) return
        }
        lastGuardCheck = now
        val root = rootInActiveWindow ?: return
        val active = root.packageName?.toString() ?: return
        val texts = collect(root).flatMap { listOfNotNull(it.text, it.description) }
        if (!SettingsGuard.isTamperScreen(active, texts)) return
        performGlobalAction(GLOBAL_ACTION_BACK)
        // Durante a animação de abertura o Android pode cancelar o "voltar": confere de novo.
        main.removeCallbacks(guardLater)
        main.postDelayed(guardLater, 800)
        if (now - lastGuardToast > 4_000) {
            lastGuardToast = now
            Toast.makeText(this, "Para desligar a proteção, use o Agoge: Proteção → Desligar (espera de 15 min).",
                Toast.LENGTH_LONG).show()
        }
        Log.i(TAG, "brecha nos ajustes fechada")
    }

    // ----- vídeos curtos ----------------------------------------------------

    private fun maybeShortForm(pkg: String) {
        val snap = ProtectionStore.snapshot(this) ?: return
        val detector = snap.detectors.firstOrNull { it.pkg == pkg } ?: return
        if (snap.shortForm(pkg) == null || !snap.enabled) return
        val now = SystemClock.uptimeMillis()
        if (now - lastShortCheck < 300) return
        lastShortCheck = now
        val root = rootInActiveWindow ?: return
        val nodes = collect(root)
        root.recycle()
        if (!ShortFormEngine.isShortForm(detector, nodes)) {
            lastShortSeen = 0
            return
        }
        // Conta o tempo assistindo (orçamento do modo Limitar).
        if (lastShortSeen != 0L) ProtectionStore.addUsageMs(this, "short", pkg, minOf(now - lastShortSeen, 5_000))
        lastShortSeen = now
        val used = ProtectionStore.usageMinutes(this, "short")[pkg] ?: 0
        if (PolicyEvaluator.shortFormBlocked(snap, pkg, ctx(), used)) {
            performGlobalAction(GLOBAL_ACTION_BACK)
            lastShortSeen = 0
            Log.i(TAG, "video curto bloqueado em $pkg")
        }
    }

    private fun collect(root: AccessibilityNodeInfo): List<NodeInfo> {
        val out = ArrayList<NodeInfo>()
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        while (queue.isNotEmpty() && out.size < 400) {
            val n = queue.removeFirst()
            out.add(NodeInfo(n.viewIdResourceName, n.text?.toString(), n.contentDescription?.toString()))
            for (i in 0 until n.childCount) n.getChild(i)?.let { queue.add(it) }
        }
        return out
    }

    // ----- essenciais dinâmicos --------------------------------------------

    private fun essentials(): Set<String> {
        val now = SystemClock.uptimeMillis()
        if (now - essentialsAt < 60_000 && essentialsCache.isNotEmpty()) return essentialsCache
        val s = HashSet<String>()
        try {
            (getSystemService(Context.TELECOM_SERVICE) as TelecomManager).defaultDialerPackage?.let { s.add(it) }
            Telephony.Sms.getDefaultSmsPackage(this)?.let { s.add(it) }
            (getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager).enabledInputMethodList
                .forEach { s.add(it.packageName) }
            packageManager.resolveActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0)
                ?.activityInfo?.packageName?.let { s.add(it) }
        } catch (_: Exception) {
        }
        essentialsCache = s
        essentialsAt = now
        return s
    }

    override fun onInterrupt() = Unit

    companion object {
        const val TAG = "AgogeProtecao"
        const val TICK_MS = 15_000L
        const val KILL_DELAY_MS = 1_200L
        @Volatile var instance: AgogeAccessibilityService? = null
        private val IGNORED = setOf("com.android.systemui", "android")
    }
}
