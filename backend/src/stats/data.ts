import type { AppEnv } from "../types";
import { type Cloudflare, loadCloudflare } from "./cloudflare";
import { type Run, type WorkflowStats, jobEstimates, loadGithub, runDuration, stepEstimates, workflowStats } from "./github";

export type Env = AppEnv["Bindings"] & { STATS_PASSWORD?: string; CF_STATS_TOKEN?: string; GITHUB_WEBHOOK_SECRET?: string };

export const DAYS = 90;

export type Level = "ok" | "minor" | "major" | "active" | "none";
export type Status = "operational" | "degraded" | "offline" | "progress";
export type DayMark = { date: string; level: Level; note: string };
export type Service = { name: string; status: Status; detail: string; history: DayMark[]; link?: string; anchor?: string };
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
    env.DB.prepare(`SELECT date(at, 'unixepoch') AS day, count(*) AS runs, sum(ok = 0) AS failed FROM cron_runs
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
    cronDays: cronDays.results as { day: string; runs: number; failed: number }[],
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
  const detail = running
    ? `${running.status === "in_progress" ? "Building" : "Queued"} · ${formatDuration(now - running.started_at)}${stats.median ? ` of ~${formatDuration(stats.median)}` : ""}`
    : last ? `${last.conclusion === "success" ? "Passed" : "Failed"} ${ago(now, last.updated_at)} · ${formatDuration(runDuration(last))}` : "No runs yet";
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
  return { name: `${stats.workflow} workflow`, status, detail, history, anchor: "builds" };
}

export function services(d: Base): Group[] {
  const cf = d.cloudflare.connected ? d.cloudflare : undefined;
  const days = dayList();

  // API: Cloudflare's error counts when connected, plus our own record of unhandled 500s.
  const apiHistory = days.map((date): DayMark => {
    const traffic = cf?.daily.find((row) => row.date === date);
    const ours = d.days.find((row) => row.day === date)?.apiErrors ?? 0;
    const rate = traffic && traffic.requests ? traffic.errors / traffic.requests : 0;
    const level: Level = !traffic && !ours ? (cf ? "none" : "ok") : rate > 0.05 || ours >= 20 ? "major" : rate > 0.01 || ours > 0 ? "minor" : "ok";
    const note = traffic ? `${traffic.requests.toLocaleString("en")} requests, ${traffic.errors} errors` + (ours ? `, ${ours} unhandled` : "")
      : ours ? `${ours} unhandled error${ours === 1 ? "" : "s"}` : cf ? "No traffic" : "No errors recorded";
    return { date, level, note };
  });
  const errorRate = cf?.hourly.length ? cf.hourly.reduce((s, h) => s + h.errors, 0) / Math.max(1, cf.hourly.reduce((s, h) => s + h.requests, 0)) : 0;
  const apiStatus: Status = d.totals.errors_day >= 20 || errorRate > 0.05 ? "offline" : d.totals.errors_day > 0 || errorRate > 0.01 ? "degraded" : "operational";

  const cronAge = d.cron ? d.now - d.cron.at : undefined;
  const cronHistory = days.map((date): DayMark => {
    const row = d.cronDays.find((r) => r.day === date);
    if (!row) return { date, level: "none", note: "Not recorded" };
    const expected = date === days.at(-1) ? new Date().getUTCHours() + 1 : 24;
    const level: Level = row.failed ? "major" : row.runs + 1 < expected ? "minor" : "ok";
    return { date, level, note: `${row.runs} runs` + (row.failed ? `, ${row.failed} failed` : "") };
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

  return [
    { name: "Backend", source: "Cloudflare Workers", services: [
      { name: "API", status: apiStatus, anchor: "traffic", history: apiHistory,
        detail: apiStatus === "operational" ? "Operational" : `${d.totals.errors_day} server errors in 24 h` },
      { name: "Database", status: d.dbMs > 750 ? "degraded" : "operational", anchor: "traffic",
        detail: `Operational · ${d.dbMs} ms`, history: days.map((date) => {
          const row = cf?.d1.find((r) => r.date === date);
          return { date, level: row ? "ok" : cf ? "none" : "ok", note: row ? `${row.reads} reads, ${row.writes} writes` : "No query data" };
        }) },
      { name: "Hourly job", anchor: "overview", history: cronHistory,
        status: cronAge === undefined || cronAge < 2 * 3600 ? "operational" : cronAge < 6 * 3600 ? "degraded" : "offline",
        detail: d.cron ? `Ran ${ago(d.now, d.cron.at)}` : "Waiting for first run" },
      { name: "Website 1hrl.com", status: "operational", link: "https://1hrl.com", history: siteHistory,
        detail: siteToday ? `${siteToday.visitors} visitors today` : "Operational" },
    ] },
    { name: "Builds", source: "GitHub Actions", services: d.workflows.length
      ? d.workflows.map((stats) => workflowService(stats, d.runs, d.now))
      : [{ name: "GitHub Actions", status: "operational", detail: "Waiting for the first build", history: days.map((date) => ({ date, level: "none" as Level, note: "No builds" })), anchor: "builds" }] },
    { name: "Delivery", source: "Cloudflare deployments", services: [
      { name: "Production deploys", status: "operational", anchor: "deploys", history: deployHistory,
        detail: latest ? `${latest.number ? "v" + latest.number + " · " : ""}${ago(d.now, latest.at)}` : cf ? "No deployments" : "Connect Cloudflare" },
    ] },
    { name: "iPhone app", source: "Apple MetricKit", services: [
      { name: "Crash reporting", anchor: "crashes", history: appHistory,
        status: crashFree === undefined || crashFree >= 0.995 ? "operational" : crashFree >= 0.98 ? "degraded" : "offline",
        detail: crashFree === undefined ? "No data yet" : `${(crashFree * 100).toFixed(crashFree === 1 ? 0 : 1)}% crash-free` },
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
