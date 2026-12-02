import XCTest
@testable import BluelyticsCore

final class RatesTests: XCTestCase {
    func testSidesOfAQuote() {
        let quote = Quote(167_500, 169_500)
        XCTAssertEqual(quote.value(.sell), 169_500)
        XCTAssertEqual(quote.value(.buy), 167_500)
        XCTAssertEqual(quote.value(.average), 168_500)
        XCTAssertEqual(Side.allCases.map(\.next), [.buy, .average, .sell])
        XCTAssertEqual(Side.allCases.map(\.previous), [.average, .sell, .buy])
    }

    func testRatesWithAQuote() {
        let latest = Latest.from(json(fixture("latest")))
        XCTAssertEqual(latest.rates, [.blue, .oficial, .blueEuro, .oficialEuro])
        XCTAssertEqual(latest.quote(.oficial), latest.oficial)
        XCTAssertEqual(Latest(blue: Quote(1, 2), blueEuro: Quote(3, 4)).rates, [.blue, .blueEuro])
        XCTAssertEqual(Rate.allCases.filter(\.hasHistory), [.blue, .oficial])
    }

    func testMovesOfEverySideAgainstThePreviousClose() throws {
        let latest = Latest.from(json(fixture("latest")))
        let days = parseEvolution(json(fixture("recent")))
        let snapshot = Snapshot.of(latest, days)
        let previous = try XCTUnwrap(days.last { $0.day == snapshot.previousDay })
        XCTAssertEqual(snapshot.previousBlue, previous.blue)
        XCTAssertEqual(snapshot.previousOficial, previous.oficial)
        XCTAssertEqual(snapshot.move(.blue, .sell), snapshot.blueMove)
        XCTAssertEqual(snapshot.move(.oficial, .sell), snapshot.oficialMove)
        let blue = try XCTUnwrap(latest.blue), before = try XCTUnwrap(previous.blue)
        XCTAssertEqual(snapshot.move(.blue, .buy)?.delta, blue.buy - before.buy)
        XCTAssertEqual(snapshot.move(.blue, .average)?.delta, blue.average - before.average)
        XCTAssertNil(snapshot.move(.blueEuro, .sell))
        XCTAssertNil(snapshot.move(.oficialEuro, .buy))
    }

    func testStrings() {
        XCTAssertEqual(Strings.es.todayTitle, "Dólar blue hoy")
        XCTAssertEqual(Strings.en.todayTitle, "Blue dollar today")
        XCTAssertEqual(Strings.es.todayTitle(.oficialEuro), "Euro oficial hoy")
        XCTAssertEqual(Strings.en.todayTitle(.oficial), "Official dollar today")
        XCTAssertEqual(Rate.allCases.map(Strings.es.rateShort), ["Blue", "Oficial", "€ Blue", "€ Oficial"])
        XCTAssertEqual(Side.allCases.map(Strings.en.sideName), ["Sell", "Buy", "Average"])
    }

    @MainActor
    func testTheChosenSideIsRemembered() {
        let prefs = MemoryPreferences()
        let settings = Settings(prefs: prefs, deviceLocale: .es)
        XCTAssertEqual(settings.side, .sell)
        var changes = 0
        settings.onChange = { changes += 1 }
        settings.setSide(.buy)
        settings.setSide(.buy)
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(Settings(prefs: prefs, deviceLocale: .es).side, .buy)
        XCTAssertEqual(Settings(prefs: MemoryPreferences(["side": "nonsense"]), deviceLocale: .es).side, .sell)
    }

    func testConverterAmounts() {
        XCTAssertEqual(converterAmounts.first, 1)
        XCTAssertEqual(converterAmounts.last, 100_000)
        XCTAssertEqual(converterAmounts, converterAmounts.sorted())
        XCTAssertEqual(Set(converterAmounts).count, converterAmounts.count)
        for amount in [20, 25, 100, 150, 1_000, 1_500, 10_000, 15_000] { XCTAssertTrue(converterAmounts.contains(amount), "\(amount)") }
        XCTAssertFalse(converterAmounts.contains(21))
        XCTAssertEqual(converterAmount(at: Double(converterStart)), 100)
        XCTAssertEqual(converterAmount(at: -5), 1)
        XCTAssertEqual(converterAmount(at: 1e9), 100_000)
        XCTAssertEqual(converterAmount(at: .nan), 100)
        XCTAssertEqual(converterAmount(at: 0.6), 2)
    }
}
