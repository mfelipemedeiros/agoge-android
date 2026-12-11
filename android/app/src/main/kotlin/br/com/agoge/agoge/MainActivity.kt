package br.com.agoge.agoge

import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache

class MainActivity : FlutterActivity() {
    private var launcher: LauncherChannel? = null
    private var protection: ProtectionChannel? = null

    private val watchdog = Handler(Looper.getMainLooper())

    /**
     * Reaproveita o engine entre recriações da activity (Home, rotação, volta do
     * segundo plano): a tela inicial reabre sem reiniciar o Dart. O engine é criado
     * na 1ª abertura (não na inicialização do processo, que também sobe serviços).
     */
    override fun provideFlutterEngine(context: android.content.Context): FlutterEngine? =
        FlutterEngineCache.getInstance().get(ENGINE_ID)

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Se o Flutter não desenhar a 1ª tela em 20 s, abre a tela de emergência.
        if (!FlutterReady.ready) {
            watchdog.postDelayed({
                if (!FlutterReady.ready && !isFinishing) {
                    startActivity(Intent(this, FallbackHomeActivity::class.java))
                }
            }, 20_000)
        }
    }

    override fun onDestroy() {
        watchdog.removeCallbacksAndMessages(null)
        launcher?.dispose()
        launcher = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        FlutterEngineCache.getInstance().put(ENGINE_ID, flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        launcher = LauncherChannel(this, messenger)
        protection = ProtectionChannel(this, messenger)
        launcher?.setPendingRoute(routeOf(intent))
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // Home pressionado com o app já aberto: volta para a tela inicial do launcher.
        if (intent.hasCategory(Intent.CATEGORY_HOME)) launcher?.homePressed()
        routeOf(intent)?.let { launcher?.openRoute(it) }
    }

    /**
     * Rota pedida pela intent: a nossa (telas nativas, avisos de proteção) ou o
     * payload de um lembrete tocado (flutter_local_notifications), que é uma rota.
     */
    private fun routeOf(intent: Intent?): String? {
        intent ?: return null
        intent.getStringExtra(EXTRA_ROUTE)?.let { return it }
        if (intent.action == "SELECT_NOTIFICATION") {
            return intent.getStringExtra("payload")?.takeIf { it.startsWith("/") }
        }
        return null
    }

    @Deprecated("Resultado de VPN/credencial do aparelho")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (protection?.onActivityResult(requestCode, resultCode) != true) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    companion object {
        /** Não usar "route": é o extra de rota inicial do próprio Flutter. */
        const val EXTRA_ROUTE = "agoge_route"
        const val ENGINE_ID = "agoge_main"
    }
}

/** O Dart avisa quando a primeira tela foi desenhada (desarma a tela de emergência). */
object FlutterReady {
    @Volatile var ready = false
}
