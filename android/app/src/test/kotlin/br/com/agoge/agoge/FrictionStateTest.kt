package br.com.agoge.agoge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FrictionStateTest {
    private val wait = FrictionState.WAIT_MS

    @Test
    fun noRequestMeansNeverReady() {
        assertEquals(Long.MAX_VALUE, FrictionState.NONE.remainingMs(wait, 0, 0, 1))
    }

    @Test
    fun monotonicClockCountsDownInSameBoot() {
        val f = FrictionState(requestElapsed = 1_000, requestWall = 50_000, bootCount = 7)
        assertEquals(wait - 60_000, f.remainingMs(wait, 61_000, 50_000, 7))
        assertEquals(0, f.remainingMs(wait, 1_000 + wait + 5, 0, 7))
    }

    @Test
    fun changingWallClockDoesNotShortenWait() {
        val f = FrictionState(1_000, 50_000, 7)
        // Relógio de parede adiantado 1 dia, mas só 10 s monotônicos se passaram.
        assertEquals(wait - 10_000, f.remainingMs(wait, 11_000, 50_000 + 86_400_000, 7))
    }

    @Test
    fun afterRebootUsesWallClock() {
        val f = FrictionState(1_000, 50_000, 7)
        assertEquals(wait - 120_000, f.remainingMs(wait, 5, 170_000, 8))
    }

    @Test
    fun wallClockGoingBackAfterRebootRestartsWait() {
        val f = FrictionState(1_000, 50_000, 7)
        assertEquals(wait, f.remainingMs(wait, 5, 10_000, 8))
    }

    @Test
    fun phraseIsTolerantToCaseAndSpaces() {
        assertTrue(FrictionState.phraseOk("  Quero   desligar a PROTEÇÃO "))
        assertFalse(FrictionState.phraseOk("quero desligar"))
        assertFalse(FrictionState.phraseOk(""))
    }
}
