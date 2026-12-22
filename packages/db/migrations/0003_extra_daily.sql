-- One row per weekday and extra rate (MEP, CCL, cripto…): the last quote seen that day. extra_rates only
-- keeps the current value, so this is the only history of these rates. It starts when this is deployed.
CREATE TABLE extra_daily (
  day TEXT NOT NULL,
  code TEXT NOT NULL,
  buy_cents INTEGER,
  sell_cents INTEGER,
  source TEXT NOT NULL,
  source_ts TEXT NOT NULL,
  PRIMARY KEY (day, code)
) WITHOUT ROWID;
