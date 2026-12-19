-- Membership is independent of inventory sync. Only a public member ID goes to peers.
CREATE TABLE household_members (
  user_id TEXT PRIMARY KEY,
  id TEXT NOT NULL UNIQUE,
  home TEXT NOT NULL,
  nickname TEXT NOT NULL,
  shopping_until INTEGER,
  invite_hash TEXT UNIQUE,
  invite_until INTEGER
);
CREATE INDEX household_by_home ON household_members(home);

CREATE TABLE household_entries (
  id TEXT PRIMARY KEY,
  home TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('buy', 'claim')),
  label TEXT NOT NULL,
  label_key TEXT NOT NULL,
  author TEXT REFERENCES household_members(id) ON DELETE SET NULL,
  expires INTEGER,
  UNIQUE (home, kind, label_key)
);
