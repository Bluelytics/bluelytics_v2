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

    func testTheOfficialDollarHasItsOwnDaysAndEverySide() throws {
        let glance = try Glance.of(latest: fixture("latest"), recent: fixture("recent"), sparkDays: 10)
        let latest = Latest.from(json(fixture("latest")))
        XCTAssertEqual(glance.oficialDays.count, 10)
        XCTAssertEqual(glance.oficialDays.last, latest.oficial)
        XCTAssertEqual(glance.spark(.oficial, .sell).last, latest.oficial?.sell)
        XCTAssertEqual(glance.spark(.blue, .buy), glance.blueDays.map(\.buy))
        XCTAssertEqual(glance.spark(.blue, .average).last, latest.blue?.average)
        XCTAssertEqual(glance.spark, glance.spark(.blue, .sell))
        XCTAssertTrue(glance.spark(.blueSecond, .sell).isEmpty)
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
        XCTAssertEqual(sample.spark.last, 171_000)
        XCTAssertEqual(sample.snapshot.move(.blue, .sell), sample.snapshot.blueMove)
        XCTAssertEqual(sample.snapshot.move(.oficial, .sell), sample.snapshot.oficialMove)
        XCTAssertEqual(sample.spark(.oficial, .sell).last, 163_000)
    }
}
