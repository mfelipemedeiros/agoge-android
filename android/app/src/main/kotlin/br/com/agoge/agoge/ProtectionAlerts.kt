package br.com.agoge.agoge

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Aviso calmo quando uma proteção é desligada fora do Agoge (acessibilidade, VPN,
 * administrador). Uma notificação por tipo, que leva direto à tela Proteção.
 */
object ProtectionAlerts {
    private const val CHANNEL = "protecao"

    fun lost(c: Context, what: String) {
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Proteção", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "Avisa quando alguma proteção do Agoge foi desligada"
                    setSound(null, null)
                },
            )
        }
        val open = PendingIntent.getActivity(
            c, what.hashCode(),
            Intent(c, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra(MainActivity.EXTRA_ROUTE, "/protecao"),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(c, CHANNEL)
        else @Suppress("DEPRECATION") android.app.Notification.Builder(c)
        val n = builder
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setContentTitle("$what foi desligado")
            .setContentText("Quando puder, toque para religar no Agoge.")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        try {
            nm.notify(what.hashCode(), n)
        } catch (_: SecurityException) {
            // Sem permissão de notificação: o aviso fica só na tela inicial do Agoge.
        }
    }
}
