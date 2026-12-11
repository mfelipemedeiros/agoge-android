package br.com.agoge.agoge

import org.junit.Assert.assertEquals
import org.junit.Test

class BankPauseTest {
    private val banks = setOf("com.nu.production")

    @Test fun bancoNaTelaPausa() =
        assertEquals(true, BankPause.next("com.nu.production", banks, true, paused = false))

    @Test fun bancoJaPausadoNaoMexe() =
        assertEquals(null, BankPause.next("com.nu.production", banks, true, paused = true))

    @Test fun outroAppRetoma() =
        assertEquals(false, BankPause.next("com.android.chrome", banks, true, paused = true))

    @Test fun tecladoNaoRetoma() =
        assertEquals(null, BankPause.next("com.samsung.android.honeyboard", banks, false, paused = true))

    @Test fun semPausaNadaMuda() =
        assertEquals(null, BankPause.next("com.android.chrome", banks, true, paused = false))
}
