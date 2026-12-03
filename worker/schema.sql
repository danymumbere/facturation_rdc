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

-- Tables relationnelles (projection des documents synchronisés) : base de l'API REST de consultation et des statistiques SQL.
CREATE TABLE IF NOT EXISTS subscribers (
  id TEXT PRIMARY KEY, client_no TEXT NOT NULL, name TEXT NOT NULL, utility TEXT NOT NULL, category TEXT, quarter TEXT,
  meter_no TEXT, status TEXT, prepaid INTEGER NOT NULL DEFAULT 0, archived INTEGER NOT NULL DEFAULT 0,
  last_index REAL NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sub_client ON subscribers (client_no);
CREATE TABLE IF NOT EXISTS invoices (
  id TEXT PRIMARY KEY, number TEXT, sub_id TEXT NOT NULL, utility TEXT, kind TEXT, period TEXT,
  ht REAL, tva REAL, penalty REAL, total REAL, cancelled INTEGER NOT NULL DEFAULT 0, date TEXT, due TEXT, updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_inv_sub ON invoices (sub_id);
CREATE INDEX IF NOT EXISTS idx_inv_date ON invoices (date);
CREATE TABLE IF NOT EXISTS payments (
  id TEXT PRIMARY KEY, invoice_id TEXT NOT NULL, sub_id TEXT NOT NULL, amount_cdf REAL NOT NULL, method TEXT, agent TEXT, date TEXT, updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_pay_inv ON payments (invoice_id);
CREATE TABLE IF NOT EXISTS readings (
  id TEXT PRIMARY KEY, sub_id TEXT NOT NULL, invoice_id TEXT, period TEXT, old_index REAL, new_index REAL, consumption REAL,
  anomaly TEXT, lat REAL, lng REAL, photo_id TEXT, agent TEXT, date TEXT, updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_read_sub ON readings (sub_id);
