// Facts for rahul.1hrl.com that live outside our database: the xAI credit balance and the domain's registration.

/** Saves the last good answer at the edge so page loads don't wait on, or hammer, other services. */
async function cached<T>(name: string, seconds: number, load: () => Promise<T>): Promise<T> {
  const key = `https://stats.internal/${name}`;
  const cache = (globalThis as { caches?: CacheStorage }).caches?.default;
  const hit = await cache?.match(key).catch(() => undefined);
  if (hit) return hit.json();
  const value = await load();
  await cache?.put(key, Response.json(value, { headers: { "Cache-Control": `max-age=${seconds}` } })).catch(() => {});
  return value;
}

async function getJson(url: string, token?: string): Promise<any> {
  const response = await fetch(url, { headers: token ? { Authorization: `Bearer ${token}` } : {}, signal: AbortSignal.timeout(6000) });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response.json();
}

export type Credit = {
  /** Whether the key the app uses still works. */
  key: "working" | "blocked" | "unknown";
  /** US dollars, or null until XAI_MANAGEMENT_KEY is set and accepted. */
  balance: { left: number; added: number; usedThisMonth: number; toppedUpAt: number | null } | null;
  problem?: "no_key" | "refused" | "unavailable";
};

const cents = (value: unknown) => {
  const n = Number((value as { val?: string } | undefined)?.val ?? 0);
  return Number.isFinite(n) ? n / 100 : 0;
};

/**
 * xAI writes credit added as negative cents and spending as positive, so a total of -4500 is $45.00 of credit.
 * The current month's use is billed at its end and only shows in the invoice preview until then.
 */
export function readBalance(prepaid: any, preview: any): NonNullable<Credit["balance"]> {
  const changes = ((prepaid?.changes ?? []) as any[]).filter((change) => !change.topupStatus || change.topupStatus === "SUCCEEDED");
  const added = changes.map((change) => -cents(change.amount)).filter((amount) => amount > 0).reduce((sum, amount) => sum + amount, 0);
  const topUps = changes.filter((change) => /PURCHASE/.test(change.changeOrigin)).map((change) => Date.parse(change.createTime) / 1000).filter(Number.isFinite);
  const usedThisMonth = Math.abs(cents(preview?.coreInvoice?.prepaidCreditsUsed));
  return { left: Math.max(0, -cents(prepaid?.total) - usedThisMonth), added, usedThisMonth, toppedUpAt: topUps.length ? Math.floor(Math.max(...topUps)) : null };
}

async function readCredit(env: { XAI_API_KEY: string; XAI_MANAGEMENT_KEY?: string }): Promise<Credit> {
  // The app's own key names its team, so the owner only has to add the management key.
  const info = await getJson("https://api.x.ai/v1/api-key", env.XAI_API_KEY).catch(() => null);
  const key = !info ? "unknown" : info.team_blocked || info.api_key_blocked || info.api_key_disabled ? "blocked" : "working";
  if (!env.XAI_MANAGEMENT_KEY) return { key, balance: null, problem: "no_key" };
  if (!info?.team_id) return { key, balance: null, problem: "unavailable" };
  const billing = `https://management-api.x.ai/v1/billing/teams/${encodeURIComponent(info.team_id)}`;
  try {
    const [prepaid, preview] = await Promise.all([
      getJson(`${billing}/prepaid/balance`, env.XAI_MANAGEMENT_KEY),
      getJson(`${billing}/postpaid/invoice/preview`, env.XAI_MANAGEMENT_KEY),
    ]);
    return { key, balance: readBalance(prepaid, preview) };
  } catch (error) {
    return { key, balance: null, problem: /HTTP 40[13]/.test(String(error)) ? "refused" : "unavailable" };
  }
}
// The name includes whether the key is set, so adding it shows at once.
export const loadCredit = (env: { XAI_API_KEY: string; XAI_MANAGEMENT_KEY?: string }) =>
  cached(`xai-${env.XAI_MANAGEMENT_KEY ? "billing" : "key"}-v1`, 120, () => readCredit(env));

/** 1hrl.com's registration, refreshed daily so a renewal shows. The fallback is what the registry said on 2027-01-01. */
export async function loadDomain() {
  const fallback = { registered: Date.parse("2026-12-17T15:00:58Z") / 1000, expires: Date.parse("2027-12-17T15:00:58Z") / 1000 };
  return cached("domain-v1", 86400, async () => {
    const { events } = await getJson("https://rdap.verisign.com/com/v1/domain/1hrl.com");
    const when = (action: string) => Date.parse((events as any[]).find((event) => event.eventAction === action)?.eventDate) / 1000;
    const found = { registered: when("registration"), expires: when("expiration") };
    if (!found.registered || !found.expires) throw new Error("No dates");
    return found;
  }).catch(() => fallback);
}
