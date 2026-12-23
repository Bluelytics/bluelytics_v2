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
        assertEquals(listOf(Rate.blue, Rate.blueSecond), latest.rates)
        assertEquals(185000L, latest.quote(Rate.blueSecond)?.sell)
        assertNull(DayRates("2026-11-24", blue = quote).quote(Rate.blueSecond))
        assertEquals(listOf(true, true, false, false), Rate.entries.map { it.hasHistory })
    }

    @Test
    fun `a move per rate and side, none for the second currency`() {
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
        assertNull(snapshot.move(Rate.blueSecond, Side.sell))
    }

    @Test
    fun `the names of rates and sides`() {
        val es = Strings.of(AppLocale.es)
        val en = Strings.of(AppLocale.en)
        assertEquals(listOf("Blue", "Oficial", "€ Blue", "€ Oficial"), Rate.entries.map { es.rateShort(it) })
        assertEquals(listOf("Sell", "Buy", "Average"), Side.entries.map { en.sideName(it) })
        assertEquals("Euro oficial hoy", es.todayTitle(Rate.oficialSecond))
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

    private val rows = listOf(Currency("BRL", "Real brasileño", 568), Currency("GBP", "Libra esterlina", 78), Currency("CLP", "Peso chileno", 101244))

    @Test
    fun `another second currency goes through the dollar`() {
        val latest = Latest(Quote(169000, 171000), Quote(160500, 165500), Quote(179800, 181900), Quote(170700, 176100))
        fun showing(code: String) = latest.copy(second = secondCurrency(code, rows, AppLocale.es))
        assertEquals("the euro until another is chosen", latest.blueEuro, latest.quote(Rate.blueSecond))
        assertEquals(Quote(29754, 30106), showing("BRL").quote(Rate.blueSecond))
        assertEquals(Quote(28257, 29137), showing("BRL").quote(Rate.oficialSecond))
        assertEquals("whole pesos from 1,000 up", Quote(216700, 219200), showing("GBP").quote(Rate.blueSecond))
        val clp = showing("CLP")
        assertEquals("one is worth less than 10 pesos", 100L, clp.secondUnits)
        assertEquals(Quote(16692, 16890), clp.quote(Rate.blueSecond))

        val es = Strings.of(AppLocale.es)
        val brl = showing("BRL").second
        assertEquals("Real blue hoy", es.todayTitle(Rate.blueSecond, brl))
        assertEquals("Official pound today", Strings.of(AppLocale.en).todayTitle(Rate.oficialSecond, showing("GBP").second))
        assertEquals("R$ Blue", es.rateShort(Rate.blueSecond, brl))
        assertEquals("Real oficial", es.rateLabel(Rate.oficialSecond, brl, 1))
        assertEquals("100 CLP blue", es.rateLabel(Rate.blueSecond, clp.second, 100))
    }

    @Test
    fun `the saved second currency before and after the list loads`() {
        val latest = Latest(blue = Quote(169000, 171000), blueEuro = Quote(179800, 181900))
        assertNull("never the euro's price under another name", latest.copy(second = secondCurrency("BRL", emptyList(), AppLocale.es)).quote(Rate.blueSecond))
        assertEquals("no longer listed", CalcCurrency.EURO, secondCurrency("XXX", rows, AppLocale.es))
        assertEquals("every one but the dollar", listOf("EUR", "CLP", "BRL", "GBP"), secondCurrencies(rows, AppLocale.es).map { it.code })
    }
}
