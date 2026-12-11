package br.com.agoge.agoge

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SettingsGuardTest {
    private val s = "com.android.settings"

    @Test fun infoDoAppDoAgogeEBrecha() =
        assertTrue(SettingsGuard.isTamperScreen(s, listOf("Agoge", "Abrir", "Forçar parada", "Armazenamento")))

    @Test fun acessibilidadeDoAgogeEBrecha() =
        assertTrue(SettingsGuard.isTamperScreen(s, listOf("Agoge", "Usar Agoge", "Atalho do Agoge")))

    @Test fun vpnDoAgogeEBrecha() =
        assertTrue(SettingsGuard.isTamperScreen(s, listOf("Agoge", "VPN sempre ativa", "Esquecer VPN")))

    @Test fun desinstalarPeloInstaladorEBrecha() =
        assertTrue(SettingsGuard.isTamperScreen("com.google.android.packageinstaller", listOf("Agoge", "Deseja desinstalar este app?")))

    @Test fun outroAppNosAjustesPassa() =
        assertFalse(SettingsGuard.isTamperScreen(s, listOf("Instagram", "Forçar parada", "Desinstalar")))

    @Test fun listaDeAppsPassa() =
        assertFalse(SettingsGuard.isTamperScreen(s, listOf("Apps", "Agoge", "Chrome", "Instagram")))

    @Test fun ativarAdministradorPassa() =
        assertFalse(SettingsGuard.isTamperScreen(s, listOf("Agoge", "Ativar este app de administrador do dispositivo", "Desinstalar app")))

    @Test fun foraDosAjustesPassa() =
        assertFalse(SettingsGuard.isTamperScreen("com.whatsapp", listOf("Agoge", "Desinstalar")))

    @Test fun desconectarVpnPelaNotificacaoEBrecha() =
        assertTrue(SettingsGuard.isTamperScreen("com.android.vpndialogs", listOf("Agoge", "VPN conectada", "Desconectar")))

    @Test fun consentimentoDaVpnPassa() =
        assertFalse(SettingsGuard.isTamperScreen("com.android.vpndialogs", listOf("Solicitação de conexão", "Agoge quer configurar uma conexão VPN", "OK", "Cancelar")))
}
