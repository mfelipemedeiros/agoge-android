package br.com.agoge.agoge

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.IntentFilter
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.provider.Settings
import android.util.LruCache
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/** Ponte Dart<->Android do launcher: apps instalados, ícones, abrir app, app inicial padrão. */
class LauncherChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
    private val io = Executors.newFixedThreadPool(3)
    private val iconCache = LruCache<String, ByteArray>(160)

    private var pendingRoute: String? = null

    /** App instalado, removido ou atualizado: avisa o Dart para recarregar a gaveta. */
    private val packages = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) {
            val pkg = intent.data?.schemeSpecificPart ?: return
            iconCache.remove(pkg)
            channel.invokeMethod("packagesChanged", pkg)
        }
    }

    init {
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_PACKAGE_ADDED)
            addAction(Intent.ACTION_PACKAGE_REMOVED)
            addAction(Intent.ACTION_PACKAGE_CHANGED)
            addAction(Intent.ACTION_PACKAGE_REPLACED)
            addDataScheme("package")
        }
        val app = activity.applicationContext
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            app.registerReceiver(packages, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            app.registerReceiver(packages, filter)
        }
    }

    fun dispose() {
        runCatching { activity.applicationContext.unregisterReceiver(packages) }
        io.shutdown()
    }

    fun setPendingRoute(route: String?) { pendingRoute = route }

    /** Chamado quando o usuário aperta Home com o Agoge já aberto. */
    fun homePressed() = channel.invokeMethod("homePressed", null)

    /** Rota pedida por outra tela nativa (ex.: tela de bloqueio -> oração). */
    fun openRoute(route: String) = channel.invokeMethod("openRoute", route)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "listApps" -> io.execute { reply(result) { listApps() } }
            "icon" -> {
                val pkg = call.argument<String>("package") ?: return result.error("arg", "package", null)
                io.execute { reply(result) { icon(pkg) } }
            }
            "launch" -> {
                val pkg = call.argument<String>("package") ?: return result.error("arg", "package", null)
                val intent = activity.packageManager.getLaunchIntentForPackage(pkg)
                if (intent == null) result.success(false) else {
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    // Banco: a VPN sai antes de ele abrir, porque o banco a procura logo
                    // na abertura (ADR-033). Espera o sistema desfazer a rede da VPN.
                    if (AgogeVpnService.instance?.pauseBeforeLaunch(pkg) == true) {
                        android.os.Handler(android.os.Looper.getMainLooper())
                            .postDelayed({ activity.startActivity(intent) }, 600)
                    } else {
                        activity.startActivity(intent)
                    }
                    result.success(true)
                }
            }
            "appInfo" -> {
                val pkg = call.argument<String>("package") ?: return result.error("arg", "package", null)
                activity.startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$pkg"))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(true)
            }
            "setWidgetData" -> {
                val m = call.arguments<Map<String, String>>() ?: emptyMap()
                WidgetStore.save(activity.applicationContext, m)
                result.success(null)
            }
            "shareText" -> {
                val text = call.argument<String>("text") ?: ""
                val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
                activity.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                result.success(true)
            }
            "markReady" -> { FlutterReady.ready = true; result.success(null) }
            "pendingRoute" -> { result.success(pendingRoute); pendingRoute = null }
            "isDefaultLauncher" -> result.success(isDefaultLauncher())
            "openLauncherSettings" -> {
                val intent = Intent(Settings.ACTION_HOME_SETTINGS)
                try {
                    activity.startActivity(intent)
                } catch (_: Exception) {
                    activity.startActivity(Intent(Settings.ACTION_SETTINGS))
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun reply(result: MethodChannel.Result, body: () -> Any?) {
        try {
            val value = body()
            activity.runOnUiThread { result.success(value) }
        } catch (e: Exception) {
            activity.runOnUiThread { result.error("native", e.message, null) }
        }
    }

    private fun listApps(): List<Map<String, Any>> {
        val pm = activity.packageManager
        val query = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(query, 0)
            .filter { it.activityInfo.packageName != activity.packageName }
            .map {
                val cat = if (android.os.Build.VERSION.SDK_INT >= 26) it.activityInfo.applicationInfo.category else -1
                mapOf<String, Any>("package" to it.activityInfo.packageName, "label" to it.loadLabel(pm).toString(), "category" to cat)
            }
            .distinctBy { it["package"] }
            .sortedBy { (it["label"] as String).lowercase() }
    }

    private fun icon(pkg: String): ByteArray? {
        iconCache.get(pkg)?.let { return it }
        return try {
            val drawable = activity.packageManager.getApplicationIcon(pkg)
            val size = 96
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            drawable.setBounds(0, 0, size, size)
            drawable.draw(canvas)
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray().also { iconCache.put(pkg, it) }
        } catch (_: Exception) {
            null
        }
    }

    private fun isDefaultLauncher(): Boolean {
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val resolved = activity.packageManager.resolveActivity(home, 0)
        return resolved?.activityInfo?.packageName == activity.packageName
    }

    companion object {
        const val NAME = "br.com.agoge/launcher"
    }
}
