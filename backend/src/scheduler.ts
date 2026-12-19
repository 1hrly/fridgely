import { type CheckinUser, type ExpiringItem, sendCheckin } from "./lib/notify";

export function localHour(timezone: string, at: Date): number {
  return Number(new Intl.DateTimeFormat("en-US", { timeZone: timezone, hour: "numeric", hourCycle: "h23" }).format(at));
}

type UserRow = CheckinUser & { timezone: string; checkin_hour: number };

export async function runCheckins(env: Env, at: Date): Promise<number> {
  const { results: users } = await env.DB.prepare(
    "SELECT id, timezone, checkin_hour, apns_token, phone FROM users WHERE apns_token IS NOT NULL OR phone IS NOT NULL",
  ).all<UserRow>();
  const cutoff = Math.floor(at.getTime() / 1000) + Number(env.EXPIRY_WINDOW_DAYS) * 86400;
  let sent = 0;
  for (const user of users.filter((u) => localHour(u.timezone, at) === u.checkin_hour)) {
    const { results: items } = await env.DB.prepare(
      "SELECT id, name, expires_at FROM fridge_items WHERE user_id = ? AND status = 'active' AND expires_at <= ? ORDER BY expires_at",
    )
      .bind(user.id, cutoff)
      .all<ExpiringItem>();
    if (items.length === 0) continue;
    await sendCheckin(env, user, items);
    sent++;
  }
  return sent;
}
