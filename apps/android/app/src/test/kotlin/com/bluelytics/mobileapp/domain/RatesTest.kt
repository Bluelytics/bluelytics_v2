package com.bluelytics.mobileapp.domain

import com.bluelytics.mobileapp.data.MemoryPrefs
import com.bluelytics.mobileapp.data.Settings
import com.bluelytics.mobileapp.i18n.Strings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.OffsetDateTime

class RatesTest {
    private val quote = Quote(169000, 171000)

    @Test
    fun `the sides cycle and pick a price`() {
        assertEquals(listOf(Side.buy, Side.average, Side.sell), Side.entries.map { it.next })
        assertEquals(listOf(Side.average, Side.sell, Side.buy), Side.entries.map { it.previous })
        assertEquals(listOf(171000L, 169000L, 170000L), Side.entries.map { quote.value(it) })
    }

    @Test
    fun `the rates are those with a quote, in order`() {
        val latest = Latest(blue = quote, blueEuro = Quote(180000, 185000))
        assertEquals(listOf(Rate.blue, Rate.blueEuro), latest.rates)
        assertEquals(185000L, latest.quote(Rate.blueEuro)?.sell)
        assertNull(DayRates("2026-11-24", blue = quote).quote(Rate.blueEuro))
        assertEquals(listOf(true, true, false, false), Rate.entries.map { it.hasHistory })
    }

    @Test
    fun `a move per rate and side, none for the euros`() {
        val latest = Latest(
            blue = Quote(169000, 171000),
            oficial = Quote(158000, 163000),
            blueEuro = Quote(180000, 185000),
            updatedAt = OffsetDateTime.parse("2026-11-25T19:20:00-03:00").toInstant(),
        )
        val days = listOf(DayRates("2026-11-24", blue = Quote(168000, 170000), oficial = Quote(158000, 161500)))
        val snapshot = Snapshot.of(latest, days)
        assertEquals(snapshot.blueMove, snapshot.move(Rate.blue, Side.sell))
        assertEquals(snapshot.oficialMove, snapshot.move(Rate.oficial, Side.sell))
        assertEquals(1000L, snapshot.move(Rate.blue, Side.buy)?.delta)
        assertEquals(Direction.flat, snapshot.move(Rate.oficial, Side.buy)?.direction)
        assertEquals(1000L, snapshot.move(Rate.blue, Side.average)?.delta)
        assertNull(snapshot.move(Rate.blueEuro, Side.sell))
    }

    @Test
    fun `the names of rates and sides`() {
        val es = Strings.of(AppLocale.es)
        val en = Strings.of(AppLocale.en)
        assertEquals(listOf("Blue", "Oficial", "€ Blue", "€ Oficial"), Rate.entries.map { es.rateShort(it) })
        assertEquals(listOf("Sell", "Buy", "Average"), Side.entries.map { en.sideName(it) })
        assertEquals("Euro oficial hoy", es.todayTitle(Rate.oficialEuro))
        assertEquals("Official dollar today", en.todayTitle(Rate.oficial))
    }

    @Test
    fun `the chosen side is remembered`() {
        val prefs = MemoryPrefs()
        val settings = Settings(prefs, AppLocale.es)
        assertEquals(Side.sell, settings.side.value)
        settings.setSide(Side.average)
        assertEquals(Side.average, Settings(prefs, AppLocale.es).side.value)
        assertEquals(Side.sell, Settings(MemoryPrefs(mapOf("side" to "nonsense")), AppLocale.es).side.value)
    }
}
