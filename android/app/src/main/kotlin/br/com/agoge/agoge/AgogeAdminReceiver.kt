package br.com.agoge.agoge

import android.app.admin.DeviceAdminReceiver
import android.content.Context
import android.content.Intent

/** Administrador do dispositivo: dificulta a desinstalação (ADR-016). */
class AgogeAdminReceiver : DeviceAdminReceiver() {
    override fun onDisableRequested(context: Context, intent: Intent): CharSequence =
        "Desativar a proteção do Agoge permite desinstalar o app. Pense antes de continuar."

    override fun onDisabled(context: Context, intent: Intent) {
        if (ProtectionStore.enabled(context)) {
            ProtectionStore.markAdminLost(context)
            ProtectionAlerts.lost(context, "A proteção contra desinstalação")
        }
    }
}
