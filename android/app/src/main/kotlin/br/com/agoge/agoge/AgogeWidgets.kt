package br.com.agoge.agoge

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** Dados dos widgets: o Dart grava textos prontos; o widget só desenha. */
object WidgetStore {
    private const val FILE = "agoge_widget"

    fun save(ctx: Context, data: Map<String, String>) {
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().apply {
            data.forEach { (k, v) -> putString(k, v) }
        }.apply()
        refresh(ctx)
    }

    fun get(ctx: Context, key: String): String =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getString(key, "") ?: ""

    fun refresh(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        for (cls in listOf(AgoraWidget::class.java, IgrejaWidget::class.java)) {
            val ids = mgr.getAppWidgetIds(ComponentName(ctx, cls))
            if (ids.isNotEmpty()) {
                val intent = Intent(ctx, cls).setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
                ctx.sendBroadcast(intent)
            }
        }
    }

    fun openRoute(ctx: Context, route: String, requestCode: Int): PendingIntent {
        val intent = Intent(ctx, MainActivity::class.java)
            .putExtra(MainActivity.EXTRA_ROUTE, route)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(
            ctx, requestCode, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}

/** Widget "Agora": bloco atual e próximas tarefas. */
class AgoraWidget : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            val v = RemoteViews(ctx.packageName, R.layout.widget_agora)
            val title = WidgetStore.get(ctx, "agora_title").ifEmpty { "Nada agendado agora" }
            v.setTextViewText(R.id.widget_title, title)
            v.setTextViewText(R.id.widget_sub, WidgetStore.get(ctx, "agora_sub"))
            v.setTextViewText(R.id.widget_tasks, WidgetStore.get(ctx, "tasks"))
            v.setOnClickPendingIntent(R.id.widget_root, WidgetStore.openRoute(ctx, "/inicio", 1))
            mgr.updateAppWidget(id, v)
        }
    }
}

/** Widget "Igreja": dia litúrgico e atalho para o terço. */
class IgrejaWidget : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            val v = RemoteViews(ctx.packageName, R.layout.widget_igreja)
            v.setTextViewText(R.id.widget_title, WidgetStore.get(ctx, "church_title").ifEmpty { "Igreja" })
            v.setTextViewText(R.id.widget_sub, WidgetStore.get(ctx, "church_sub"))
            v.setTextViewText(R.id.widget_action, WidgetStore.get(ctx, "church_action").ifEmpty { "Rezar o terço" })
            v.setOnClickPendingIntent(R.id.widget_root, WidgetStore.openRoute(ctx, "/igreja/terco", 2))
            mgr.updateAppWidget(id, v)
        }
    }
}
