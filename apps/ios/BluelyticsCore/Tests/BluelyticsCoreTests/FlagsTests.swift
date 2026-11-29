import XCTest
@testable import BluelyticsCore

final class FlagsTests: XCTestCase {
    func testCountryFromCode() {
        XCTAssertEqual(currencyFlag("ARS"), "🇦🇷")
        XCTAssertEqual(currencyFlag("USD"), "🇺🇸")
        XCTAssertEqual(currencyFlag("GBP"), "🇬🇧")
        XCTAssertEqual(currencyFlag("brl"), "🇧🇷")
    }

    func testEuroUsesTheEUFlag() {
        XCTAssertEqual(currencyFlag("EUR"), "🇪🇺")
    }

    func testNoFlagForCodesThatAreNotOneCountry() {
        for code in ["XAF", "XOF", "XCD", "XPF", "XDR", "XAG", "ANG"] {
            XCTAssertNil(currencyFlag(code), code)
        }
    }

    func testRejectsAnythingButThreeLetters() {
        for code in ["", "US", "USDT", "U$D", "blue_euro"] {
            XCTAssertNil(currencyFlag(code), code)
        }
    }
}
