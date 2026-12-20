// Cloudflare data for stats.1hrl.com: Worker deployments, traffic and latency, D1 load,
// and 1hrl.com visitors. Needs the read-only CF_STATS_TOKEN secret; without it the panel
// shows how to connect. These IDs are not secret.

export const ACCOUNT_ID = "20796cd3a0f5eb63e56d87b9224ad76b";
export const ZONE_ID = "4ce60b25c8e416401c71275a95217feb";
export const D1_ID = "f73d95b4-8d92-4fc0-b86c-7c4ebe5fd85b";
export const SCRIPT = "fridgely-api";

/** Opens the Cloudflare dashboard with a read-only token prefilled. */
export const TOKEN_URL = "https://dash.cloudflare.com/profile/api-tokens?" + new URLSearchParams({
  permissionGroupKeys: JSON.stringify([
    { key: "workers_scripts", type: "read" },
    { key: "account_analytics", type: "read" },
    { key: "d1", type: "read" },
    { key: "analytics", type: "read" },
  ]),
  accountId: ACCOUNT_ID,
  zoneId: ZONE_ID,
  name: "Fridgely stats panel (read only)",
}).toString();

export type Deployment = { id: string; at: number; version: string; number?: number; source: string; trigger: string;
  author: string; message: string };
export type Hourly = { hour: string; requests: number; errors: number; cpuP50: number; cpuP99: number; wallP50: number; wallP99: number };
export type Daily = { date: string; requests: number; errors: number };
export type D1Day = { date: string; reads: number; writes: number; rowsRead: number; rowsWritten: number };
export type ZoneDay = { date: string; requests: number; pageViews: number; visitors: number; threats: number; bytes: number };

export type Cloudflare =
  | { connected: false; reason: string }
  | { connected: true; fetchedAt: number; deployments: Deployment[]; hourly: Hourly[]; daily: Daily[]; d1: D1Day[];
      d1Size?: number; d1Tables?: number; zone: ZoneDay[]; problems: string[] };

type Env = { CF_STATS_TOKEN?: string };

const CACHE_KEY = "https://stats.internal/cloudflare-v1";
const CACHE_SECONDS = 60;

async function api(token: string, path: string, init?: RequestInit) {
  const response = await fetch("https://api.cloudflare.com/client/v4" + path, {
    ...init,
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    signal: AbortSignal.timeout(8000),
  });
  const body = await response.json<any>().catch(() => ({}));
  if (!response.ok || body.success === false || body.errors?.length) {
    throw new Error(body.errors?.[0]?.message ?? `HTTP ${response.status}`);
  }
  return body;
}

const day = (offset: number) => new Date(Date.now() - offset * 86400_000).toISOString().slice(0, 10);

export async function loadCloudflare(env: Env, fresh = false): Promise<Cloudflare> {
  const token = env.CF_STATS_TOKEN;
  if (!token) return { connected: false, reason: "missing" };
  const cache = (globalThis as any).caches?.default as Cache | undefined;
  if (cache && !fresh) {
    const hit = await cache.match(CACHE_KEY).catch(() => undefined);
    if (hit) return hit.json();
  }
  const problems: string[] = [];
  const attempt = async <T>(label: string, work: () => Promise<T>, fallback: T) => {
    try { return await work(); } catch (error) { problems.push(`${label}: ${(error as Error).message}`); return fallback; }
  };
  const now = new Date();
  const [deployments, versions, analytics, database] = await Promise.all([
    attempt("Deployments", async () => (await api(token, `/accounts/${ACCOUNT_ID}/workers/scripts/${SCRIPT}/deployments`)).result.deployments as any[], []),
    attempt("Versions", async () => (await api(token, `/accounts/${ACCOUNT_ID}/workers/scripts/${SCRIPT}/versions?per_page=50`)).result.items as any[], []),
    attempt("Analytics", async () => (await api(token, "/graphql", { method: "POST", body: JSON.stringify({
      query: `query($a:String!,$z:String!,$s:Time!,$e:Time!,$d:Date!){viewer{
        accounts(filter:{accountTag:$a}){
          hourly:workersInvocationsAdaptive(limit:100,filter:{scriptName:"${SCRIPT}",datetime_geq:$s,datetime_leq:$e},orderBy:[datetimeHour_ASC]){
            sum{requests errors} quantiles{cpuTimeP50 cpuTimeP99 wallTimeP50 wallTimeP99} dimensions{datetimeHour}}
          daily:workersInvocationsAdaptive(limit:100,filter:{scriptName:"${SCRIPT}",date_geq:$d},orderBy:[date_ASC]){
            sum{requests errors} dimensions{date}}
          d1:d1AnalyticsAdaptiveGroups(limit:100,filter:{databaseId:"${D1_ID}",date_geq:$d},orderBy:[date_ASC]){
            sum{readQueries writeQueries rowsRead rowsWritten} dimensions{date}}}
        zones(filter:{zoneTag:$z}){
          zone:httpRequests1dGroups(limit:100,filter:{date_geq:$d},orderBy:[date_ASC]){
            sum{requests pageViews threats bytes} uniq{uniques} dimensions{date}}}}}`,
      variables: { a: ACCOUNT_ID, z: ZONE_ID, s: new Date(now.getTime() - 24 * 3600_000).toISOString(), e: now.toISOString(), d: day(29) },
    }) })).data?.viewer, undefined),
    attempt("Database", async () => (await api(token, `/accounts/${ACCOUNT_ID}/d1/database/${D1_ID}`)).result, undefined),
  ]);
  const byVersion = new Map((versions as any[]).map((v) => [v.id, v]));
  const account = analytics?.accounts?.[0] ?? {};
  const result: Cloudflare = {
    connected: true,
    fetchedAt: Math.floor(Date.now() / 1000),
    deployments: (deployments as any[]).slice(0, 25).map((d) => {
      const versionId = d.versions?.[0]?.version_id ?? "";
      const version = byVersion.get(versionId);
      return {
        id: d.id,
        at: Math.floor(Date.parse(d.created_on) / 1000),
        version: versionId,
        number: version?.number,
        source: d.source ?? version?.metadata?.source ?? "",
        trigger: d.annotations?.["workers/triggered_by"] ?? "",
        author: d.author_email ?? version?.metadata?.author_email ?? "",
        message: d.annotations?.["workers/message"] ?? version?.annotations?.["workers/message"] ?? "",
      };
    }),
    hourly: (account.hourly ?? []).map((row: any) => ({
      hour: row.dimensions.datetimeHour, requests: row.sum.requests, errors: row.sum.errors,
      cpuP50: row.quantiles.cpuTimeP50 / 1000, cpuP99: row.quantiles.cpuTimeP99 / 1000,
      wallP50: row.quantiles.wallTimeP50 / 1000, wallP99: row.quantiles.wallTimeP99 / 1000,
    })),
    daily: (account.daily ?? []).map((row: any) => ({ date: row.dimensions.date, requests: row.sum.requests, errors: row.sum.errors })),
    d1: (account.d1 ?? []).map((row: any) => ({ date: row.dimensions.date, reads: row.sum.readQueries, writes: row.sum.writeQueries,
      rowsRead: row.sum.rowsRead, rowsWritten: row.sum.rowsWritten })),
    d1Size: database?.file_size,
    d1Tables: database?.num_tables,
    zone: (analytics?.zones?.[0]?.zone ?? []).map((row: any) => ({ date: row.dimensions.date, requests: row.sum.requests,
      pageViews: row.sum.pageViews, visitors: row.uniq.uniques, threats: row.sum.threats, bytes: row.sum.bytes })),
    problems,
  };
  if (problems.length === 4) return { connected: false, reason: problems[0] };
  if (cache && !problems.length) {
    await cache.put(CACHE_KEY, new Response(JSON.stringify(result), { headers: { "Cache-Control": `max-age=${CACHE_SECONDS}` } })).catch(() => {});
  }
  return result;
}
