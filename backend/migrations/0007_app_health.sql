-- Operational health for stats.1hrl.com. No account, grocery or personal data.
-- install_id is a random UUID the app creates on first launch; it is not linked to users.

-- One row per install per UTC day the app was opened.
CREATE TABLE app_launches (
  day TEXT NOT NULL,
  install_id TEXT NOT NULL,
  app_version TEXT NOT NULL,
  os_version TEXT NOT NULL,
  device TEXT NOT NULL,
  PRIMARY KEY (day, install_id)
);

-- Apple MetricKit crash, hang, CPU and disk-write diagnostics.
CREATE TABLE app_diagnostics (
  id INTEGER PRIMARY KEY,
  kind TEXT NOT NULL CHECK (kind IN ('crash', 'hang', 'cpu', 'disk')),
  install_id TEXT NOT NULL,
  app_version TEXT NOT NULL,
  os_version TEXT NOT NULL,
  device TEXT NOT NULL,
  signature TEXT NOT NULL,
  detail TEXT NOT NULL,
  occurred_at INTEGER NOT NULL,
  received_at INTEGER NOT NULL DEFAULT (unixepoch())
);
CREATE INDEX app_diagnostics_received ON app_diagnostics (received_at);
CREATE INDEX app_diagnostics_signature ON app_diagnostics (signature, received_at);

-- Unhandled Worker errors (HTTP 500s).
CREATE TABLE api_errors (
  id INTEGER PRIMARY KEY,
  method TEXT NOT NULL,
  path TEXT NOT NULL,
  message TEXT NOT NULL,
  at INTEGER NOT NULL DEFAULT (unixepoch())
);
CREATE INDEX api_errors_at ON api_errors (at);

-- Last run of scheduled jobs, such as the hourly cron.
CREATE TABLE heartbeats (
  name TEXT PRIMARY KEY,
  at INTEGER NOT NULL,
  detail TEXT NOT NULL DEFAULT ''
);
