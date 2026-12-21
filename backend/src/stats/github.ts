// GitHub Actions history for stats.1hrl.com, fed by the repository webhook
// (workflow_run, workflow_job and push events) at POST stats.1hrl.com/hooks/github.

export const REPO = "1hrly/fridgely";

const seconds = (iso: unknown) => (typeof iso === "string" && iso ? Math.floor(Date.parse(iso) / 1000) : null);
const text = (value: unknown, max = 300) => (typeof value === "string" ? value : "").slice(0, max);

/** Constant-time check of GitHub's X-Hub-Signature-256 header. */
export async function verifySignature(secret: string, body: string, header: string | undefined) {
  const hex = header?.match(/^sha256=([0-9a-f]{64})$/)?.[1];
  if (!hex) return false;
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["verify"]);
  const signature = new Uint8Array(hex.match(/../g)!.map((pair) => parseInt(pair, 16)));
  return crypto.subtle.verify("HMAC", key, signature, new TextEncoder().encode(body));
}

type Json = Record<string, any>;

export function runStatement(db: D1Database, run: Json) {
  const created = seconds(run.created_at) ?? Math.floor(Date.now() / 1000);
  // Events can arrive out of order: never let an older update overwrite a newer one.
  return db.prepare(`INSERT INTO gh_runs (id, workflow, title, branch, sha, event, actor, status, conclusion, attempt,
      created_at, started_at, updated_at, url) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT (id) DO UPDATE SET workflow = excluded.workflow, title = excluded.title, status = excluded.status,
      conclusion = excluded.conclusion, attempt = excluded.attempt, started_at = excluded.started_at, updated_at = excluded.updated_at
    WHERE excluded.attempt > gh_runs.attempt OR (excluded.attempt = gh_runs.attempt AND excluded.updated_at >= gh_runs.updated_at)`)
    .bind(Number(run.id), text(run.name, 100), text(run.display_title || run.head_commit?.message?.split("\n")[0], 300),
      text(run.head_branch, 200), text(run.head_sha, 40), text(run.event, 40), text(run.triggering_actor?.login || run.actor?.login, 100),
      text(run.status, 20), run.conclusion ? text(run.conclusion, 20) : null, Number(run.run_attempt) || 1,
      created, seconds(run.run_started_at) ?? created, seconds(run.updated_at) ?? created, text(run.html_url, 300));
}

const rank = `CASE ? WHEN 'completed' THEN 3 WHEN 'in_progress' THEN 2 ELSE 1 END`;
const currentRank = `CASE gh_jobs.status WHEN 'completed' THEN 3 WHEN 'in_progress' THEN 2 ELSE 1 END`;

export function jobStatement(db: D1Database, job: Json) {
  const steps = (Array.isArray(job.steps) ? job.steps : []).slice(0, 80).map((step: Json) => ({
    name: text(step.name, 120), status: text(step.status, 20), conclusion: step.conclusion ? text(step.conclusion, 20) : null,
    started_at: seconds(step.started_at), completed_at: seconds(step.completed_at),
  }));
  const created = seconds(job.created_at) ?? seconds(job.started_at) ?? Math.floor(Date.now() / 1000);
  const status = text(job.status, 20);
  return db.prepare(`INSERT INTO gh_jobs (id, run_id, name, status, conclusion, created_at, started_at, completed_at, runner, steps)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT (id) DO UPDATE SET name = excluded.name, status = excluded.status, conclusion = excluded.conclusion,
      started_at = excluded.started_at, completed_at = excluded.completed_at, runner = excluded.runner, steps = excluded.steps
    WHERE (${rank}) >= ${currentRank}`)
    .bind(Number(job.id), Number(job.run_id), text(job.name, 120), status, job.conclusion ? text(job.conclusion, 20) : null,
      created, seconds(job.started_at), seconds(job.completed_at), text(job.runner_name, 120), JSON.stringify(steps), status);
}

export function commitStatements(db: D1Database, push: Json) {
  const branch = text(push.ref, 200).replace(/^refs\/heads\//, "");
  if (!branch || push.deleted) return [];
  return (Array.isArray(push.commits) ? push.commits : []).slice(-20).map((commit: Json) =>
    db.prepare(`INSERT INTO gh_commits (sha, branch, message, author, at, url) VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT (sha) DO NOTHING`)
      .bind(text(commit.id, 40), branch, text(commit.message, 2000), text(commit.author?.username || commit.author?.name, 100),
        seconds(commit.timestamp) ?? Math.floor(Date.now() / 1000), text(commit.url, 300)));
}

/** Records one webhook delivery. Returns false for events the panel ignores. */
export async function recordEvent(db: D1Database, event: string, payload: Json) {
  if (payload.repository?.full_name && payload.repository.full_name !== REPO) return false;
  const statements = event === "workflow_run" && payload.workflow_run ? [runStatement(db, payload.workflow_run)]
    : event === "workflow_job" && payload.workflow_job ? [jobStatement(db, payload.workflow_job)]
    : event === "push" ? commitStatements(db, payload)
    : [];
  if (!statements.length) return false;
  await db.batch(statements);
  return true;
}

// ---------- reading ----------

export type Step = { name: string; status: string; conclusion: string | null; started_at: number | null; completed_at: number | null };
export type Job = { id: number; run_id: number; name: string; status: string; conclusion: string | null; created_at: number;
  started_at: number | null; completed_at: number | null; runner: string; steps: Step[] };
export type Run = { id: number; workflow: string; title: string; branch: string; sha: string; event: string; actor: string;
  status: string; conclusion: string | null; attempt: number; created_at: number; started_at: number; updated_at: number; url: string;
  jobs: Job[] };
export type Commit = { sha: string; branch: string; message: string; author: string; at: number; url: string };

export const median = (values: number[]) => {
  if (!values.length) return undefined;
  const sorted = [...values].sort((a, b) => a - b);
  const middle = sorted.length >> 1;
  return sorted.length % 2 ? sorted[middle] : Math.round((sorted[middle - 1] + sorted[middle]) / 2);
};
export const percentile = (values: number[], p: number) => {
  if (!values.length) return undefined;
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.ceil(p * sorted.length) - 1)];
};

export const runDuration = (run: Run) => Math.max(0, run.updated_at - run.started_at);
/** Time spent waiting for a runner: from the run's start to its first job starting. */
export const queueTime = (run: Run) => {
  const first = Math.min(...run.jobs.map((job) => job.started_at ?? Infinity));
  return Number.isFinite(first) ? Math.max(0, first - run.started_at) : undefined;
};

/** GitHub stops a job after 6 hours, so an unfinished run with no event for longer lost its final webhook delivery. */
export const STALE_AFTER = 6 * 3600;

export async function loadGithub(db: D1Database, sinceDays = 30) {
  const [runs, jobs, commits] = await db.batch([
    db.prepare("SELECT * FROM gh_runs WHERE created_at >= unixepoch() - ? * 86400 ORDER BY created_at DESC LIMIT 400").bind(sinceDays),
    db.prepare(`SELECT j.* FROM gh_jobs j JOIN gh_runs r ON r.id = j.run_id
      WHERE r.created_at >= unixepoch() - ? * 86400 ORDER BY j.created_at`).bind(sinceDays),
    db.prepare("SELECT * FROM gh_commits ORDER BY at DESC LIMIT 15"),
  ]);
  const byRun = new Map<number, Job[]>();
  for (const row of jobs.results as (Omit<Job, "steps"> & { steps: string })[]) {
    let steps: Step[] = [];
    try { steps = JSON.parse(row.steps); } catch { /* keep empty */ }
    const list = byRun.get(row.run_id) ?? [];
    list.push({ ...row, steps });
    byRun.set(row.run_id, list);
  }
  return {
    runs: (runs.results as Omit<Run, "jobs">[]).map((run) => ({ ...run, jobs: byRun.get(run.id) ?? [],
      ...(run.status !== "completed" && Date.now() / 1000 - run.updated_at > STALE_AFTER ? { status: "completed", conclusion: "stale" } : {}) })),
    commits: commits.results as Commit[],
  };
}

export type WorkflowStats = { workflow: string; runs: number; succeeded: number; failed: number; cancelled: number;
  median?: number; p90?: number; fastest?: number; queue?: number; last?: Run; lastFinished?: Run; running: Run[] };

const finished = (run: Run) => run.status === "completed";
const counted = (run: Run) => finished(run) && !["cancelled", "skipped", "stale"].includes(run.conclusion ?? "");

export function workflowStats(runs: Run[]): WorkflowStats[] {
  const names = [...new Set(runs.map((run) => run.workflow))].sort();
  return names.map((workflow) => {
    const all = runs.filter((run) => run.workflow === workflow);
    const ok = all.filter((run) => finished(run) && run.conclusion === "success");
    const durations = ok.slice(0, 20).map(runDuration);
    return {
      workflow,
      runs: all.length,
      succeeded: ok.length,
      failed: all.filter((run) => counted(run) && run.conclusion !== "success").length,
      cancelled: all.filter((run) => run.conclusion === "cancelled").length,
      median: median(durations),
      p90: percentile(durations, 0.9),
      fastest: durations.length ? Math.min(...durations) : undefined,
      queue: median(ok.slice(0, 20).map(queueTime).filter((v): v is number => v !== undefined)),
      last: all[0],
      lastFinished: all.find(counted),
      running: all.filter((run) => !finished(run)),
    };
  });
}

export type JobPlan = { name: string; seconds: number };
/**
 * The jobs each workflow's runs usually have, in order, with each job's median time over the last 10 successful runs
 * (a skipped job counts as 0 s). Waiting for a runner is left out on purpose: it depends on GitHub's free Macs, not on
 * the build, and once took 9 minutes. Ten runs, not twenty, so the estimate catches up within a few builds when a
 * build gets slower (owner's report, 2026-12-21: iOS builds went from 2 to 6 minutes and the old estimate ran over 74%).
 */
export function jobPlans(runs: Run[]) {
  const plans = new Map<string, JobPlan[]>();
  for (const workflow of new Set(runs.map((run) => run.workflow))) {
    const recent = runs.filter((run) => run.workflow === workflow && run.status === "completed" && run.conclusion === "success").slice(0, 10);
    if (!recent.length) continue;
    plans.set(workflow, recent[0].jobs.map((first) => ({ name: first.name, seconds: median(recent.flatMap((run) => {
      const job = run.jobs.find((j) => j.name === first.name);
      if (!job) return [];
      if (job.conclusion === "skipped") return [0];
      return job.started_at && job.completed_at ? [job.completed_at - job.started_at] : [];
    })) ?? 0 })));
  }
  return plans;
}

/** A job is under way only once a runner picked it up; GitHub stamps a start time on queued jobs too. */
export const jobRunning = (job: Job) => job.status === "in_progress" && job.started_at != null;

/**
 * Seconds a running build still needs, from its jobs as the webhooks last reported them: a job not started needs its
 * usual time, a running one its usual time minus what it has run so far (negative once it runs long), a finished one
 * nothing. The browser refines this every second from the running job's live steps and this runner's pace.
 */
export function timeLeft(run: Run, plan: JobPlan[] | undefined, now: number) {
  if (!plan?.length) return undefined;
  return plan.reduce((left, p) => {
    const job = run.jobs.find((j) => j.name === p.name);
    if (job?.status === "completed") return left;
    return left + p.seconds - (job && jobRunning(job) ? now - job.started_at! : 0);
  }, 0);
}

export type StepPlan = { name: string; seconds: number };
/** Usual steps of each job in order, with each step's median time over the last 10 successful runs of that job. */
export function stepEstimates(runs: Run[]) {
  const recent = new Map<string, Job[]>();
  for (const run of runs) for (const job of run.jobs) {
    if (job.conclusion !== "success" || job.steps.length < 2) continue;
    const key = `${run.workflow}/${job.name}`;
    const list = recent.get(key) ?? [];
    if (list.length < 10) list.push(job);
    recent.set(key, list);
  }
  const took = (step?: Step) => (step?.started_at != null && step.completed_at != null ? Math.max(0, step.completed_at - step.started_at) : undefined);
  return new Map([...recent].map(([key, jobs]): [string, StepPlan[]] => [key, jobs[0].steps.map((step) => ({
    name: step.name,
    seconds: median(jobs.map((job) => took(job.steps.find((s) => s.name === step.name))).filter((v): v is number => v !== undefined)) ?? 0,
  }))]));
}
