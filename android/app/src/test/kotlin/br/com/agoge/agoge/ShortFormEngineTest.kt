package br.com.agoge.agoge

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ShortFormEngineTest {
    private val yt = ShortFormDetector(
        "com.google.android.youtube",
        listOf("reel_recycler", "reel_player_page_container"),
        listOf("shorts"),
    )

    @Test
    fun detectsByViewId() {
        val nodes = listOf(NodeInfo("com.google.android.youtube:id/reel_recycler", null, null))
        assertTrue(ShortFormEngine.isShortForm(yt, nodes))
    }

    @Test
    fun detectsBySecondSignalText() {
        assertTrue(ShortFormEngine.isShortForm(yt, listOf(NodeInfo(null, "Shorts", null))))
        assertTrue(ShortFormEngine.isShortForm(yt, listOf(NodeInfo(null, null, "SHORTS"))))
    }

    @Test
    fun ignoresNormalScreens() {
        val nodes = listOf(
            NodeInfo("com.google.android.youtube:id/watch_list", "Início", null),
            NodeInfo(null, "Shorts de hoje", null),
        )
        assertFalse(ShortFormEngine.isShortForm(yt, nodes))
    }

    @Test
    fun emptyTreeIsNotShortForm() {
        assertFalse(ShortFormEngine.isShortForm(yt, emptyList()))
    }
}
