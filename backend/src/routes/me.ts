import { Hono } from "hono";
import { type AppEnv, notImplemented } from "../types";

export const me = new Hono<AppEnv>();

// TODO: read/update timezone, checkin_hour, phone, store_photos; register the APNs device token.
me.get("/", () => notImplemented("me.get"));
me.patch("/", () => notImplemented("me.update"));
me.put("/device", () => notImplemented("me.device"));

// Only a fresh deletion session is valid here. Apple subjects are not inventory IDs.
me.delete("/", async (c) => {
  const db = c.env.DB;
  const subject = c.get("userId");
  const photos = await db.prepare(`SELECT DISTINCT photo_key FROM fridge_items
    WHERE user_id = (SELECT id FROM users WHERE apple_sub = ?1) AND photo_key IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM fridge_items other JOIN users u ON other.user_id = u.id
      WHERE other.photo_key = fridge_items.photo_key AND u.apple_sub <> ?1)`).bind(subject).all<{ photo_key: string }>();
  // Delete objects first so a failed R2 request can be retried with the keys still in D1.
  for (let i = 0; i < photos.results.length; i += 1000) {
    await c.env.PHOTOS.delete(photos.results.slice(i, i + 1000).map((row) => row.photo_key));
  }
  await db.batch([
    db.prepare("DELETE FROM review_inbox WHERE reporter = ?1 OR subject = ?1").bind(subject),
    db.prepare("DELETE FROM household_blocks WHERE blocker = ?1 OR blocked = ?1").bind(subject),
    db.prepare(`DELETE FROM household_entries WHERE home = (SELECT home FROM household_members WHERE user_id = ?1)
      AND (author = (SELECT id FROM household_members WHERE user_id = ?1)
        OR NOT EXISTS (SELECT 1 FROM household_members m WHERE m.home = household_entries.home AND m.user_id <> ?1))`).bind(subject),
    db.prepare("DELETE FROM household_members WHERE user_id = ?").bind(subject),
    db.prepare("DELETE FROM users WHERE apple_sub = ?").bind(subject),
    db.prepare("DELETE FROM apple_sessions WHERE subject = ?").bind(subject),
  ]);
  c.header("Cache-Control", "no-store");
  return c.json({ ok: true });
});
