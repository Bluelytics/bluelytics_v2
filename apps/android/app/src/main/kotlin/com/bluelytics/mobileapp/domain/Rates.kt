/*
 * The rates with a quote of their own and the three prices of a quote, for Today's main panel,
 * where the person chooses which rate and which price to look at (the iOS app's Rates.swift).
 */
package com.bluelytics.mobileapp.domain

import kotlin.math.roundToLong

/** Which price of a quote is shown large. */
enum class Side {
    sell,
    buy,
    average,
    ;

    /** Sell → buy → average → sell. */
    val next: Side get() = entries[(ordinal + 1) % entries.size]

    val previous: Side get() = next.next
}

fun Quote.value(side: Side): Long = when (side) {
    Side.sell -> sell
    Side.buy -> buy
    Side.average -> average
}

/** What Today quotes: the dollar, and a second currency that the person chooses (the euro until then). */
enum class Rate {
    blue,
    oficial,
    blueSecond,
    oficialSecond,
    ;

    val isSecond: Boolean get() = this == blueSecond || this == oficialSecond

    /** The daily series has the two dollars only: the second currency has no previous close and no chart. */
    val hasHistory: Boolean get() = this == blue || this == oficial
}

fun Latest.quote(rate: Rate): Quote? = when (rate) {
    Rate.blue -> blue
    Rate.oficial -> oficial
    Rate.blueSecond -> secondQuote(blue, blueEuro)
    Rate.oficialSecond -> secondQuote(oficial, oficialEuro)
}

/**
 * How many units of the second currency its quotes are for: 1, or 100, 1,000… when one unit is worth
 * less than 10 pesos (`100 CLP`). Set by the blue price, so both rates use the same.
 */
val Latest.secondUnits: Long
    get() {
        val rate = rateFor(second, (blue ?: oficial)?.sell, (blueEuro ?: oficialEuro)?.sell)
        if (rate == null || rate <= 0) return 1
        var units = 1L
        while (rate * units < 1_000 && units < 1_000_000_000) units *= if (units == 1L) 100 else 10
        return units
    }

/** The euro has published quotes; any other currency goes through the dollar. Whole pesos from 1,000 up, like the published ones. */
private fun Latest.secondQuote(usd: Quote?, euro: Quote?): Quote? {
    val buy = rateFor(second, usd?.buy, euro?.buy) ?: return null
    val sell = rateFor(second, usd?.sell, euro?.sell) ?: return null
    val units = secondUnits
    fun rounded(rate: Double): Long {
        val price = rate * units
        return if (price >= 100_000) (price / 100).roundToLong() * 100 else price.roundToLong()
    }
    return Quote(rounded(buy), rounded(sell))
}

/** The rates that have a quote now, in the order of `Rate`. */
val Latest.rates: List<Rate> get() = Rate.entries.filter { quote(it) != null }

fun DayRates.quote(rate: Rate): Quote? = when (rate) {
    Rate.blue -> blue
    Rate.oficial -> oficial
    Rate.blueSecond, Rate.oficialSecond -> null
}
