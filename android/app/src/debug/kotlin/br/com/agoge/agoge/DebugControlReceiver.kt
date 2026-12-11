package br.com.agoge.agoge

import android.app.admin.DevicePolicyManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.util.Base64
import android.util.Log

/**
 * Apenas builds debug. Exemplos:
 *   adb shell am broadcast -n br.com.agoge.agoge/.DebugControlReceiver \
 *     -a br.com.agoge.agoge.DEBUG_SNAPSHOT --es json '{"version":1,...}'
 *   ... -a br.com.agoge.agoge.DEBUG_VPN_START   (com `appops set <pkg> ACTIVATE_VPN allow`)
 *   ... -a br.com.agoge.agoge.DEBUG_ENABLE / DEBUG_DISABLE
 */
class DebugControlReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            "br.com.agoge.agoge.DEBUG_SNAPSHOT" -> {
                val json = intent.getStringExtra("b64")?.let { String(Base64.decode(it, Base64.DEFAULT)) }
                    ?: intent.getStringExtra("json").orEmpty()
                Log.i(AgogeAccessibilityService.TAG, "snapshot gravado=${ProtectionStore.setSnapshotJson(context, json)}")
                AgogeAccessibilityService.instance?.recheck()
            }
            "br.com.agoge.agoge.DEBUG_USAGE" -> {
                ProtectionStore.addUsageMs(context, "app", intent.getStringExtra("pkg").orEmpty(),
                    intent.getIntExtra("minutes", 0) * 60_000L)
                AgogeAccessibilityService.instance?.recheck()
            }
            "br.com.agoge.agoge.DEBUG_GRANT" -> {
                // Segundos (negativo = já expirado).
                val sec = intent.getIntExtra("seconds", 0)
                context.getSharedPreferences("agoge_protection", Context.MODE_PRIVATE).edit()
                    .putLong("grant_${intent.getStringExtra("pkg")}", System.currentTimeMillis() + sec * 1000L).apply()
            }
            "br.com.agoge.agoge.DEBUG_RECHECK" -> AgogeAccessibilityService.instance?.recheck()
            "br.com.agoge.agoge.DEBUG_ENABLE" -> ProtectionStore.setEnabled(context, true)
            "br.com.agoge.agoge.DEBUG_DISABLE" -> ProtectionStore.setEnabled(context, false)
            "br.com.agoge.agoge.DEBUG_VPN_START" -> {
                if (VpnService.prepare(context) == null) context.startService(Intent(context, AgogeVpnService::class.java))
                else Log.w(AgogeAccessibilityService.TAG, "VPN exige consentimento do usuario")
            }
            "br.com.agoge.agoge.DEBUG_VPN_STOP" ->
                context.startService(Intent(context, AgogeVpnService::class.java).setAction(AgogeVpnService.ACTION_STOP))
            "br.com.agoge.agoge.DEBUG_ADMIN_REMOVE" ->
                (context.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager)
                    .removeActiveAdmin(ComponentName(context, AgogeAdminReceiver::class.java))
        }
        Log.i(AgogeAccessibilityService.TAG, "debug: ${intent.action}")
    }
}
