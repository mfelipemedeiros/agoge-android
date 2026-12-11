package br.com.agoge.agoge

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.VpnService

/** Religa o filtro DNS depois de reiniciar o aparelho ou atualizar o app (se o consentimento já foi dado). */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val snap = ProtectionStore.snapshot(context) ?: return
        if (snap.enabled && snap.vpnEnabled && VpnService.prepare(context) == null) {
            context.startService(Intent(context, AgogeVpnService::class.java))
        }
    }
}
