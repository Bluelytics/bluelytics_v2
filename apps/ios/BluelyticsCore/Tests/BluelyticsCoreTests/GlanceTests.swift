import XCTest
@testable import BluelyticsCore

final class GlanceTests: XCTestCase {
    func testBuildsTheSnapshotAndSparkFromTheFixtures() throws {
        let glance = try Glance.of(latest: fixture("latest"), recent: fixture("recent"))
        let latest = Latest.from(json(fixture("latest")))
        let days = parseEvolution(json(fixture("recent")))
        XCTAssertEqual(glance.snapshot, Snapshot.of(latest, days))
        XCTAssertNotNil(glance.snapshot.blueMove)
        XCTAssertLessThanOrEqual(glance.spark.count, 30)
        XCTAssertFalse(glance.spark.isEmpty)
        // The last point is the live price.
        XCTAssertEqual(glance.spark.last, latest.blue?.sell)
    }

    func testSparkKeepsTheRequestedLength() throws {
        let glance = try Glance.of(latest: fixture("latest"), recent: fixture("recent"), sparkDays: 5)
        XCTAssertEqual(glance.spark.count, 5)
    }

    func testDoesNotRepeatTodaysCloseAsTheLivePoint() throws {
        // Today's close already in the series: the live price is not appended a second time.
        let latest = Latest.from(json(fixture("latest")))
        let days = parseEvolution(json(fixture("recent")))
        let last = try XCTUnwrap(days.last { $0.blue != nil })
        let sameDay = """
        {"blue":{"value_buy":\(Double(last.blue!.buy) / 100),"value_sell":\(Double(last.blue!.sell) / 100)},"last_update":"\(last.day)T15:00:00-03:00"}
        """
        let glance = try Glance.of(latest: sameDay, recent: fixture("recent"), sparkDays: 400)
        XCTAssertEqual(glance.spark, days.compactMap { $0.blue?.sell })
        XCTAssertNotNil(latest.blue)
    }

    func testFetchesBothFeeds() async throws {
        let client = FixtureClient()
        let glance = try await BluelyticsAPI(client: client).glance()
        XCTAssertEqual(Set(client.log.map { feed(for: $0) }), [.latest, .recent])
        XCTAssertEqual(glance, try Glance.of(latest: fixture("latest"), recent: fixture("recent")))
    }

    func testFailsWhenAFeedFails() async {
        do {
            _ = try await BluelyticsAPI(client: FixtureClient(fail: [.recent])).glance()
            XCTFail("expected an error")
        } catch {}
    }

    func testSampleIsComplete() {
        let sample = Glance.sample
        XCTAssertEqual(sample.latest.blue?.sell, 171_000)
        XCTAssertEqual(sample.snapshot.blueMove?.delta, 1_000)
        XCTAssertNotNil(sample.snapshot.gap)
        XCTAssertGreaterThan(sample.spark.count, 2)
    }
}
