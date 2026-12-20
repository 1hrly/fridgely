import type { AppEnv } from "../types";
import { type Cloudflare, loadCloudflare } from "./cloudflare";
import { type Run, type WorkflowStats, jobEstimates, loadGithub, runDuration, stepEstimates, workflowStats } from "./github";

export type Env = AppEnv["Bindings"] & { STATS_PASSWORD?: string; CF_STATS_TOKEN?: string; GITHUB_WEBHOOK_SECRET?: string };

export const DAYS = 90;

export type Level = "ok" | "minor" | "major" | "active" | "none";
export type Status = "operational" | "degraded" | "offline" | "progress";
export type DayMark = { date: string; level: Level; note: string };
/** A labelled number shown beside a service's bar. */
export type Fact = { label: string; value: string; tone?: "minor" | "major" | "active" };
/** One status track: what its bar measures, its own numbers, and what each day color means for it. */
export type Service = { name: string; status: Status; measures: string; facts: Fact[]; legend: Partial<Record<Level, string>>;
  history: DayMark[]; link?: string; anchor?: string };
export type Group = { name: string; source: string; services: Service[] };

const isoDay = (offset: number) => new Date(Date.now() - offset * 86400_000).toISOString().slice(0, 10);
export const dayList = (count = DAYS) => Array.from({ length: count }, (_, i) => isoDay(count - 1 - i));
const dayOf = (epoch: number) => new Date(epoch * 1000).toISOString().slice(0, 10);

export function formatDuration(total: number | undefined) {
  if (total === undefined || !Number.isFinite(total)) return "—";
  const s = Math.max(0, Math.round(total));
  if (s < 60) return `${s}s`;
  const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
  return h ? `${h}h ${m}m` : `${m}m ${String(r).padStart(2, "0")}s`;
}
export function ago(now: number, at: number) {
  const s = Math.max(0, now - at);
  if (s < 60) return "just now";
  if (s < 3600) return `${Math.floor(s / 60)} min ago`;
  if (s < 86400) return `${Math.floor(s / 3600)} h ago`;
  return `${Math.floor(s / 86400)} d ago`;
}

async function gather(env: Env) {
  const started = Date.now();
  await env.DB.prepare("SELECT 1").first();
  const dbMs = Date.now() - started;
  const since = `-${DAYS - 1} days`;
  const [totals, launches, diagnostics, signatures, versions, errors, errorDays, cron, cronDays] = await env.DB.batch([
    env.DB.prepare(`SELECT
      (SELECT count(*) FROM users) AS accounts,
      (SELECT count(DISTINCT install_id) FROM app_launches WHERE day = date('now')) AS today,
      (SELECT count(DISTINCT install_id) FROM app_launches WHERE day >= date('now', '-6 days')) AS week,
      (SELECT count(DISTINCT install_id) FROM app_launches WHERE day >= date('now', '-29 days')) AS month,
      (SELECT count(DISTINCT install_id) FROM app_diagnostics WHERE kind = 'crash' AND received_at >= unixepoch() - 7 * 86400) AS crashed_installs,
      (SELECT count(*) FROM app_diagnostics WHERE kind = 'crash' AND received_at >= unixepoch() - 86400) AS crashes_day,
      (SELECT count(*) FROM app_diagnostics WHERE kind = 'hang' AND received_at >= unixepoch() - 86400) AS hangs_day,
      (SELECT count(*) FROM api_errors WHERE at >= unixepoch() - 86400) AS errors_day`),
    env.DB.prepare("SELECT day, count(*) AS n FROM app_launches WHERE day >= date('now', ?) GROUP BY day").bind(since),
    env.DB.prepare(`SELECT date(received_at, 'unixepoch') AS day, kind, count(*) AS n FROM app_diagnostics
      WHERE received_at >= unixepoch(date('now', ?)) GROUP BY day, kind`).bind(since),
    env.DB.prepare(`SELECT kind, signature, count(*) AS count, count(DISTINCT install_id) AS installs,
      group_concat(DISTINCT app_version) AS versions, max(received_at) AS last,
      (SELECT detail FROM app_diagnostics d WHERE d.signature = a.signature AND d.kind = a.kind ORDER BY received_at DESC LIMIT 1) AS detail
      FROM app_diagnostics a WHERE received_at >= unixepoch() - ? * 86400
      GROUP BY kind, signature ORDER BY count DESC LIMIT 15`).bind(DAYS),
    env.DB.prepare(`SELECT app_version, count(DISTINCT install_id) AS installs FROM app_launches
      WHERE day >= date('now', '-6 days') GROUP BY app_version ORDER BY installs DESC LIMIT 8`),
    env.DB.prepare("SELECT method, path, message, at FROM api_errors ORDER BY at DESC LIMIT 20"),
    env.DB.prepare("SELECT date(at, 'unixepoch') AS day, count(*) AS n FROM api_errors WHERE at >= unixepoch(date('now', ?)) GROUP BY day").bind(since),
    env.DB.prepare("SELECT at, detail FROM heartbeats WHERE name = 'cron'"),
    env.DB.prepare(`SELECT date(at, 'unixepoch') AS day, count(*) AS runs, sum(ok = 0) AS failed, min(at) AS first FROM cron_runs
      WHERE at >= unixepoch(date('now', ?)) GROUP BY day`).bind(since),
  ]);
  const [github, cloudflare] = await Promise.all([loadGithub(env.DB, DAYS), loadCloudflare(env)]);
  const t = totals.results[0] as Record<string, number>;
  const find = (rows: unknown[], day: string, kind?: string) =>
    Number((rows as { day: string; kind?: string; n: number }[]).find((r) => r.day === day && (!kind || r.kind === kind))?.n ?? 0);
  const days = dayList().map((day) => ({
    day,
    installs: find(launches.results, day),
    crashes: find(diagnostics.results, day, "crash"),
    hangs: find(diagnostics.results, day, "hang"),
    apiErrors: find(errorDays.results, day),
  }));
  const now = Math.floor(Date.now() / 1000);
  const workflows = workflowStats(github.runs);
  const data = {
    now,
    dbMs,
    totals: t,
    days,
    signatures: signatures.results as { kind: string; signature: string; count: number; installs: number; versions: string; last: number; detail: string }[],
    versions: versions.results as { app_version: string; installs: number }[],
    errors: errors.results as { method: string; path: string; message: string; at: number }[],
    cron: cron.results[0] as { at: number; detail: string } | undefined,
    cronDays: cronDays.results as { day: string; runs: number; failed: number; first: number }[],
    runs: github.runs,
    commits: github.commits,
    workflows,
    jobEstimates: jobEstimates(github.runs),
    stepPlans: stepEstimates(github.runs),
    githubConnected: Boolean(env.GITHUB_WEBHOOK_SECRET) || github.runs.length > 0,
    cloudflare,
  };
  return data;
}

export async function collect(env: Env) {
  const data = await gather(env);
  return { ...data, groups: services(data) };
}

type Base = Awaited<ReturnType<typeof gather>>;
export type Collected = Base & { groups: Group[] };

// ---------- service status and 30-day history ----------

function worst(levels: Level[]): Level {
  for (const level of ["major", "minor", "active", "ok"] as Level[]) if (levels.includes(level)) return level;
  return "none";
}

function workflowService(stats: WorkflowStats, runs: Run[], now: number): Service {
  const mine = runs.filter((run) => run.workflow === stats.workflow);
  const running = stats.running[0];
  const last = stats.lastFinished;
  const status: Status = running ? "progress" : !last ? "operational" : last.conclusion === "success" ? "operational" : "offline";
  const decided = stats.succeeded + stats.failed;
  const facts: Fact[] = [
    running ? { label: "Now", value: `${running.status === "in_progress" ? "Building" : "Queued"} for ${formatDuration(now - running.started_at)}`, tone: "active" }
      : { label: "Last build", value: last ? `${last.conclusion === "success" ? "Passed" : "Failed"} ${ago(now, last.updated_at)}` : "None yet",
          tone: last && last.conclusion !== "success" ? "major" : undefined },
    { label: running ? "Usually takes" : "Last build took", value: running ? formatDuration(stats.median) : last ? formatDuration(runDuration(last)) : "—" },
    { label: `Passed · ${DAYS} d`, value: decided ? `${stats.succeeded} of ${decided} (${Math.round((stats.succeeded / decided) * 100)}%)` : "—" },
  ];
  const history = dayList().map((date) => {
    const today = mine.filter((run) => dayOf(run.created_at) === date);
    const done = today.filter((run) => run.status === "completed" && !["cancelled", "skipped", "stale"].includes(run.conclusion ?? ""));
    const failed = done.filter((run) => run.conclusion !== "success");
    const lastDone = done[0];
    const level: Level = !today.length ? "none" : today.some((run) => run.status !== "completed") && !done.length ? "active"
      : !done.length ? "ok" : lastDone.conclusion !== "success" ? "major" : failed.length ? "minor" : "ok";
    const note = !today.length ? "No builds" : `${today.length} build${today.length === 1 ? "" : "s"}` +
      (failed.length ? `, ${failed.length} failed` : "") + (today.length - done.length ? `, ${today.length - done.length} cancelled or running` : "");
    return { date, level, note };
  });
  return { name: `${stats.workflow} workflow`, status, facts, history, anchor: "builds",
    measures: `Builds per day of the ${stats.workflow} workflow on GitHub Actions`,
    legend: { ok: "All passed", minor: "A build failed, a later one passed", major: "Day ended on a failed build", active: "Building now", none: "No builds" } };
}

export function services(d: Base): Group[] {
  const cf = d.cloudflare.connected ? d.cloudflare : undefined;
  const days = dayList();

  // API: Cloudflare's error counts when connected, plus our own record of unhandled 500s.
  const errorsKeptFrom = dayList(30)[0];
  const apiHistory = days.map((date): DayMark => {
    const traffic = cf?.daily.find((row) => row.date === date);
    const ours = d.days.find((row) => row.day === date)?.apiErrors ?? 0;
    const rate = traffic && traffic.requests ? traffic.errors / traffic.requests : 0;
    // The hourly job deletes logged errors after 30 days, so older days without Cloudflare data are unknown, not clean.
    const kept = date >= errorsKeptFrom;
    const level: Level = !traffic && !ours ? (cf || !kept ? "none" : "ok") : rate > 0.05 || ours >= 20 ? "major" : rate > 0.01 || ours > 0 ? "minor" : "ok";
    const note = traffic ? `${traffic.requests.toLocaleString("en")} requests, ${traffic.errors} errors` + (ours ? `, ${ours} unhandled` : "")
      : ours ? `${ours} unhandled error${ours === 1 ? "" : "s"}` : cf ? "No traffic" : kept ? "No errors" : "Errors are kept for 30 days";
    return { date, level, note };
  });
  const errorRate = cf?.hourly.length ? cf.hourly.reduce((s, h) => s + h.errors, 0) / Math.max(1, cf.hourly.reduce((s, h) => s + h.requests, 0)) : 0;
  const apiStatus: Status = d.totals.errors_day >= 20 || errorRate > 0.05 ? "offline" : d.totals.errors_day > 0 || errorRate > 0.01 ? "degraded" : "operational";

  const cronAge = d.cron ? d.now - d.cron.at : undefined;
  // The job fires on every hour. Count the hours it was due on a day, starting no earlier than the first run ever
  // recorded (logging began after the job did) and leaving out the hour under way, whose run may not have finished.
  const recordedFrom = Math.min(...d.cronDays.map((r) => r.first));
  const expectedRuns = (date: string) => {
    const dayStart = Date.parse(date + "T00:00:00Z") / 1000;
    const from = Math.max(dayStart, Math.floor(recordedFrom / 3600) * 3600);
    const to = Math.min(dayStart + 86400, Math.floor(d.now / 3600) * 3600);
    return Math.max(0, Math.round((to - from) / 3600));
  };
  const cronHistory = days.map((date): DayMark => {
    const row = d.cronDays.find((r) => r.day === date);
    if (!row) return { date, level: "none", note: "Not recorded" };
    const expected = expectedRuns(date);
    const level: Level = row.failed ? "major" : row.runs < expected ? "minor" : "ok";
    return { date, level, note: `${row.runs} run${row.runs === 1 ? "" : "s"}` + (row.runs < expected ? `, ${expected - row.runs} missing` : "")
      + (row.failed ? `, ${row.failed} failed` : "") };
  });

  const deployHistory = days.map((date): DayMark => {
    const count = cf?.deployments.filter((dep) => dayOf(dep.at) === date).length ?? 0;
    return { date, level: count ? "ok" : "none", note: count ? `${count} deployment${count === 1 ? "" : "s"}` : "No deployments" };
  });
  const latest = cf?.deployments[0];

  const crashFree = d.totals.week ? 1 - d.totals.crashed_installs / d.totals.week : undefined;
  const appHistory = d.days.map((row): DayMark => ({
    date: row.day,
    level: row.crashes ? "major" : row.hangs ? "minor" : row.installs ? "ok" : "none",
    note: row.crashes || row.hangs || row.installs
      ? `${row.crashes} crashes, ${row.hangs} hangs, ${row.installs} active installs` : "No app activity",
  }));

  const siteHistory = days.map((date): DayMark => {
    const row = cf?.zone.find((z) => z.date === date);
    return { date, level: row ? "ok" : "none", note: row ? `${row.visitors} visitors, ${row.pageViews} page views` : "No traffic data" };
  });
  const siteToday = cf?.zone.find((z) => z.date === days.at(-1));

  const today = days.at(-1)!;
  const needsToken: Fact = { label: "Data", value: "Needs a Cloudflare token" };
  const requests = cf?.hourly.reduce((sum, h) => sum + h.requests, 0) ?? 0;
  const d1Today = cf?.d1.find((r) => r.date === today);
  const cronToday = d.cronDays.find((r) => r.day === today);
  const cronFailed = d.cronDays.reduce((sum, r) => sum + (r.failed ?? 0), 0);
  const count = (n: number) => n.toLocaleString("en");
  const errorTone = (n: number) => (n >= 20 ? "major" : n > 0 ? "minor" : undefined);

  return [
    { name: "Backend", source: "Cloudflare Workers", services: [
      { name: "API", status: apiStatus, anchor: "traffic", history: apiHistory,
        measures: cf ? "Server errors per day at api.1hrl.com: Cloudflare's error count plus errors the Worker logged"
          : "Server errors per day at api.1hrl.com that the Worker logged",
        legend: { ok: "No errors", minor: "Some errors", major: "20+ errors or over 5% of requests", none: cf ? "No traffic" : "No data (errors are kept 30 days)" },
        facts: [
          { label: "Server errors · 24 h", value: count(d.totals.errors_day), tone: errorTone(d.totals.errors_day) },
          cf ? { label: "Requests · 24 h", value: count(requests) } : { label: "Last error", value: d.errors[0] ? ago(d.now, d.errors[0].at) : "None recorded" },
          ...(cf ? [{ label: "Error rate · 24 h", value: `${(errorRate * 100).toFixed(errorRate && errorRate < 0.001 ? 2 : 1)}%`, tone: errorRate > 0.05 ? "major" as const : errorRate > 0.01 ? "minor" as const : undefined }] : []),
        ] },
      { name: "Database", status: d.dbMs > 750 ? "degraded" : "operational", anchor: "traffic",
        measures: "Reads and writes per day on the D1 database; the status comes from a test query when this page loads",
        legend: { ok: "Queries ran", none: cf ? "No query data" : "No data without a Cloudflare token" },
        facts: [
          { label: "Test query now", value: `${d.dbMs} ms`, tone: d.dbMs > 750 ? "minor" : undefined },
          ...(cf ? [{ label: "Reads today", value: d1Today ? count(d1Today.reads) : "0" }, { label: "Writes today", value: d1Today ? count(d1Today.writes) : "0" }] : [needsToken]),
        ], history: days.map((date) => {
          const row = cf?.d1.find((r) => r.date === date);
          return { date, level: row ? "ok" : "none", note: row ? `${row.reads.toLocaleString("en")} reads, ${row.writes.toLocaleString("en")} writes` : "No query data" };
        }) },
      { name: "Hourly job", anchor: "overview", history: cronHistory,
        status: cronAge === undefined || cronAge < 2 * 3600 ? "operational" : cronAge < 6 * 3600 ? "degraded" : "offline",
        measures: "Runs per day of the background job that sends fridge check-ins and clears old data (24 a day expected)",
        legend: { ok: "Every run happened", minor: "Some runs missing", major: "A run failed", none: "Not recorded yet" },
        facts: [
          { label: "Last run", value: d.cron ? ago(d.now, d.cron.at) : "Not yet", tone: cronAge !== undefined && cronAge >= 2 * 3600 ? "minor" : undefined },
          { label: "Runs today", value: `${cronToday?.runs ?? 0} of ${Math.max(expectedRuns(today), cronToday?.runs ?? 0)} due` },
          { label: `Failed runs · ${DAYS} d`, value: count(cronFailed), tone: cronFailed ? "major" : undefined },
        ] },
      { name: "Website 1hrl.com", status: "operational", link: "https://1hrl.com", history: siteHistory,
        measures: "Visitors per day on 1hrl.com, from Cloudflare analytics",
        legend: { ok: "Had visitors", none: cf ? "No visitors" : "No data without a Cloudflare token" },
        facts: cf ? [{ label: "Visitors today", value: count(siteToday?.visitors ?? 0) }, { label: "Page views today", value: count(siteToday?.pageViews ?? 0) }] : [needsToken] },
    ] },
    { name: "Builds", source: "GitHub Actions", services: d.workflows.length
      ? d.workflows.map((stats) => workflowService(stats, d.runs, d.now))
      : [{ name: "GitHub Actions", status: "operational", measures: "Builds per day on GitHub Actions", legend: { none: "No builds" },
          facts: [{ label: "Last build", value: "Waiting for the first build" }],
          history: days.map((date) => ({ date, level: "none" as Level, note: "No builds" })), anchor: "builds" }] },
    { name: "Delivery", source: "Cloudflare deployments", services: [
      { name: "Production deploys", status: "operational", anchor: "deploys", history: deployHistory,
        measures: "New versions of the Worker put live per day",
        legend: { ok: "Deployed", none: cf ? "No deployment" : "No data without a Cloudflare token" },
        facts: cf ? [{ label: "Last deploy", value: latest ? ago(d.now, latest.at) : "None" }, ...(latest?.number ? [{ label: "Version", value: `v${latest.number}` }] : []),
          { label: `Deploys · ${DAYS} d`, value: count(cf.deployments.length) }] : [needsToken] },
    ] },
    { name: "iPhone app", source: "Apple MetricKit", services: [
      { name: "App stability", anchor: "crashes", history: appHistory,
        status: crashFree === undefined || crashFree >= 0.995 ? "operational" : crashFree >= 0.98 ? "degraded" : "offline",
        measures: "Crashes and hangs per day that iPhones report to Apple, sent on to us",
        legend: { ok: "Used, no problems", minor: "Hangs", major: "Crashes", none: "No app activity" },
        facts: [
          { label: "Crash-free · 7 d", value: crashFree === undefined ? "No data" : `${(crashFree * 100).toFixed(crashFree === 1 ? 0 : 1)}%`,
            tone: crashFree !== undefined && crashFree < 0.98 ? "major" : crashFree !== undefined && crashFree < 0.995 ? "minor" : undefined },
          { label: "Crashes · 24 h", value: count(d.totals.crashes_day), tone: d.totals.crashes_day ? "major" : undefined },
          { label: "Hangs · 24 h", value: count(d.totals.hangs_day), tone: d.totals.hangs_day ? "minor" : undefined },
          { label: "Phones · 7 d", value: count(d.totals.week) },
        ] },
    ] },
  ];
}

export function overall(groups: Group[]) {
  const all = groups.flatMap((g) => g.services);
  const count = (status: Status) => all.filter((s) => s.status === status).length;
  return {
    operational: count("operational"), degraded: count("degraded"), offline: count("offline"), progress: count("progress"),
    worst: all.filter((s) => s.status === "offline").map((s) => s.name),
    degradedNames: all.filter((s) => s.status === "degraded").map((s) => s.name),
  };
}
export { worst };
