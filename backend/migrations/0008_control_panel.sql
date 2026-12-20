-- stats.1hrl.com control panel: GitHub Actions history from the repository webhook,
-- and every hourly job run. Repository metadata only; no user data.

CREATE TABLE gh_runs (
  id INTEGER PRIMARY KEY,
  workflow TEXT NOT NULL,
  title TEXT NOT NULL,
  branch TEXT NOT NULL,
  sha TEXT NOT NULL,
  event TEXT NOT NULL,
  actor TEXT NOT NULL,
  status TEXT NOT NULL,
  conclusion TEXT,
  attempt INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  started_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  url TEXT NOT NULL
);
CREATE INDEX gh_runs_workflow ON gh_runs (workflow, created_at);
CREATE INDEX gh_runs_created ON gh_runs (created_at);

CREATE TABLE gh_jobs (
  id INTEGER PRIMARY KEY,
  run_id INTEGER NOT NULL,
  name TEXT NOT NULL,
  status TEXT NOT NULL,
  conclusion TEXT,
  created_at INTEGER NOT NULL,
  started_at INTEGER,
  completed_at INTEGER,
  runner TEXT NOT NULL DEFAULT '',
  steps TEXT NOT NULL DEFAULT '[]'
);
CREATE INDEX gh_jobs_run ON gh_jobs (run_id);

CREATE TABLE gh_commits (
  sha TEXT PRIMARY KEY,
  branch TEXT NOT NULL,
  message TEXT NOT NULL,
  author TEXT NOT NULL,
  at INTEGER NOT NULL,
  url TEXT NOT NULL
);
CREATE INDEX gh_commits_at ON gh_commits (at);

CREATE TABLE cron_runs (
  id INTEGER PRIMARY KEY,
  at INTEGER NOT NULL,
  ok INTEGER NOT NULL,
  detail TEXT NOT NULL DEFAULT ''
);
CREATE INDEX cron_runs_at ON cron_runs (at);
