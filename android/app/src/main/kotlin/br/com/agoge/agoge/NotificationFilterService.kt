package br.com.agoge.agoge

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.util.Calendar

/**
 * Segura as notificações dos apps de distração enquanto eles estão bloqueados
 * (Foco/Dormir, horário de bloqueio, noite protegida ou limite diário esgotado)
 * e guarda só a contagem, mostrada em Uso de hoje (ADR-018/032). Mensagens de
 * pessoas (apps essenciais ou sem regra) nunca são seguradas. O Android não
 * permite reenviar a notificação original depois: o resumo é a contagem.
 */
class NotificationFilterService : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val snap = ProtectionStore.snapshot(this) ?: return
        if (!snap.enabled || sbn.isOngoing) return
        val rule = snap.rule(sbn.packageName)
        if (rule == null || rule.category != "distracao") return
        val cal = Calendar.getInstance()
        val ctx = PolicyContext(
            weekday = (cal.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1,
            minuteOfDay = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE),
            vpnActive = AgogeVpnService.running,
            usedMinutesToday = ProtectionStore.usageMinutes(this),
            grantedPackages = ProtectionStore.grantedPackages(this, snap.rules.map { it.pkg }),
        )
        if (PolicyEvaluator.distractionsBlockedNow(snap, ctx)) {
            cancelNotification(sbn.key)
            ProtectionStore.incDigest(this, sbn.packageName)
        }
    }
}
