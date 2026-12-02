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

/// The quotes of `/v2/latest`.
public enum Rate: String, CaseIterable, Sendable {
    case blue
    case oficial
    case blueEuro
    case oficialEuro

    /// The daily series has the two dollars only: the euros have no previous close and no chart.
    public var hasHistory: Bool { self == .blue || self == .oficial }
}

extension Latest {
    public func quote(_ rate: Rate) -> Quote? {
        switch rate {
        case .blue: return blue
        case .oficial: return oficial
        case .blueEuro: return blueEuro
        case .oficialEuro: return oficialEuro
        }
    }

    /// The rates that have a quote now, in the order of `Rate`.
    public var rates: [Rate] { Rate.allCases.filter { quote($0) != nil } }
}

extension DayRates {
    public func quote(_ rate: Rate) -> Quote? {
        switch rate {
        case .blue: return blue
        case .oficial: return oficial
        case .blueEuro, .oficialEuro: return nil
        }
    }
}
