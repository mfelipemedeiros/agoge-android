package br.com.agoge.agoge

/**
 * VPN em pausa enquanto um banco está na tela (ADR-033). Alguns bancos (Nubank)
 * recusam abrir só de ver a interface `tun0`, mesmo fora da VPN.
 * Navegadores seguem barrados sem a VPN (`blockBrowsersWithoutVpn`), então a
 * pausa não abre sites.
 */
object BankPause {
    /** true = pausar, false = retomar, null = não mexer. */
    fun next(pkg: String, bypass: Set<String>, launchable: Boolean, paused: Boolean): Boolean? = when {
        pkg in bypass -> if (paused) null else true
        // Teclado e janelas sem atividade de launcher não tiram o banco da tela.
        paused && launchable -> false
        else -> null
    }
}
