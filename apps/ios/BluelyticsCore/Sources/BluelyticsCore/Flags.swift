// The flag emoji for a currency, from its ISO 4217 code. For national currencies the first two
// letters are the ISO 3166 country code (ARS → AR, GBP → GB), and a flag emoji is those two letters
// as regional indicator symbols. Same rules as packages/core/src/flags.ts and the Android app.
//
// No flag when the code isn't one country's: the X… codes (CFA francs, East Caribbean dollar, CFP
// franc, SDR, metals) and ANG (the Netherlands Antilles no longer exist). EUR gets the EU flag.

private let noFlag: Set<String> = ["ANG"]

public func currencyFlag(_ code: String) -> String? {
    let upper = code.uppercased()
    let letters = Array(upper.unicodeScalars)
    guard letters.count == 3, letters.allSatisfy({ $0.value >= 65 && $0.value <= 90 }),
          letters[0] != "X", !noFlag.contains(upper) else { return nil }
    let region = upper == "EUR" ? Array("EU".unicodeScalars) : Array(letters.prefix(2))
    var flag = ""
    for letter in region {
        guard let scalar = Unicode.Scalar(0x1F1E6 + letter.value - 65) else { return nil }
        flag.unicodeScalars.append(scalar)
    }
    return flag
}
