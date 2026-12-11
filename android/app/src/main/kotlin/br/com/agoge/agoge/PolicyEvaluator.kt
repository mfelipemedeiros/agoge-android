package br.com.agoge.agoge

/** Resultado da avaliação de um app em primeiro plano. */
enum class Decision { ALLOW, PAUSE, BLOCK_FOCUS, BLOCK_BUDGET, BLOCK_ADULT, BLOCK_NO_VPN, BLOCK_SCHEDULE, BLOCK_ALWAYS }

/** Estado dinâmico necessário para decidir (injetado, para o avaliador ser puro). */
data class PolicyContext(
    val weekday: Int, // 1=seg..7=dom
    val minuteOfDay: Int,
    val vpnActive: Boolean,
    val usedMinutesToday: Map<String, Int>,
    val grantedPackages: Set<String>, // desbloqueio temporário ativo
)

object PolicyEvaluator {

    /** Apps que nenhuma regra pode bloquear (essenciais, ADR-015). */
    val HARDCODED_ESSENTIALS = setOf(
        "br.com.agoge.agoge", "com.android.systemui", "com.android.settings",
        "com.android.phone", "com.android.dialer", "com.google.android.dialer",
        "com.android.emergency", "com.android.mms", "com.google.android.apps.messaging",
        "com.samsung.android.dialer", "com.samsung.android.messaging",
        "com.android.camera", "com.android.camera2", "com.google.android.GoogleCamera",
        "com.android.inputmethod.latin", "com.google.android.inputmethod.latin",
        "com.android.packageinstaller", "com.google.android.packageinstaller",
        // Samsung e utilidades que não podem ficar presas num bloqueio total.
        "com.sec.android.app.camera", "com.samsung.android.honeyboard",
        "com.sec.android.app.clockpackage", "com.google.android.deskclock", "com.android.deskclock",
        "com.samsung.android.incallui",
        "com.android.permissioncontroller", "com.google.android.permissioncontroller",
    )

    private val ADULT_HINTS = listOf("porn", "xxx", "hentai", "xvideos", "xnxx", "redtube", "onlyfans", "nsfw", "camsoda", "chaturbate")

    /** Heurística por nome de pacote para apps novos suspeitos (bloqueados até revisão). */
    fun looksAdult(pkg: String): Boolean {
        val p = pkg.lowercase()
        return ADULT_HINTS.any { p.contains(it) }
    }

    /** Blocos da rotina em vigor agora (podem se sobrepor). */
    fun liveBlocks(snap: Snapshot, weekday: Int, minute: Int): List<ScheduleBlock> {
        val yesterday = if (weekday == 1) 7 else weekday - 1
        return snap.schedule.filter { b ->
            if (b.end > b.start) b.appliesTo(weekday) && minute >= b.start && minute < b.end
            else (b.appliesTo(weekday) && minute >= b.start) || (b.appliesTo(yesterday) && minute < b.end)
        }
    }

    /** Bloco da rotina em vigor (o que começou por último, como no Dart): define o modo. */
    fun liveBlock(snap: Snapshot, weekday: Int, minute: Int): ScheduleBlock? =
        liveBlocks(snap, weekday, minute).maxByOrNull { it.start }

    /** Bloqueio de horário em vigor: o mais forte entre os blocos ativos. */
    data class LockState(val lock: String, val allow: Set<String>, val block: ScheduleBlock)

    private fun lockRank(l: String?) = when (l) { "tudo" -> 2; "distracoes" -> 1; else -> 0 }

    fun activeLock(snap: Snapshot, weekday: Int, minute: Int): LockState? {
        val live = liveBlocks(snap, weekday, minute)
        val rank = live.maxOfOrNull { lockRank(it.lock) } ?: 0
        if (rank == 0) return null
        val top = live.filter { lockRank(it.lock) == rank }
        return LockState(top.first().lock!!, top.flatMap { it.allow }.toSet(), top.first())
    }

    /** Modo efetivo agora: bloco atual força Foco/Dormir/Descanso; senão o manual. */
    fun effectiveMode(snap: Snapshot, weekday: Int, minute: Int): String {
        val live = liveBlock(snap, weekday, minute)
        return when (live?.kind) {
            "dormir" -> "dormir"
            "foco", "treino", "oracao" -> "foco"
            "descanso" -> "descanso"
            else -> snap.manualMode
        }
    }

    fun evaluate(snap: Snapshot?, pkg: String, ctx: PolicyContext, extraEssentials: Set<String> = emptySet()): Decision {
        if (pkg in HARDCODED_ESSENTIALS || pkg in extraEssentials) return Decision.ALLOW
        if (snap == null) return Decision.ALLOW // falha aberta; adulto/navegador tratados pelo chamador
        if (!snap.enabled) return Decision.ALLOW
        val rule = snap.rule(pkg)
        if (rule?.category == "adulto" || (rule == null && looksAdult(pkg))) return Decision.BLOCK_ADULT // sempre, sem desbloqueio
        if (rule?.category == "bloqueado") return Decision.BLOCK_ALWAYS // escolhido pelo usuário, sem "Preciso abrir"
        val granted = pkg in ctx.grantedPackages
        val browser =
            if (snap.vpnEnabled && snap.blockBrowsersWithoutVpn && !ctx.vpnActive) Decision.BLOCK_NO_VPN
            else Decision.ALLOW
        // Bloqueio do horário (ADR-024).
        val lock = activeLock(snap, ctx.weekday, ctx.minuteOfDay)
        if (lock?.lock == "tudo" && rule?.category != "essencial") {
            if (pkg in lock.allow) return if (rule?.category == "navegador") browser else Decision.ALLOW
            return if (granted) Decision.ALLOW else Decision.BLOCK_SCHEDULE
        }
        if (lock?.lock == "distracoes" && rule?.category == "distracao" && !granted) return Decision.BLOCK_FOCUS
        if (rule == null) return Decision.ALLOW
        val mode = effectiveMode(snap, ctx.weekday, ctx.minuteOfDay)
        return when (rule.category) {
            "essencial" -> Decision.ALLOW
            "navegador" -> browser
            "distracao" -> {
                if (pkg in ctx.grantedPackages) return Decision.ALLOW
                val budget = rule.budgetMinutes
                if (budget != null && (ctx.usedMinutesToday[pkg] ?: 0) >= budget) return Decision.BLOCK_BUDGET
                if (mode == "foco" || mode == "dormir") return Decision.BLOCK_FOCUS
                // Normal e Descanso: pausa com intenção dentro do limite diário somado (ADR-027).
                if (snap.distractionBudget > 0 && distractionMinutes(snap, ctx.usedMinutesToday) >= snap.distractionBudget) {
                    return Decision.BLOCK_BUDGET
                }
                Decision.PAUSE
            }
            else -> Decision.ALLOW
        }
    }

    /**
     * As distrações estão bloqueadas agora? (horário de bloqueio, Foco/Dormir ou
     * limite diário esgotado). Usado pela VPN para barrar os sites delas (ADR-030).
     * Um tempo combinado ativo de alguma distração libera os sites também.
     */
    fun distractionsBlockedNow(snap: Snapshot?, ctx: PolicyContext): Boolean {
        if (snap == null || !snap.enabled) return false
        val distractions = snap.rules.filter { it.category == "distracao" }.map { it.pkg }
        if (distractions.any { it in ctx.grantedPackages }) return false
        val lock = activeLock(snap, ctx.weekday, ctx.minuteOfDay)?.lock
        if (lock == "tudo" || lock == "distracoes") return true
        val mode = effectiveMode(snap, ctx.weekday, ctx.minuteOfDay)
        if (mode == "foco" || mode == "dormir") return true
        return snap.distractionBudget > 0 && distractionMinutes(snap, ctx.usedMinutesToday) >= snap.distractionBudget
    }

    /** Minutos de hoje somados dos apps marcados como distração. */
    fun distractionMinutes(snap: Snapshot, used: Map<String, Int>): Int =
        snap.rules.filter { it.category == "distracao" }.sumOf { used[it.pkg] ?: 0 }

    /** Minutos restantes no limite das distrações; `null` = sem limite. */
    fun distractionMinutesLeft(snap: Snapshot, used: Map<String, Int>): Int? =
        if (snap.distractionBudget <= 0) null
        else maxOf(0, snap.distractionBudget - distractionMinutes(snap, used))

    /** Vídeo curto: BLOCK sempre; FOCUS só em Foco/Dormir; LIMIT até estourar o orçamento. */
    fun shortFormBlocked(snap: Snapshot?, pkg: String, ctx: PolicyContext, usedShortMinutes: Int): Boolean {
        if (snap == null || !snap.enabled) return false
        val s = snap.shortForm(pkg) ?: return false
        val mode = effectiveMode(snap, ctx.weekday, ctx.minuteOfDay)
        return when (s.mode) {
            "block" -> true
            "focus" -> mode == "foco" || mode == "dormir"
            "limit" -> mode == "foco" || mode == "dormir" || usedShortMinutes >= s.limitMinutes
            else -> false
        }
    }
}
