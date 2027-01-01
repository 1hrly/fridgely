-- Wrong passwords on the private pages (stats and rahul), counted exactly: the edge rate limiter let bursts through.
-- `caller` is a keyed hash of the address, never the address. Rows are deleted hourly once a day old.
CREATE TABLE login_attempts (
  id INTEGER PRIMARY KEY,
  caller TEXT NOT NULL,
  at INTEGER NOT NULL
);
CREATE INDEX login_attempts_caller ON login_attempts (caller, at);
