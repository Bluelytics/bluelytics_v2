package com.bluelytics.mobileapp.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class FlagsTest {
    @Test
    fun countryFromCode() {
        assertEquals("🇦🇷", currencyFlag("ARS"))
        assertEquals("🇺🇸", currencyFlag("USD"))
        assertEquals("🇬🇧", currencyFlag("GBP"))
        assertEquals("🇧🇷", currencyFlag("brl"))
    }

    @Test
    fun euroUsesTheEuFlag() {
        assertEquals("🇪🇺", currencyFlag("EUR"))
    }

    @Test
    fun noFlagForCodesThatAreNotOneCountry() {
        for (code in listOf("XAF", "XOF", "XCD", "XPF", "XDR", "XAG", "ANG")) assertNull(code, currencyFlag(code))
    }

    @Test
    fun rejectsAnythingButThreeLetters() {
        for (code in listOf("", "US", "USDT", "U\$D", "blue_euro")) assertNull(code, currencyFlag(code))
    }
}
