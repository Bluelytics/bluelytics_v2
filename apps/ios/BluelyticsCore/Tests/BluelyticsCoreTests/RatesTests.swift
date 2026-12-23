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
        XCTAssertEqual(latest.rates, [.blue, .oficial, .blueSecond, .oficialSecond])
        XCTAssertEqual(latest.quote(.oficial), latest.oficial)
        XCTAssertEqual(Latest(blue: Quote(1, 2), blueEuro: Quote(3, 4)).rates, [.blue, .blueSecond])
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
        XCTAssertNil(snapshot.move(.blueSecond, .sell))
        XCTAssertNil(snapshot.move(.oficialSecond, .buy))
    }

    func testStrings() {
        XCTAssertEqual(Strings.es.todayTitle, "Dólar blue hoy")
        XCTAssertEqual(Strings.en.todayTitle, "Blue dollar today")
        XCTAssertEqual(Strings.es.todayTitle(.oficialSecond), "Euro oficial hoy")
        XCTAssertEqual(Strings.en.todayTitle(.oficial), "Official dollar today")
        XCTAssertEqual(Rate.allCases.map { Strings.es.rateShort($0) }, ["Blue", "Oficial", "€ Blue", "€ Oficial"])
        XCTAssertEqual(Side.allCases.map(Strings.en.sideName), ["Sell", "Buy", "Average"])
    }

    func testAnotherSecondCurrencyGoesThroughTheDollar() {
        let rows = [Currency(code: "BRL", name: "Real brasileño", perUsdHundredths: 568), Currency(code: "GBP", name: "Libra esterlina", perUsdHundredths: 78),
                    Currency(code: "CLP", name: "Peso chileno", perUsdHundredths: 101_244)]
        let latest = Latest(blue: Quote(169_000, 171_000), oficial: Quote(160_500, 165_500), blueEuro: Quote(179_800, 181_900), oficialEuro: Quote(170_700, 176_100))
        func showing(_ code: String) -> Latest { latest.showing(secondCurrency(code, rows, .es)) }
        XCTAssertEqual(latest.quote(.blueSecond), latest.blueEuro, "the euro until another is chosen")
        XCTAssertEqual(showing("BRL").quote(.blueSecond), Quote(29_754, 30_106))
        XCTAssertEqual(showing("BRL").quote(.oficialSecond), Quote(28_257, 29_137))
        XCTAssertEqual(showing("GBP").quote(.blueSecond), Quote(216_700, 219_200), "whole pesos from 1,000 up")
        let clp = showing("CLP")
        XCTAssertEqual(clp.secondUnits, 100, "one is worth less than 10 pesos")
        XCTAssertEqual(clp.quote(.blueSecond), Quote(16_692, 16_890))
        XCTAssertEqual(Latest(blue: latest.blue).showing(clp.second).rates, [.blue, .blueSecond])

        let es = Strings.es, en = Strings.en, brl = secondCurrency("BRL", rows, .es)
        XCTAssertEqual(es.todayTitle(.blueSecond, brl), "Real blue hoy")
        XCTAssertEqual(en.todayTitle(.oficialSecond, secondCurrency("GBP", rows, .en)), "Official pound today")
        XCTAssertEqual(es.todayTitle(.blueSecond, clp.second), "Peso chileno blue hoy")
        XCTAssertEqual(es.rateShort(.blueSecond, brl), "R$ Blue")
        XCTAssertEqual(es.rateLabel(.oficialSecond, brl, units: 1), "Real oficial")
        XCTAssertEqual(es.rateLabel(.blueSecond, clp.second, units: 100), "100 CLP blue")
    }

    func testTheSavedSecondCurrencyBeforeAndAfterTheListLoads() {
        let latest = Latest(blue: Quote(169_000, 171_000), blueEuro: Quote(179_800, 181_900))
        XCTAssertNil(latest.showing(secondCurrency("BRL", [], .es)).quote(.blueSecond), "never the euro's price under another name")
        let rows = [Currency(code: "BRL", name: "Real brasileño", perUsdHundredths: 568), Currency(code: "USD", name: "Dólar", perUsdHundredths: 100)]
        XCTAssertEqual(secondCurrency("XXX", rows, .es), .euro, "no longer listed")
        XCTAssertEqual(secondCurrencies(rows, .es).map(\.code), ["EUR", "BRL"], "every one but the dollar")
    }

    @MainActor
    func testTheChosenSecondCurrencyIsRemembered() {
        let prefs = MemoryPreferences()
        let settings = Settings(prefs: prefs, deviceLocale: .es)
        XCTAssertEqual(settings.second, "EUR")
        settings.setSecond("BRL")
        XCTAssertEqual(Settings(prefs: prefs, deviceLocale: .es).second, "BRL")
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
