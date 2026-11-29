/**
 * The flag emoji for a currency, from its ISO 4217 code. For national currencies the first two
 * letters are the ISO 3166 country code (ARS → AR, GBP → GB), and a flag emoji is just those two
 * letters as regional indicator symbols. Kept in step with the Swift and Kotlin copies in the apps.
 *
 * No flag when the code isn't one country's: the X… codes (CFA francs, East Caribbean dollar, CFP
 * franc, SDR, metals) and ANG (the Netherlands Antilles no longer exist). EUR gets the EU flag.
 */
const NO_FLAG = new Set(['ANG']);

export function currencyFlag(code: string): string | null {
  const upper = code.toUpperCase();
  if (!/^[A-Z]{3}$/.test(upper) || upper.startsWith('X') || NO_FLAG.has(upper)) return null;
  const region = upper === 'EUR' ? 'EU' : upper.slice(0, 2);
  return String.fromCodePoint(...[...region].map((letter) => 0x1f1e6 + letter.charCodeAt(0) - 65));
}
