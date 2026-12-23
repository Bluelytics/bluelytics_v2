// Calculator arithmetic (the counterpart of apps/web/src/lib/calc.ts). The dollar and the euro use
// the published rates; every other currency of `currency.json` is converted through the dollar,
// like the original app: pesos per unit = dollar rate / units per USD.
import Foundation

/// ISO codes of the currencies of the Americas (ARS and USD aside): listed first in the picker.
public let americas: Set<String> = [
    "BRL", "CLP", "UYU", "PYG", "BOB", "PEN", "COP", "VES", "VEF", "ECS", "MXN", "CAD", "CRC", "SVC", "GTQ", "HNL",
    "NIO", "PAB", "DOP", "CUP", "CUC", "HTG", "JMD", "TTD", "BSD", "BBD", "BZD", "BMD", "KYD", "XCD", "AWG",
    "ANG", "SRD", "GYD", "FKP",
]

public enum CurrencyGroup: Sendable {
    case main
    case americas
    case other
}

/// A currency the calculator can convert, with its group in the picker.
public struct CalcCurrency: Equatable, Sendable {
    public let code: String
    public let name: String
    public let group: CurrencyGroup
    /// Units per US dollar in hundredths; `nil` for USD and EUR, which have published rates.
    public let perUsdHundredths: Int?

    public init(code: String, name: String, group: CurrencyGroup, perUsdHundredths: Int? = nil) {
        self.code = code
        self.name = name
        self.group = group
        self.perUsdHundredths = perUsdHundredths
    }

    public static let euro = CalcCurrency(code: "EUR", name: "Euro", group: .main)

    /// Sign before an amount: `US$`, `€`, or the ISO code.
    public var sign: String {
        switch code {
        case "USD": return "US$"
        case "EUR": return "€"
        default: return code
        }
    }
}

/// USD and EUR first, then the Americas, then the rest; each group sorted by name.
public func calcCurrencies(_ rows: [Currency], _ locale: AppLocale) -> [CalcCurrency] {
    let es = locale == .es
    let rest = rows
        .filter { !["USD", "EUR", "ARS"].contains($0.code) && $0.perUsdHundredths > 0 }
        .map { row in
            CalcCurrency(
                code: row.code,
                name: es ? row.name : (currencyNamesEn[row.code] ?? row.name),
                group: americas.contains(row.code) ? .americas : .other,
                perUsdHundredths: row.perUsdHundredths
            )
        }
        .sorted { compareFolded(fold($0.name), fold($1.name)) }
    return [
        CalcCurrency(code: "USD", name: es ? "Dólar estadounidense" : "US dollar", group: .main),
        .euro,
    ] + rest.filter { $0.group == .americas } + rest.filter { $0.group == .other }
}

/// What can be the second currency on Today: every currency of the calculator but the dollar.
public func secondCurrencies(_ rows: [Currency], _ locale: AppLocale) -> [CalcCurrency] {
    calcCurrencies(rows, locale).filter { $0.code != "USD" }
}

/// The saved second currency. Until the list has loaded, one without a rate (nothing is quoted, rather
/// than quoting the euro in its place); a code the list no longer has goes back to the euro.
public func secondCurrency(_ code: String, _ rows: [Currency], _ locale: AppLocale) -> CalcCurrency {
    if code == CalcCurrency.euro.code { return .euro }
    if rows.isEmpty { return CalcCurrency(code: code, name: code, group: .other) }
    return secondCurrencies(rows, locale).first { $0.code == code } ?? .euro
}

private let accents: [Character: Character] = ["á": "a", "é": "e", "í": "i", "ó": "o", "ú": "u", "ü": "u", "ñ": "n"]

/// Lower case without the Spanish accents (Dart `_fold`).
func fold(_ text: String) -> String {
    String(text.lowercased().map { accents[$0] ?? $0 })
}

/// Code-unit order, as Dart's `String.compareTo`: never the locale's collation.
private func compareFolded(_ a: String, _ b: String) -> Bool {
    a.utf16.lexicographicallyPrecedes(b.utf16)
}

/// Case- and accent-insensitive match of a search text against a currency's name or code.
public func matchesCurrency(_ currency: CalcCurrency, _ query: String) -> Bool {
    let needle = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
    return needle.isEmpty || fold(currency.name).contains(needle) || currency.code.lowercased().contains(needle)
}

/// Hundredths of a peso per unit of `currency`, at the dollar (and euro) quotes given. Unrounded:
/// small currencies need the decimals. `nil` when the rate is not available.
public func rateFor(_ currency: CalcCurrency, usd: Int?, eur: Int?) -> Double? {
    if currency.code == "USD" { return usd.map(Double.init) }
    if currency.code == "EUR" { return eur.map(Double.init) }
    guard let usd, let perUsd = currency.perUsdHundredths, perUsd > 0 else { return nil }
    return Double(usd) * 100 / Double(perUsd)
}

/// Pesos in hundredths for `amount` units at `rateHundredths`.
public func toPesosHundredths(_ amount: Double, _ rateHundredths: Double) -> Int {
    Int((amount * rateHundredths).rounded())
}

/// Units of the currency in hundredths for `pesos` at `rateHundredths`.
public func toForeignHundredths(_ pesos: Double, _ rateHundredths: Double) -> Int {
    rateHundredths > 0 ? Int((pesos * 10000 / rateHundredths).rounded()) : 0
}

/// The dollar amounts the watch's converter steps through as the Digital Crown turns: by 1 up to
/// 20, by 5 up to 100, by 50 up to 1,000, by 500 up to 10,000 and by 5,000 up to 100,000.
public let converterAmounts: [Int] = {
    var amounts = Array(1...20)
    for (step, limit) in [(5, 100), (50, 1_000), (500, 10_000), (5_000, 100_000)] {
        while let last = amounts.last, last < limit { amounts.append(last + step) }
    }
    return amounts
}()

/// Where the converter starts: 100 dollars.
public let converterStart = converterAmounts.firstIndex(of: 100) ?? 0

/// The amount at a crown position, which is clamped to the list.
public func converterAmount(at position: Double) -> Int {
    let index = position.isFinite ? Int(position.rounded()) : converterStart
    return converterAmounts[min(max(index, 0), converterAmounts.count - 1)]
}
