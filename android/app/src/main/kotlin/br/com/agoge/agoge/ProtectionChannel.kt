package br.com.agoge.agoge

import android.app.Activity
import android.app.KeyguardManager
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.net.VpnService
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Ponte Dart<->Android da proteção: status, snapshot, VPN, admin, fricção e autenticação. */
class ProtectionChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private var pendingVpn: MethodChannel.Result? = null
    private var pendingAuth: MethodChannel.Result? = null

    init {
        MethodChannel(messenger, NAME).setMethodCallHandler(this)
    }

    private val ctx: Context get() = activity.applicationContext

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(status())
            "getSnapshot" -> result.success(ProtectionStore.snapshotJson(ctx))
            "impulsesToday" -> result.success(ProtectionStore.impulsesToday(ctx))
            "setSnapshot" -> {
                val json = call.argument<String>("json") ?: return result.error("arg", "json", null)
                val ok = ProtectionStore.setSnapshotJson(ctx, json)
                AgogeAccessibilityService.instance?.recheck() // regra nova vale já
                AgogeVpnService.instance?.refreshBypass() // bancos fora da VPN (ADR-033)
                result.success(ok)
            }
            "openAccessibilitySettings" -> open(Settings.ACTION_ACCESSIBILITY_SETTINGS, result)
            "openNotificationAccessSettings" -> open("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS", result)
            "openAppDetails" -> {
                activity.startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${activity.packageName}")),
                )
                result.success(true)
            }
            "requestBatteryUnrestricted" -> {
                // Diálogo do sistema (não passa pelas Informações do app, fechadas pelo guarda).
                try {
                    activity.startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                        Uri.parse("package:${activity.packageName}")))
                } catch (_: Exception) {
                    activity.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                }
                result.success(true)
            }
            "requestAdmin" -> {
                activity.startActivity(
                    Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN)
                        .putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, adminComponent())
                        .putExtra(DevicePolicyManager.EXTRA_ADD_EXPLANATION,
                            "Impede desinstalar o Agoge sem antes desativar esta proteção."),
                )
                result.success(true)
            }
            "startVpn" -> startVpn(result)
            "stopVpn" -> {
                // Só com a proteção desligada pela fricção (ADR-016).
                if (ProtectionStore.enabled(ctx)) result.success(false) else {
                    ctx.startService(Intent(ctx, AgogeVpnService::class.java).setAction(AgogeVpnService.ACTION_STOP))
                    result.success(true)
                }
            }
            "friction" -> result.success(frictionMap())
            "requestDisable" -> { ProtectionStore.requestDisable(ctx); result.success(frictionMap()) }
            "cancelDisable" -> { ProtectionStore.cancelDisable(ctx); result.success(frictionMap()) }
            "confirmDisable" -> {
                val phrase = call.argument<String>("phrase").orEmpty()
                val ok = FrictionState.phraseOk(phrase) && ProtectionStore.remainingMs(ctx) == 0L
                if (ok) {
                    ProtectionStore.setEnabled(ctx, false)
                    ProtectionStore.cancelDisable(ctx)
                }
                result.success(ok)
            }
            "enable" -> { ProtectionStore.setEnabled(ctx, true); result.success(true) }
            "authenticate" -> authenticate(result)
            "usageToday" -> result.success(ProtectionStore.usageMinutes(ctx))
            "shortUsageToday" -> result.success(ProtectionStore.usageMinutes(ctx, "short"))
            "digest" -> result.success(ProtectionStore.digest(ctx))
            "unlockHistory" -> result.success(ProtectionStore.screenUnlockHistory(ctx))
            "setGrayscale" -> result.success(setGrayscale(call.argument<Boolean>("on") == true))
            "dumpIds" -> result.success(AgogeAccessibilityService.instance?.dumpIds() ?: emptyList<String>())
            else -> result.notImplemented()
        }
    }

    private fun adminComponent() = ComponentName(ctx, AgogeAdminReceiver::class.java)

    private fun open(action: String, result: MethodChannel.Result) {
        activity.startActivity(Intent(action))
        result.success(true)
    }

    private fun status(): Map<String, Any?> {
        val enabledServices = Settings.Secure.getString(ctx.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES).orEmpty()
        val accessibility = enabledServices.contains("${ctx.packageName}/")
        val listeners = Settings.Secure.getString(ctx.contentResolver, "enabled_notification_listeners").orEmpty()
        val dpm = ctx.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
        return mapOf(
            "protectionEnabled" to ProtectionStore.enabled(ctx),
            "accessibility" to accessibility,
            "vpnActive" to AgogeVpnService.running,
            "vpnConsent" to (VpnService.prepare(ctx) == null),
            "admin" to dpm.isAdminActive(adminComponent()),
            "notificationAccess" to listeners.contains(ctx.packageName),
            "privateDnsMode" to Settings.Global.getString(ctx.contentResolver, "private_dns_mode"),
            "a11yLostAt" to ProtectionStore.a11yLostAt(ctx),
            "vpnLostAt" to ProtectionStore.vpnLostAt(ctx),
            "adminLostAt" to ProtectionStore.adminLostAt(ctx),
            "batteryUnrestricted" to (ctx.getSystemService(Context.POWER_SERVICE) as PowerManager)
                .isIgnoringBatteryOptimizations(ctx.packageName),
        )
    }

    private fun frictionMap(): Map<String, Any> {
        val rem = ProtectionStore.remainingMs(ctx)
        return mapOf("requested" to (rem >= 0), "remainingMs" to rem, "waitMs" to FrictionState.WAIT_MS)
    }

    private fun startVpn(result: MethodChannel.Result) {
        val consent = VpnService.prepare(activity)
        if (consent == null) {
            ctx.startService(Intent(ctx, AgogeVpnService::class.java))
            result.success(true)
        } else {
            pendingVpn = result
            activity.startActivityForResult(consent, REQ_VPN)
        }
    }

    private fun authenticate(result: MethodChannel.Result) {
        val km = ctx.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (!km.isDeviceSecure) return result.success(true) // sem bloqueio de tela: só a espera protege
        val intent = km.createConfirmDeviceCredentialIntent("Agoge", "Confirme para abrir os ajustes de proteção")
        if (intent == null) return result.success(true)
        pendingAuth = result
        activity.startActivityForResult(intent, REQ_AUTH)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        when (requestCode) {
            REQ_VPN -> {
                if (resultCode == Activity.RESULT_OK) ctx.startService(Intent(ctx, AgogeVpnService::class.java))
                pendingVpn?.success(resultCode == Activity.RESULT_OK); pendingVpn = null
            }
            REQ_AUTH -> { pendingAuth?.success(resultCode == Activity.RESULT_OK); pendingAuth = null }
            else -> return false
        }
        return true
    }

    companion object {
        const val NAME = "br.com.agoge/protection"
        private const val REQ_VPN = 4301
        private const val REQ_AUTH = 4302
    }

    /** Escala de cinza do sistema. Exige WRITE_SECURE_SETTINGS (concedida uma vez via adb). */
    private fun setGrayscale(on: Boolean): Boolean = try {
        val r = ctx.contentResolver
        android.provider.Settings.Secure.putInt(r, "accessibility_display_daltonizer_enabled", if (on) 1 else 0)
        if (on) android.provider.Settings.Secure.putInt(r, "accessibility_display_daltonizer", 0)
        true
    } catch (e: SecurityException) {
        false
    }
}
