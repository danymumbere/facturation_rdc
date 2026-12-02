CREATE TABLE IF NOT EXISTS docs (
  kind       TEXT    NOT NULL,
  id         TEXT    NOT NULL,
  data       TEXT    NOT NULL,
  updated_at INTEGER NOT NULL,
  server_ts  INTEGER NOT NULL,
  sub_id     TEXT    NOT NULL DEFAULT '',
  ref_id     TEXT    NOT NULL DEFAULT '',
  PRIMARY KEY (kind, id)
);
CREATE INDEX IF NOT EXISTS idx_docs_ts  ON docs (server_ts);
CREATE INDEX IF NOT EXISTS idx_docs_sub ON docs (sub_id);
CREATE INDEX IF NOT EXISTS idx_docs_ref ON docs (kind, ref_id);

CREATE TABLE IF NOT EXISTS users (
  id           TEXT PRIMARY KEY,
  username     TEXT UNIQUE NOT NULL,
  name         TEXT NOT NULL,
  role         TEXT NOT NULL,
  sub_id       TEXT,
  pass_hash    TEXT NOT NULL,
  salt         TEXT NOT NULL,
  iter         INTEGER NOT NULL,
  active       INTEGER NOT NULL DEFAULT 1,
  fails        INTEGER NOT NULL DEFAULT 0,
  locked_until INTEGER NOT NULL DEFAULT 0,
  created_at   INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS mm_tx (
  ref          TEXT PRIMARY KEY,
  invoice_id   TEXT NOT NULL,
  sub_id       TEXT NOT NULL,
  amount       REAL NOT NULL,
  currency     TEXT NOT NULL,
  amount_cdf   REAL NOT NULL,
  phone        TEXT NOT NULL,
  status       TEXT NOT NULL,
  order_number TEXT,
  user_id      TEXT,
  created_at   INTEGER NOT NULL,
  updated_at   INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_mm_inv ON mm_tx (invoice_id);
