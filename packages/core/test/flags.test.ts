import { describe, expect, it } from 'vitest';
import { currencyFlag } from '../src/flags.ts';

describe('currencyFlag', () => {
  it('builds the flag from the country part of the code', () => {
    expect(currencyFlag('ARS')).toBe('🇦🇷');
    expect(currencyFlag('USD')).toBe('🇺🇸');
    expect(currencyFlag('GBP')).toBe('🇬🇧');
    expect(currencyFlag('brl')).toBe('🇧🇷');
  });

  it('uses the EU flag for the euro', () => {
    expect(currencyFlag('EUR')).toBe('🇪🇺');
  });

  it('has no flag for codes that are not one country', () => {
    for (const code of ['XAF', 'XOF', 'XCD', 'XPF', 'XDR', 'XAG', 'ANG']) expect(currencyFlag(code)).toBeNull();
  });

  it('rejects anything that is not a three-letter code', () => {
    for (const code of ['', 'US', 'USDT', 'U$D', 'blue_euro']) expect(currencyFlag(code)).toBeNull();
  });
});
