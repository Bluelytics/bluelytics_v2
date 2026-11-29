/*
 * The flag emoji for a currency, from its ISO 4217 code. For national currencies the first two
 * letters are the ISO 3166 country code (ARS → AR, GBP → GB), and a flag emoji is those two letters
 * as regional indicator symbols. Same rules as packages/core/src/flags.ts and the iOS app.
 *
 * No flag when the code isn't one country's: the X… codes (CFA francs, East Caribbean dollar, CFP
 * franc, SDR, metals) and ANG (the Netherlands Antilles no longer exist). EUR gets the EU flag.
 */
package com.bluelytics.mobileapp.domain

private val noFlag = setOf("ANG")
private val currencyCode = Regex("^[A-Z]{3}$")

fun currencyFlag(code: String): String? {
    val upper = code.uppercase()
    if (!currencyCode.matches(upper) || upper.startsWith("X") || upper in noFlag) return null
    val region = if (upper == "EUR") "EU" else upper.take(2)
    return buildString { region.forEach { appendCodePoint(0x1F1E6 + (it - 'A')) } }
}
