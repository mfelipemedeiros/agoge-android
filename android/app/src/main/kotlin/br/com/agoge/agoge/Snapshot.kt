package br.com.agoge.agoge

import org.json.JSONArray
import org.json.JSONObject

/** Bloco da rotina (espelho de `DayBlocks` em Dart; só o que o bloqueio precisa). */
data class ScheduleBlock(
    val weekday: Int?,
    val start: Int,
    val end: Int,
    val kind: String,
    /** Dias (1=seg..7=dom) do bloco; null = usa [weekday] (null = todos). */
    val days: Set<Int>? = null,
    val title: String = "",
    /** null | "distracoes" | "tudo" (ADR-024). */
    val lock: String? = null,
    /** Apps liberados durante o bloqueio deste bloco. */
    val allow: Set<String> = emptySet(),
) {
    fun appliesTo(day: Int): Boolean = when {
        days != null -> day in days
        else -> weekday == null || weekday == day
    }
}

data class AppRuleN(val pkg: String, val category: String, val budgetMinutes: Int?)

data class ShortFormSetting(val pkg: String, val mode: String, val limitMinutes: Int)

/** Como reconhecer a tela de vídeo curto de um app (ids de view e textos de nó). */
data class ShortFormDetector(val pkg: String, val viewIds: List<String>, val texts: List<String>)

/**
 * Snapshot de regras compilado pelo Dart (ADR-015). O lado nativo decide sozinho
 * enquanto o app Flutter está fechado.
 */
data class Snapshot(
    val version: Int,
    val enabled: Boolean,
    val manualMode: String,
    val schedule: List<ScheduleBlock>,
    val rules: List<AppRuleN>,
    val shortForm: List<ShortFormSetting>,
    val detectors: List<ShortFormDetector>,
    val unlocksPerDay: Int,
    val vpnEnabled: Boolean,
    val blockBrowsersWithoutVpn: Boolean,
    val domains: Set<String>,
    /** Limite diário somado das distrações (0 = sem limite), ADR-027. */
    val distractionBudget: Int = DEFAULT_DISTRACTION_BUDGET,
    /** Sites das distrações, barrados pela VPN só quando elas estão bloqueadas (ADR-030). */
    val distractionDomains: Set<String> = emptySet(),
    /** Apps fora da VPN (bancos que recusam VPN), ADR-033. */
    val vpnBypassApps: Set<String> = emptySet(),
) {
    fun rule(pkg: String): AppRuleN? = rules.firstOrNull { it.pkg == pkg }
    fun shortForm(pkg: String): ShortFormSetting? = shortForm.firstOrNull { it.pkg == pkg }

    companion object {
        const val VERSION = 1
        const val DEFAULT_DISTRACTION_BUDGET = 20

        /** `null` se o JSON for inválido ou de versão desconhecida (política de falha, ADR-015). */
        fun parse(json: String?): Snapshot? {
            if (json.isNullOrBlank()) return null
            return try {
                val o = JSONObject(json)
                if (o.optInt("version", -1) != VERSION) return null
                Snapshot(
                    version = VERSION,
                    enabled = o.optBoolean("enabled", true),
                    manualMode = o.optString("manualMode", "normal"),
                    schedule = o.optJSONArray("schedule").objs().map {
                        val days = it.optJSONArray("days")?.let { a -> (0 until a.length()).map(a::getInt).toSet() }
                        ScheduleBlock(
                            weekday = if (it.isNull("weekday")) null else it.getInt("weekday"),
                            start = it.getInt("start"),
                            end = it.getInt("end"),
                            kind = it.optString("kind", "foco"),
                            days = days?.takeIf { d -> d.isNotEmpty() },
                            title = it.optString("title", ""),
                            lock = if (it.isNull("lock")) null else it.optString("lock").takeIf { l -> l.isNotEmpty() },
                            allow = it.optJSONArray("allow").strs().toSet(),
                        )
                    },
                    rules = o.optJSONArray("rules").objs().map {
                        AppRuleN(it.getString("pkg"), it.getString("category"),
                            if (it.isNull("budget")) null else it.getInt("budget"))
                    },
                    shortForm = o.optJSONArray("shortForm").objs().map {
                        ShortFormSetting(it.getString("pkg"), it.getString("mode"), it.optInt("limit", 15))
                    },
                    detectors = o.optJSONArray("detectors").objs().map {
                        ShortFormDetector(it.getString("pkg"), it.optJSONArray("viewIds").strs(), it.optJSONArray("texts").strs())
                    },
                    unlocksPerDay = o.optInt("unlocksPerDay", 3),
                    vpnEnabled = o.optJSONObject("vpn")?.optBoolean("enabled", false) ?: false,
                    blockBrowsersWithoutVpn = o.optJSONObject("vpn")?.optBoolean("blockBrowsersWithoutVpn", true) ?: true,
                    domains = o.optJSONObject("vpn")?.optJSONArray("domains").strs().map { it.lowercase() }.toSet(),
                    distractionBudget = o.optInt("distractionBudget", DEFAULT_DISTRACTION_BUDGET),
                    distractionDomains = o.optJSONObject("vpn")?.optJSONArray("distractionDomains").strs().map { it.lowercase() }.toSet(),
                    vpnBypassApps = o.optJSONObject("vpn")?.optJSONArray("bypassApps").strs().toSet(),
                )
            } catch (_: Exception) {
                null
            }
        }

        private fun JSONArray?.objs(): List<JSONObject> =
            if (this == null) emptyList() else (0 until length()).map { getJSONObject(it) }

        private fun JSONArray?.strs(): List<String> =
            if (this == null) emptyList() else (0 until length()).map { getString(it) }
    }
}
