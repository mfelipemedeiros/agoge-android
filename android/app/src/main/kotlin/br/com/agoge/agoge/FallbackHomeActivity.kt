package br.com.agoge.agoge

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ListView
import android.widget.TextView

/**
 * Tela mínima de emergência: lista os apps e abre qualquer um, para o aparelho
 * nunca ficar sem tela inicial se a interface Flutter não carregar.
 */
class FallbackHomeActivity : Activity() {
    private val poll = android.os.Handler(android.os.Looper.getMainLooper())

    /** Se o Flutter terminar de carregar depois, some sozinha. */
    private val check = object : Runnable {
        override fun run() {
            if (FlutterReady.ready) finish() else poll.postDelayed(this, 1000)
        }
    }

    override fun onResume() {
        super.onResume()
        poll.post(check)
    }

    override fun onPause() {
        poll.removeCallbacks(check)
        super.onPause()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pm = packageManager
        val query = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val apps = pm.queryIntentActivities(query, 0)
            .filter { it.activityInfo.packageName != packageName }
            .map { it.loadLabel(pm).toString() to it.activityInfo.packageName }
            .distinctBy { it.second }
            .sortedBy { it.first.lowercase() }

        val pad = (16 * resources.displayMetrics.density).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(0xFF0A0F14.toInt())
            setPadding(pad, pad * 2, pad, pad)
        }
        root.addView(TextView(this).apply {
            text = "O Agoge não carregou. Seus apps continuam disponíveis:"
            setTextColor(0xFFE3EAF2.toInt())
            textSize = 16f
            gravity = Gravity.START
        })
        root.addView(Button(this).apply {
            text = "Tentar abrir o Agoge de novo"
            setOnClickListener {
                startActivity(Intent(this@FallbackHomeActivity, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP))
                finish()
            }
        })
        val list = ListView(this).apply {
            adapter = object : android.widget.ArrayAdapter<String>(
                this@FallbackHomeActivity, android.R.layout.simple_list_item_1, apps.map { it.first },
            ) {
                override fun getView(position: Int, convertView: android.view.View?, parent: ViewGroup): android.view.View {
                    val v = super.getView(position, convertView, parent) as TextView
                    v.setTextColor(0xFFE3EAF2.toInt())
                    return v
                }
            }
            setOnItemClickListener { _, _, i, _ ->
                pm.getLaunchIntentForPackage(apps[i].second)?.let { startActivity(it) }
            }
        }
        root.addView(list, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        setContentView(root)
    }
}
