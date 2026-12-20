// Loads past GitHub Actions runs, jobs and main-branch commits into the control panel tables.
// The live webhook keeps them current; run this once after connecting it, or after missed deliveries.
// Usage: node --experimental-strip-types scripts/backfill-github.ts <out.sql> [runs=200]
// Then:  npx wrangler d1 execute DB --remote --file <out.sql>   (use --local for wrangler dev)
// Needs the GitHub CLI signed in with read access to 1hrly/fridgely. Existing rows are never overwritten.
import { execFileSync } from "node:child_process";
import { writeFileSync } from "node:fs";

const REPO = "1hrly/fridgely";
const [output, limitArg] = process.argv.slice(2);
if (!output) {
  console.error("Usage: backfill-github.ts <out.sql> [runs]");
  process.exit(1);
}
const limit = Number(limitArg ?? 200);
const gh = (path: string) => JSON.parse(execFileSync("gh", ["api", path], { encoding: "utf8", maxBuffer: 64 << 20 }));
const sec = (iso?: string | null) => (iso ? Math.floor(Date.parse(iso) / 1000) : null);
const q = (value: unknown) => value === null || value === undefined ? "NULL"
  : typeof value === "number" ? String(value) : `'${String(value).replaceAll("'", "''")}'`;
const row = (values: unknown[]) => `(${values.map(q).join(", ")})`;

const runs: any[] = [];
for (let page = 1; runs.length < limit; page++) {
  const batch = gh(`repos/${REPO}/actions/runs?per_page=100&page=${page}`).workflow_runs as any[];
  runs.push(...batch);
  if (batch.length < 100) break;
}
const sql: string[] = [];
for (const run of runs.slice(0, limit)) {
  const created = sec(run.created_at)!;
  sql.push(`INSERT OR IGNORE INTO gh_runs (id, workflow, title, branch, sha, event, actor, status, conclusion, attempt, created_at, started_at, updated_at, url) VALUES ${row([
    run.id, run.name, (run.display_title ?? "").slice(0, 300), run.head_branch ?? "", run.head_sha ?? "", run.event ?? "",
    run.triggering_actor?.login ?? run.actor?.login ?? "", run.status, run.conclusion, run.run_attempt ?? 1,
    created, sec(run.run_started_at) ?? created, sec(run.updated_at) ?? created, run.html_url])};`);
  const jobs = gh(`repos/${REPO}/actions/runs/${run.id}/jobs?per_page=100&filter=latest`).jobs as any[];
  for (const job of jobs) {
    const steps = (job.steps ?? []).map((s: any) => ({ name: s.name, status: s.status, conclusion: s.conclusion,
      started_at: sec(s.started_at), completed_at: sec(s.completed_at) }));
    sql.push(`INSERT OR IGNORE INTO gh_jobs (id, run_id, name, status, conclusion, created_at, started_at, completed_at, runner, steps) VALUES ${row([
      job.id, run.id, job.name, job.status, job.conclusion, sec(job.created_at) ?? created, sec(job.started_at), sec(job.completed_at),
      job.runner_name ?? "", JSON.stringify(steps)])};`);
  }
}
for (const commit of gh(`repos/${REPO}/commits?sha=main&per_page=30`) as any[]) {
  sql.push(`INSERT OR IGNORE INTO gh_commits (sha, branch, message, author, at, url) VALUES ${row([
    commit.sha, "main", commit.commit.message.slice(0, 2000), commit.author?.login ?? commit.commit.author?.name ?? "",
    sec(commit.commit.author?.date), commit.html_url])};`);
}
writeFileSync(output, sql.join("\n") + "\n");
console.log(`${runs.slice(0, limit).length} runs, ${sql.length} rows -> ${output}`);
