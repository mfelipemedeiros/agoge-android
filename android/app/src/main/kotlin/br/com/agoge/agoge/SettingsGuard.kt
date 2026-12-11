package br.com.agoge.agoge

import java.text.Normalizer

/**
 * Fecha brechas nos Ajustes do sistema (ADR-030): com a proteção ligada, as
 * telas que desligam o Agoge por fora (acessibilidade do Agoge, informações do
 * app com forçar parada/limpar dados/desinstalar, VPN do Agoge e administrador)
 * são fechadas com uma explicação. O caminho para desligar é Proteção → Desligar
 * (espera de 15 min). O restante dos Ajustes continua livre.
 */
object SettingsGuard {
    val PACKAGES = setOf(
        "com.android.settings",
        "com.samsung.android.settings",
        "com.android.packageinstaller",
        "com.google.android.packageinstaller",
        "com.google.android.permissioncontroller",
        "com.android.vpndialogs", // "Desconectar" na notificação da VPN
    )

    /** Ações que desligam ou removem o Agoge (comparadas sem acento e em minúsculas). */
    private val DANGER = listOf(
        // informações do app / armazenamento / desinstalação
        "forcar parada", "forcar interrupcao", "force stop",
        "limpar armazenamento", "limpar dados", "apagar dados", "clear storage", "clear data",
        "desinstalar", "uninstall",
        // acessibilidade do Agoge
        "usar agoge", "use agoge", "atalho do agoge", "agoge shortcut",
        // VPN do Agoge
        "esquecer vpn", "forget vpn", "desconectar", "disconnect",
        // administrador do dispositivo
        "desativar este app", "deactivate this", "remover administrador",
    )

    /** Telas de ativação: deixam passar (ligar a proteção nunca é barrado). */
    private val SAFE = listOf("ativar este app de administrador", "activate this device admin")

    private fun norm(s: String) =
        Normalizer.normalize(s, Normalizer.Form.NFD).replace(Regex("\\p{Mn}+"), "").lowercase()

    /** `true` se a tela (textos visíveis de [pkg]) é uma brecha para desligar o Agoge. */
    fun isTamperScreen(pkg: String, texts: List<String>, appLabel: String = "Agoge"): Boolean {
        if (pkg !in PACKAGES) return false
        val all = texts.map(::norm)
        val label = norm(appLabel)
        if (all.none { it.contains(label) }) return false
        if (all.any { t -> SAFE.any { t.contains(it) } }) return false
        return all.any { t -> DANGER.any { t.contains(it) } }
    }
}
