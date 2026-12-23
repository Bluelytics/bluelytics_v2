// What the Apple Watch app and the widgets (iPhone and watch) show: the live quotes, their move
// against the previous close, the gap, and the last weeks of the blue sell price for a sparkline.
// Two small requests (latest, recent) and no cache: widgets and the watch fetch on their own.
import Foundation

public struct Glance: Equatable, Sendable {
    public let snapshot: Snapshot
    /// The blue quotes of the last `sparkDays` days that have one, oldest first, ending with the
    /// live quote when it is newer than the last close.
    public let blueDays: [Quote]
    /// The same for the official dollar.
    public let oficialDays: [Quote]

    public init(snapshot: Snapshot, blueDays: [Quote], oficialDays: [Quote]) {
        self.snapshot = snapshot
        self.blueDays = blueDays
        self.oficialDays = oficialDays
    }

    public var latest: Latest { snapshot.latest }

    /// The blue sell price over those days: what the widgets draw.
    public var spark: [Int] { spark(.blue, .sell) }

    /// One price of a rate over those days; empty for the second currency, which has no daily series.
    public func spark(_ rate: Rate, _ side: Side) -> [Int] {
        switch rate {
        case .blue: return blueDays.map { $0.value(side) }
        case .oficial: return oficialDays.map { $0.value(side) }
        case .blueSecond, .oficialSecond: return []
        }
    }

    /// Builds the glance from the two feeds' bodies.
    public static func of(latest latestBody: String, recent recentBody: String, sparkDays: Int = 30) throws -> Glance {
        let latest = Latest.from(try JSON.parse(latestBody))
        let days = parseEvolution(try JSON.parse(recentBody))
        let snapshot = Snapshot.of(latest, days)
        func tail(_ rate: Rate) -> [Quote] {
            var quotes = days.compactMap { $0.quote(rate) }.suffix(sparkDays).map { $0 }
            if let live = latest.quote(rate), let updatedAt = latest.updatedAt,
               let lastDay = days.last(where: { $0.quote(rate) != nil })?.day, lastDay < artDay(updatedAt) {
                quotes.append(live)
                if quotes.count > sparkDays { quotes.removeFirst() }
            }
            return quotes
        }
        return Glance(snapshot: snapshot, blueDays: tail(.blue), oficialDays: tail(.oficial))
    }

    /// A sample for widget placeholders and previews: blue 1690/1710 against 1700 the day before,
    /// official 1610/1630.
    public static let sample: Glance = {
        let latest = Latest(blue: Quote(169_000, 171_000), oficial: Quote(161_000, 163_000),
                            blueEuro: Quote(183_500, 186_000), oficialEuro: Quote(175_000, 177_500),
                            updatedAt: Date(timeIntervalSince1970: 1_795_645_260))
        let snapshot = Snapshot(latest: latest, previousDay: "2026-11-24",
                                blueMove: Move.between(171_000, 170_000), oficialMove: Move.between(163_000, 161_500),
                                gap: gapRatio(171_000, 163_000),
                                previousBlue: Quote(168_000, 170_000), previousOficial: Quote(159_500, 161_500))
        let blue = [155_000, 155_500, 154_000, 153_500, 156_000, 158_000, 160_500, 161_000, 163_500, 166_500, 168_000, 170_000, 171_000]
        let oficial = [152_000, 152_500, 153_000, 153_000, 154_500, 155_000, 156_500, 157_000, 158_500, 159_500, 160_500, 161_500, 163_000]
        return Glance(snapshot: snapshot, blueDays: blue.map { Quote($0 - 2_000, $0) }, oficialDays: oficial.map { Quote($0 - 2_000, $0) })
    }()
}

extension BluelyticsAPI {
    /// Fetches `latest` and `recent` in parallel.
    public func glance(sparkDays: Int = 30) async throws -> Glance {
        async let latest = fetch(.latest)
        async let recent = fetch(.recent)
        return try Glance.of(latest: try await latest, recent: try await recent, sparkDays: sparkDays)
    }
}
