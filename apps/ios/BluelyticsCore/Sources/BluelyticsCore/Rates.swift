// The rates with a quote of their own and the three prices of a quote, for the screens where the
// person chooses which rate and which price to look at (Today's main panel, the watch app).
import Foundation

/// Which price of a quote is shown large.
public enum Side: String, CaseIterable, Sendable {
    case sell
    case buy
    case average

    /// Sell → buy → average → sell.
    public var next: Side {
        switch self {
        case .sell: return .buy
        case .buy: return .average
        case .average: return .sell
        }
    }

    public var previous: Side { next.next }
}

extension Quote {
    public func value(_ side: Side) -> Int {
        switch side {
        case .sell: return sell
        case .buy: return buy
        case .average: return average
        }
    }
}

/// What Today and the watch quote: the dollar, and a second currency that the person chooses (the euro
/// until then).
public enum Rate: String, CaseIterable, Sendable {
    case blue
    case oficial
    case blueSecond
    case oficialSecond

    public var isSecond: Bool { self == .blueSecond || self == .oficialSecond }

    /// The daily series has the two dollars only: the second currency has no previous close and no chart.
    public var hasHistory: Bool { self == .blue || self == .oficial }
}

extension Latest {
    public func quote(_ rate: Rate) -> Quote? {
        switch rate {
        case .blue: return blue
        case .oficial: return oficial
        case .blueSecond: return secondQuote(blue, euro: blueEuro)
        case .oficialSecond: return secondQuote(oficial, euro: oficialEuro)
        }
    }

    /// The same quotes with another second currency.
    public func showing(_ currency: CalcCurrency) -> Latest {
        var copy = self
        copy.second = currency
        return copy
    }

    /// How many units of the second currency its quotes are for: 1, or 100, 1,000… when one unit is
    /// worth less than 10 pesos (`100 CLP`). Set by the blue price, so both rates use the same.
    public var secondUnits: Int {
        guard let rate = rateFor(second, usd: (blue ?? oficial)?.sell, eur: (blueEuro ?? oficialEuro)?.sell), rate > 0 else { return 1 }
        var units = 1
        while rate * Double(units) < 1_000 && units < 1_000_000_000 { units *= units == 1 ? 100 : 10 }
        return units
    }

    /// The euro has published quotes; any other currency goes through the dollar. Whole pesos from
    /// 1,000 up, like the published ones.
    private func secondQuote(_ usd: Quote?, euro: Quote?) -> Quote? {
        guard let buy = rateFor(second, usd: usd?.buy, eur: euro?.buy), let sell = rateFor(second, usd: usd?.sell, eur: euro?.sell) else { return nil }
        let units = Double(secondUnits)
        func rounded(_ rate: Double) -> Int {
            let price = rate * units
            return price >= 100_000 ? Int((price / 100).rounded()) * 100 : Int(price.rounded())
        }
        return Quote(rounded(buy), rounded(sell))
    }

    /// The rates that have a quote now, in the order of `Rate`.
    public var rates: [Rate] { Rate.allCases.filter { quote($0) != nil } }
}

extension DayRates {
    public func quote(_ rate: Rate) -> Quote? {
        switch rate {
        case .blue: return blue
        case .oficial: return oficial
        case .blueSecond, .oficialSecond: return nil
        }
    }
}
