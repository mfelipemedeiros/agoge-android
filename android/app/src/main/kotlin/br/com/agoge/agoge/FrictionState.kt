package br.com.agoge.agoge

/**
 * Espera para desligar a proteção (ADR-016). Usa relógio monotônico
 * (`elapsedRealtime`), imune a mudar a hora do sistema; depois de reiniciar o
 * aparelho cai no relógio de parede, que só vale se não voltou no tempo.
 */
data class FrictionState(
    val requestElapsed: Long, // elapsedRealtime do pedido (ms), -1 = sem pedido
    val requestWall: Long, // currentTimeMillis do pedido
    val bootCount: Int,
) {
    fun hasRequest() = requestElapsed >= 0

    /** Quanto falta (ms) até poder confirmar; `Long.MAX_VALUE` se não há pedido. */
    fun remainingMs(waitMs: Long, nowElapsed: Long, nowWall: Long, nowBootCount: Int): Long {
        if (!hasRequest()) return Long.MAX_VALUE
        val elapsed = if (nowBootCount == bootCount) nowElapsed - requestElapsed else nowWall - requestWall
        if (nowBootCount != bootCount && nowWall < requestWall) return waitMs // relógio voltou: recomeça
        // Relógio de parede adiantado não encurta a espera (só vale o monotônico no mesmo boot).
        return (waitMs - elapsed).coerceAtLeast(0)
    }

    companion object {
        val NONE = FrictionState(-1, 0, 0)
        const val WAIT_MS = 15L * 60 * 1000
        const val PHRASE = "quero desligar a proteção"

        fun phraseOk(input: String) =
            input.trim().lowercase().replace(Regex("\\s+"), " ") == PHRASE
    }
}
