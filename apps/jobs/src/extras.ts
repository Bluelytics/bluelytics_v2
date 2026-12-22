import { insertObservationsStatements, runBatch, upsertExtraDailyStatements, upsertExtraRatesStatements } from '@bluelytics/db';
import { ambitoExtras, fetchExtras } from '@bluelytics/scrapers';
import type { Deps } from './deps.ts';

/**
 * Reads the other dollar rates (MEP, CCL, cripto…): the current values go to `extra_rates` and each
 * day's last quote to `extra_daily`. Runs on every tick, and in the daily step, which picks up what
 * was still moving when the window closed. A source that fails leaves the stored values as they were.
 * Returns how many rates were read.
 */
export async function captureExtras(deps: Deps, now: string): Promise<number> {
  const { observation, rates } = await fetchExtras(ambitoExtras, { fetch: deps.fetch, now });
  await runBatch(
    deps.db,
    insertObservationsStatements(deps.db, [observation]),
    upsertExtraRatesStatements(deps.db, rates),
    upsertExtraDailyStatements(deps.db, rates),
  );
  return rates.length;
}
