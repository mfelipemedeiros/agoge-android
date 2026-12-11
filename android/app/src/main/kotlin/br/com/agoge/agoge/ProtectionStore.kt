package br.com.agoge.agoge

import android.content.Context
import android.os.SystemClock
import android.provider.Settings
import org.json.JSONObject
import java.util.Calendar

/**
 * Estado de proteção lido e escrito pelos serviços nativos (ADR-015/018): snapshot
 * de regras, uso do dia, desbloqueios temporários, fricção e sinais de desligamento.
 * Tudo local; fora de backup (allowBackup=false).
 */
object ProtectionStore {
    private const val FILE = "agoge_protection"
    private fun prefs(c: Context) = c.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun dayKey(cal: Calendar = Calendar.getInstance()): String =
        "%04d%02d%02d".format(cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1, cal.get(Calendar.DAY_OF_MONTH))

    // ----- snapshot ---------------------------------------------------------

    @Volatile private var cached: Pair<String, Snapshot?>? = null

    fun snapshotJson(c: Context): String? = prefs(c).getString("snapshot", null)

    /** Aceita só JSON válido (mantém o último bom); devolve se gravou. */
    fun setSnapshotJson(c: Context, json: String): Boolean {
        if (Snapshot.parse(json) == null) return false
        prefs(c).edit().putString("snapshot", json).apply()
        cached = null
        return true
    }

    fun snapshot(c: Context): Snapshot? {
        val json = snapshotJson(c) ?: return null
        cached?.let { if (it.first == json) return it.second?.copy(enabled = enabled(c)) }
        val parsed = Snapshot.parse(json)
        cached = json to parsed
        return parsed?.copy(enabled = enabled(c))
    }

    /** Chave mestra da proteção; só muda pela fricção (ADR-016). */
    fun enabled(c: Context) = prefs(c).getBoolean("enabled", true)
    fun setEnabled(c: Context, v: Boolean) = prefs(c).edit().putBoolean("enabled", v).apply()

    // ----- uso do dia -------------------------------------------------------

    private fun usageKey(kind: String) = "usage_${kind}_${dayKey()}"

    fun addUsageMs(c: Context, kind: String, pkg: String, ms: Long) {
        if (ms <= 0) return
        val o = JSONObject(prefs(c).getString(usageKey(kind), "{}")!!)
        o.put(pkg, o.optLong(pkg, 0) + ms)
        prefs(c).edit().putString(usageKey(kind), o.toString()).apply()
    }

    /** Minutos de uso hoje por pacote (`kind`: "app" ou "short"). */
    fun usageMinutes(c: Context, kind: String = "app"): Map<String, Int> {
        val o = JSONObject(prefs(c).getString(usageKey(kind), "{}")!!)
        return o.keys().asSequence().associateWith { (o.getLong(it) / 60000).toInt() }
    }

    // ----- desbloqueio temporário ------------------------------------------

    fun grant(c: Context, pkg: String, minutes: Int) =
        prefs(c).edit().putLong("grant_$pkg", System.currentTimeMillis() + minutes * 60_000L).apply()

    fun grantedPackages(c: Context, candidates: Collection<String>): Set<String> {
        val now = System.currentTimeMillis()
        return candidates.filter { prefs(c).getLong("grant_$it", 0) > now }.toSet()
    }

    /** O tempo combinado de [pkg] acabou há menos de 10 min? */
    fun grantExpiredRecently(c: Context, pkg: String): Boolean {
        val until = prefs(c).getLong("grant_$pkg", 0)
        val now = System.currentTimeMillis()
        return until in (now - 10 * 60_000L)..now
    }

    /** Impulsos do dia (só a contagem; sem app nem horário). */
    fun impulsesToday(c: Context) = prefs(c).getInt("impulses_${dayKey()}", 0)
    fun incImpulses(c: Context) =
        prefs(c).edit().putInt("impulses_${dayKey()}", impulsesToday(c) + 1).apply()

    fun unlocksUsedToday(c: Context) = prefs(c).getInt("unlocks_${dayKey()}", 0)
    fun incUnlocks(c: Context) =
        prefs(c).edit().putInt("unlocks_${dayKey()}", unlocksUsedToday(c) + 1).apply()

    // ----- fricção ----------------------------------------------------------

    fun friction(c: Context): FrictionState {
        val p = prefs(c)
        return FrictionState(p.getLong("fr_elapsed", -1), p.getLong("fr_wall", 0), p.getInt("fr_boot", 0))
    }

    private fun bootCount(c: Context) =
        try { Settings.Global.getInt(c.contentResolver, Settings.Global.BOOT_COUNT, 0) } catch (_: Exception) { 0 }

    fun requestDisable(c: Context) {
        prefs(c).edit()
            .putLong("fr_elapsed", SystemClock.elapsedRealtime())
            .putLong("fr_wall", System.currentTimeMillis())
            .putInt("fr_boot", bootCount(c)).apply()
    }

    fun cancelDisable(c: Context) =
        prefs(c).edit().remove("fr_elapsed").remove("fr_wall").remove("fr_boot").apply()

    /** Quanto falta (ms) para confirmar; `-1` sem pedido. */
    fun remainingMs(c: Context): Long {
        val f = friction(c)
        if (!f.hasRequest()) return -1
        return f.remainingMs(FrictionState.WAIT_MS, SystemClock.elapsedRealtime(), System.currentTimeMillis(), bootCount(c))
    }

    // ----- sinais de desligamento ------------------------------------------

    fun markA11yLost(c: Context) = prefs(c).edit().putLong("a11y_lost", System.currentTimeMillis()).apply()
    fun clearA11yLost(c: Context) = prefs(c).edit().remove("a11y_lost").apply()
    fun a11yLostAt(c: Context) = prefs(c).getLong("a11y_lost", 0)
    fun markVpnLost(c: Context) = prefs(c).edit().putLong("vpn_lost", System.currentTimeMillis()).apply()
    fun clearVpnLost(c: Context) = prefs(c).edit().remove("vpn_lost").apply()
    fun vpnLostAt(c: Context) = prefs(c).getLong("vpn_lost", 0)
    fun markAdminLost(c: Context) = prefs(c).edit().putLong("admin_lost", System.currentTimeMillis()).apply()
    fun adminLostAt(c: Context) = prefs(c).getLong("admin_lost", 0)

    // ----- resumo de notificações silenciadas ------------------------------

    fun incDigest(c: Context, pkg: String) {
        val key = "digest_${dayKey()}"
        val o = JSONObject(prefs(c).getString(key, "{}")!!)
        o.put(pkg, o.optInt(pkg, 0) + 1)
        prefs(c).edit().putString(key, o.toString()).apply()
    }

    fun digest(c: Context): Map<String, Int> {
        val o = JSONObject(prefs(c).getString("digest_${dayKey()}", "{}")!!)
        return o.keys().asSequence().associateWith { o.getInt(it) }
    }

    // ----- desbloqueios da tela por dia (ADR-032; não confundir com "Preciso abrir") -----------------------------------

    fun incScreenUnlocks(c: Context) {
        val key = "screen_unlocks_${dayKey()}"
        prefs(c).edit().putInt(key, prefs(c).getInt(key, 0) + 1).apply()
    }

    /** Desbloqueios dos últimos [days] dias (aaaammdd -> quantidade; só os dias com registro). */
    fun screenUnlockHistory(c: Context, days: Int = 15): Map<String, Int> {
        val out = LinkedHashMap<String, Int>()
        val cal = Calendar.getInstance()
        repeat(days) {
            val k = dayKey(cal)
            val n = prefs(c).getInt("screen_unlocks_$k", -1)
            if (n >= 0) out[k] = n
            cal.add(Calendar.DAY_OF_MONTH, -1)
        }
        return out
    }
}
