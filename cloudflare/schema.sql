-- One row per counted download. No IP addresses or user agents are stored.
CREATE TABLE IF NOT EXISTS downloads (
  id       INTEGER PRIMARY KEY,
  ts       INTEGER NOT NULL,          -- unix ms
  app      TEXT    NOT NULL,          -- e.g. storage-sweep
  version  TEXT,
  country  TEXT,                      -- two-letter code from Cloudflare
  referrer TEXT,                      -- host only, e.g. unclejabs.com
  platform TEXT,                      -- macOS / Windows / other (from the browser)
  kind     TEXT NOT NULL DEFAULT 'download'   -- 'download' or 'update' (in-app updater)
);
CREATE INDEX IF NOT EXISTS downloads_app_ts ON downloads (app, ts);
