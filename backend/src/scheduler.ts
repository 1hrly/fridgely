import { type CheckinUser, type ExpiringItem, sendCheckin } from "./lib/notify";

export function localHour(timezone: string, at: Date): number {
  return Number(new Intl.DateTimeFormat("en-US", { timeZone: timezone, hour: "numeric", hourCycle: "h23" }).format(at));
}

type UserRow = CheckinUser & { timezone: string; checkin_hour: number };
type Stock = { id: string; name: string; zone: string; expires_at: number | null; catalog_id: string | null; quantity: number };

// As on the phone, collapse portions consumed together before taking the EMA.
async function burnRates(db: D1Database, user: string, now: number) {
  const { results } = await db.prepare(`
    SELECT json_extract(e.payload, '$.batch.catalogId') AS ingredient, e.timestamp,
      min(json_extract(e.payload, '$.batch.addedAt')) AS added,
      sum(json_extract(e.payload, '$.consumedBase')) AS used
    FROM stock_ledger_events e
    WHERE e.user_id = ?1 AND e.timestamp <= ?2 AND e.kind <> 'UNDO'
      AND NOT EXISTS (SELECT 1 FROM stock_ledger_events u WHERE u.user_id = ?1
        AND u.kind = 'UNDO' AND u.group_id = e.group_id AND u.timestamp <= ?2
        AND json_extract(u.payload, '$.previousId') = e.event_id)
    GROUP BY ingredient, e.timestamp ORDER BY min(e.sequence)`)
    .bind(user, now).all<{ ingredient: string; timestamp: number; added: number; used: number }>();
  const starts = new Map<string, number>(), pending = new Map<string, number>(), rates = new Map<string, number>();
  for (const { ingredient, timestamp, added, used } of results) {
    if (!starts.has(ingredient)) starts.set(ingredient, added);
    if (!used) continue;
    const elapsed = timestamp - starts.get(ingredient)!;
    const consumed = used + (pending.get(ingredient) ?? 0);
    if (elapsed <= 0) {
      pending.set(ingredient, consumed);
      continue;
    }
    const sample = consumed * 86400 / elapsed;
    rates.set(ingredient, 0.3 * sample + 0.7 * (rates.get(ingredient) ?? sample));
    starts.set(ingredient, timestamp);
    pending.delete(ingredient);
  }
  return rates;
}

export async function runCheckins(env: Env, at: Date): Promise<number> {
  const { results: users } = await env.DB.prepare(
    "SELECT id, timezone, checkin_hour, apns_token, phone FROM users WHERE apns_token IS NOT NULL OR phone IS NOT NULL",
  ).all<UserRow>();
  const now = at.getTime() / 1000;
  const cutoff = now + Number(env.EXPIRY_WINDOW_DAYS) * 86400;
  let sent = 0;
  for (const user of users.filter((u) => localHour(u.timezone, at) === u.checkin_hour)) {
    const { results } = await env.DB.prepare(
      `SELECT id, name, expires_at, zone, catalog_id, COALESCE(quantity, 1) AS quantity
       FROM inventory_batches WHERE user_id = ? AND status = 'active' AND (expires_at IS NULL OR expires_at > ?)
       ORDER BY expires_at, id`,
    )
      .bind(user.id, now)
      .all<Stock>();
    const rates = results.some((i) => i.catalog_id && i.zone !== "freezer" && i.expires_at && i.expires_at > cutoff)
      ? await burnRates(env.DB, user.id, now) : new Map<string, number>();
    const remaining = new Map<string, number>();
    for (const row of results) {
      if (row.catalog_id) remaining.set(row.catalog_id, row.quantity + (remaining.get(row.catalog_id) ?? 0));
    }
    const items: ExpiringItem[] = [];
    for (const { id, name, zone, expires_at, catalog_id } of results) {
      if (zone === "freezer" || expires_at === null) continue;
      const rate = catalog_id && rates.get(catalog_id);
      if (expires_at <= cutoff || (catalog_id && rate && expires_at < now + remaining.get(catalog_id)! / rate * 86400)) {
        items.push({ id, name, expires_at });
      }
    }
    if (items.length === 0) continue;
    await sendCheckin(env, user, items);
    sent++;
  }
  return sent;
}
