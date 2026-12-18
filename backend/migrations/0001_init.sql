-- DropCode schema
CREATE TABLE IF NOT EXISTS users (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  phone       TEXT NOT NULL UNIQUE,
  role        TEXT NOT NULL CHECK (role IN ('buyer','vendor','rider')),
  created_at  INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS sessions (
  token       TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL REFERENCES users(id),
  created_at  INTEGER NOT NULL
);

-- status: draft -> awaiting_payment -> locked -> paid | refunded | expired | failed
CREATE TABLE IF NOT EXISTS orders (
  id               TEXT PRIMARY KEY,
  code             TEXT NOT NULL UNIQUE,
  vendor_id        TEXT NOT NULL REFERENCES users(id),
  buyer_id         TEXT REFERENCES users(id),
  rider_id         TEXT REFERENCES users(id),
  item             TEXT NOT NULL,
  note             TEXT,
  address          TEXT,
  amount_ngn       INTEGER NOT NULL,
  delivery_fee_ngn INTEGER NOT NULL DEFAULT 0,
  amount_shannons  TEXT NOT NULL,
  fee_shannons     TEXT NOT NULL,
  status           TEXT NOT NULL DEFAULT 'draft',
  payment_hash     TEXT,
  invoice_address  TEXT,
  rider_paid       INTEGER NOT NULL DEFAULT 0,
  rider_invoice    TEXT,
  last_error       TEXT,
  created_at       INTEGER NOT NULL,
  updated_at       INTEGER NOT NULL,
  locked_at        INTEGER,
  paid_at          INTEGER,
  refunded_at      INTEGER,
  expires_at       INTEGER
);
CREATE INDEX IF NOT EXISTS orders_vendor ON orders(vendor_id, created_at);
CREATE INDEX IF NOT EXISTS orders_buyer  ON orders(buyer_id, created_at);
CREATE INDEX IF NOT EXISTS orders_rider  ON orders(rider_id, created_at);
CREATE INDEX IF NOT EXISTS orders_status ON orders(status);

CREATE TABLE IF NOT EXISTS events (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  order_id    TEXT NOT NULL REFERENCES orders(id),
  type        TEXT NOT NULL,
  detail      TEXT,
  created_at  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS events_order ON events(order_id, id);

-- Only used when FIBER_MODE = "mock": a simulator that follows Fiber's invoice rules.
CREATE TABLE IF NOT EXISTS mock_invoices (
  payment_hash     TEXT PRIMARY KEY,
  node             TEXT NOT NULL,
  invoice_address  TEXT NOT NULL UNIQUE,
  amount           TEXT NOT NULL,
  is_hold          INTEGER NOT NULL,
  preimage         TEXT,
  status           TEXT NOT NULL,
  received_at      INTEGER,
  expires_at       INTEGER NOT NULL,
  created_at       INTEGER NOT NULL
);
