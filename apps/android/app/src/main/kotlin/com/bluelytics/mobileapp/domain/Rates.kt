/*
 * The rates with a quote of their own and the three prices of a quote, for Today's main panel,
 * where the person chooses which rate and which price to look at (the iOS app's Rates.swift).
 */
package com.bluelytics.mobileapp.domain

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

/** The quotes of `/v2/latest`. */
enum class Rate {
    blue,
    oficial,
    blueEuro,
    oficialEuro,
    ;

    /** The daily series has the two dollars only: the euros have no previous close and no chart. */
    val hasHistory: Boolean get() = this == blue || this == oficial
}

fun Latest.quote(rate: Rate): Quote? = when (rate) {
    Rate.blue -> blue
    Rate.oficial -> oficial
    Rate.blueEuro -> blueEuro
    Rate.oficialEuro -> oficialEuro
}

/** The rates that have a quote now, in the order of `Rate`. */
val Latest.rates: List<Rate> get() = Rate.entries.filter { quote(it) != null }

fun DayRates.quote(rate: Rate): Quote? = when (rate) {
    Rate.blue -> blue
    Rate.oficial -> oficial
    Rate.blueEuro, Rate.oficialEuro -> null
}
