-- A new generation after deletion invalidates old sessions and cached AI results.
CREATE TABLE apple_sessions (
  subject TEXT PRIMARY KEY,
  generation TEXT NOT NULL,
  expires INTEGER NOT NULL
);

CREATE TABLE household_blocks (
  blocker TEXT NOT NULL,
  blocked TEXT NOT NULL,
  PRIMARY KEY (blocker, blocked),
  CHECK (blocker <> blocked)
);

CREATE VIEW visible_members AS
  SELECT viewer.user_id AS viewer, peer.* FROM household_members viewer
  JOIN household_members peer ON viewer.home = peer.home
  WHERE NOT EXISTS (SELECT 1 FROM household_blocks b
    WHERE (b.blocker = viewer.user_id AND b.blocked = peer.user_id)
       OR (b.blocked = viewer.user_id AND b.blocker = peer.user_id));

CREATE TABLE review_inbox (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL CHECK (kind IN ('recipe', 'answer', 'scan', 'plate', 'entry', 'member', 'support')),
  reporter TEXT,
  subject TEXT,
  content TEXT NOT NULL,
  reply_to TEXT,
  created_at INTEGER NOT NULL DEFAULT (unixepoch()),
  resolved_at INTEGER
);
CREATE INDEX inbox_by_age ON review_inbox(created_at);
