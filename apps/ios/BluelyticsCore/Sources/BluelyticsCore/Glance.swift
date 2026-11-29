// What the Apple Watch app and the widgets (iPhone and watch) show: the live quotes, their move
// against the previous close, the gap, and the last weeks of the blue sell price for a sparkline.
// Two small requests (latest, recent) and no cache: widgets and the watch fetch on their own.
import Foundation

public struct Glance: Equatable, Sendable {
    public let snapshot: Snapshot
    /// Blue sell price of the last `sparkDays` days with a blue quote, oldest first, ending with
    /// the live price when it is newer than the last close.
    public let spark: [Int]

    public init(snapshot: Snapshot, spark: [Int]) {
        self.snapshot = snapshot
        self.spark = spark
    }

    public var latest: Latest { snapshot.latest }

    /// Builds the glance from the two feeds' bodies.
    public static func of(latest latestBody: String, recent recentBody: String, sparkDays: Int = 30) throws -> Glance {
        let latest = Latest.from(try JSON.parse(latestBody))
        let days = parseEvolution(try JSON.parse(recentBody))
        let snapshot = Snapshot.of(latest, days)
        var spark = days.compactMap { $0.blue?.sell }.suffix(sparkDays).map { $0 }
        if let live = latest.blue?.sell, let updatedAt = latest.updatedAt,
           let lastDay = days.last(where: { $0.blue != nil })?.day, lastDay < artDay(updatedAt) {
            spark.append(live)
            if spark.count > sparkDays { spark.removeFirst() }
        }
        return Glance(snapshot: snapshot, spark: spark)
    }

    /// A sample for widget placeholders and previews: blue 1690/1710 against 1700 the day before,
    /// official 1610/1630.
    public static let sample: Glance = {
        let latest = Latest(blue: Quote(169_000, 171_000), oficial: Quote(161_000, 163_000),
                            blueEuro: Quote(183_500, 186_000), oficialEuro: Quote(175_000, 177_500),
                            updatedAt: Date(timeIntervalSince1970: 1_795_645_260))
        let snapshot = Snapshot(latest: latest, previousDay: "2026-11-24",
                                blueMove: Move.between(171_000, 170_000), oficialMove: Move.between(163_000, 161_500),
                                gap: gapRatio(171_000, 163_000))
        let spark = [155_000, 155_500, 154_000, 153_500, 156_000, 158_000, 160_500, 161_000, 163_500, 166_500, 168_000, 170_000, 171_000]
        return Glance(snapshot: snapshot, spark: spark)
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
