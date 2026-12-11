package br.com.agoge.agoge

import java.io.File
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

/** Roda a mesma fixture do teste Dart (`policy_fixture_test.dart`). */
class PolicyEvaluatorTest {
    private val fixture = JSONObject(File("../../test/fixtures/block_policy_cases.json").readText())

    private fun JSONArray?.toStringSet() =
        if (this == null) emptySet() else (0 until length()).map { getString(it) }.toSet()

    @Test
    fun sharedCases() {
        val snapshots = fixture.getJSONObject("snapshots")
        val cases = fixture.getJSONArray("cases")
        var checked = 0
        for (i in 0 until cases.length()) {
            val c = cases.getJSONObject(i)
            val snap = Snapshot.parse(snapshots.getJSONObject(c.getString("snapshot")).toString())
            val pkg = c.getString("pkg")
            val used = c.optJSONObject("used")?.let { u -> u.keys().asSequence().associateWith { u.getInt(it) } } ?: emptyMap()
            val ctx = PolicyContext(
                weekday = c.getInt("weekday"),
                minuteOfDay = c.getInt("minute"),
                vpnActive = c.optBoolean("vpnActive", true),
                usedMinutesToday = used,
                grantedPackages = c.optJSONArray("granted").toStringSet(),
            )
            val name = c.getString("name")
            if (c.has("expect")) {
                assertEquals(name, Decision.valueOf(c.getString("expect")), PolicyEvaluator.evaluate(snap, pkg, ctx))
            } else {
                assertEquals(name, c.getBoolean("expectShort"),
                    PolicyEvaluator.shortFormBlocked(snap, pkg, ctx, c.getInt("shortUsed")))
            }
            checked++
        }
        assertEquals(cases.length(), checked)
    }

    @Test
    fun distractionSitesBlockedOnlyWhenDistractionsAre() {
        val json = """{"version":1,"enabled":true,"manualMode":"normal","distractionBudget":20,
            "schedule":[{"start":600,"end":720,"kind":"foco","days":[1,2,3,4,5,6,7],"lock":"distracoes"}],
            "rules":[{"pkg":"com.instagram.android","category":"distracao"}],
            "vpn":{"enabled":true,"domains":[],"distractionDomains":["instagram.com"]}}"""
        val snap = Snapshot.parse(json)!!
        assertEquals(setOf("instagram.com"), snap.distractionDomains)
        fun ctx(minute: Int, used: Int = 0, granted: Set<String> = emptySet()) =
            PolicyContext(1, minute, true, mapOf("com.instagram.android" to used), granted)
        assertEquals(true, PolicyEvaluator.distractionsBlockedNow(snap, ctx(630))) // horário
        assertEquals(false, PolicyEvaluator.distractionsBlockedNow(snap, ctx(800))) // livre, dentro do limite
        assertEquals(true, PolicyEvaluator.distractionsBlockedNow(snap, ctx(800, used = 20))) // limite acabou
        assertEquals(false, PolicyEvaluator.distractionsBlockedNow(snap, ctx(630, granted = setOf("com.instagram.android"))))
        assertEquals(false, PolicyEvaluator.distractionsBlockedNow(null, ctx(630)))
    }

    @Test
    fun nullSnapshotFailsOpen() {
        val ctx = PolicyContext(1, 600, true, emptyMap(), emptySet())
        assertEquals(Decision.ALLOW, PolicyEvaluator.evaluate(null, "com.instagram.android", ctx))
    }

    @Test
    fun disabledSnapshotAllowsEverything() {
        val json = JSONObject(fixture.getJSONObject("snapshots").getJSONObject("base").toString()).put("enabled", false)
        val ctx = PolicyContext(1, 600, true, emptyMap(), emptySet())
        assertEquals(Decision.ALLOW, PolicyEvaluator.evaluate(Snapshot.parse(json.toString()), "com.adult.app", ctx))
    }

    @Test
    fun invalidOrUnknownVersionIsNull() {
        assertEquals(null, Snapshot.parse(null))
        assertEquals(null, Snapshot.parse("{"))
        assertEquals(null, Snapshot.parse("""{"version": 2}"""))
    }
}
