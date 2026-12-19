import { Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import { z } from "zod";
import { allowedLabel } from "../lib/moderation";
import type { AppEnv } from "../types";

export const household = new Hono<AppEnv>();

const text = z.string().trim().min(1).max(100).regex(/[\p{L}\p{N}]/u);
const nickname = text.max(30);
const action = z.discriminatedUnion("action", [
  z.strictObject({ action: z.literal("create"), nickname }),
  z.strictObject({ action: z.literal("invite") }),
  z.strictObject({ action: z.literal("join"), nickname, code: z.uuid() }),
  z.strictObject({ action: z.literal("shopping"), active: z.boolean() }),
  z.strictObject({ action: z.literal("buy"), label: text, shopper: z.uuid().optional() }),
  z.strictObject({ action: z.literal("claim"), label: text, until: z.int() }),
  z.strictObject({ action: z.literal("remove"), id: z.uuid() }),
  z.strictObject({ action: z.literal("block"), id: z.uuid() }),
  z.strictObject({ action: z.literal("report"), id: z.uuid(), kind: z.enum(["entry", "member"]) }),
  z.strictObject({ action: z.literal("leave") }),
]);

const home = "(SELECT home FROM household_members WHERE user_id = ?1)";
const member = "(SELECT id FROM household_members WHERE user_id = ?1)";
const visibleAuthor = "(author IS NULL OR author IN (SELECT id FROM visible_members WHERE viewer = ?1))";

async function digest(code: string) {
  const bytes = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(code.toLowerCase()));
  return Array.from(new Uint8Array(bytes), (b) => b.toString(16).padStart(2, "0")).join("");
}

household.use("*", async (c, next) => {
  c.header("Cache-Control", "private, no-store");
  await next();
});

household.get("/", async (c) => {
  const db = c.env.DB;
  const user = c.get("userId");
  const [members, entries] = await db.batch([
    db.prepare(`SELECT id, nickname, (user_id = ?1) AS me, shopping_until AS shoppingUntil
                FROM visible_members WHERE viewer = ?1 ORDER BY nickname, id LIMIT 12`).bind(user),
    db.prepare(`SELECT id, kind, label, author, expires FROM household_entries
                WHERE home = ${home} AND ${visibleAuthor} AND (expires IS NULL OR expires > unixepoch())
                ORDER BY label, id LIMIT 150`).bind(user),
  ]);
  return c.json({ members: members.results, entries: entries.results });
});

household.post("/", bodyLimit({ maxSize: 2048, onError: (c) => c.json({ error: "too_large" }, 413) }), async (c) => {
  const parsed = action.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) return c.json({ error: "invalid_input" }, 400);
  const data = parsed.data;
  if (("nickname" in data && !allowedLabel(data.nickname)) || ("label" in data && !allowedLabel(data.label))) {
    return c.json({ error: "filtered" }, 403);
  }
  const db = c.env.DB;
  const user = c.get("userId");
  const id = crypto.randomUUID();
  const conflict = () => c.json({ error: "household_changed" }, 409);
  switch (data.action) {
    case "create": {
      const created = await db.prepare(`INSERT OR IGNORE INTO household_members (user_id, id, home, nickname)
        VALUES (?, ?, ?, ?)`).bind(user, id, crypto.randomUUID(), data.nickname).run();
      if (!created.meta.changes) return conflict();
      break;
    }
    case "invite": {
      const issued = await db.prepare(`UPDATE household_members SET invite_hash = ?, invite_until = unixepoch() + 86400
        WHERE user_id = ?`).bind(await digest(id), user).run();
      if (!issued.meta.changes) return conflict();
      return c.json({ code: id });
    }
    case "join": {
      const hash = await digest(data.code);
      // Consume a single-use invitation in the same transaction as the successful insert.
      const [joined] = await db.batch([
        db.prepare(`INSERT OR IGNORE INTO household_members (user_id, id, home, nickname)
          SELECT ?, ?, inviter.home, ? FROM household_members inviter
          WHERE invite_hash = ? AND invite_until > unixepoch()
          AND NOT EXISTS (SELECT 1 FROM household_members m JOIN household_blocks b
            ON (b.blocker = m.user_id AND b.blocked = ?1) OR (b.blocked = m.user_id AND b.blocker = ?1)
            WHERE m.home = inviter.home)
          AND (SELECT count(*) FROM household_members m WHERE m.home = inviter.home) < 12`)
          .bind(user, id, data.nickname, hash),
        db.prepare(`UPDATE household_members SET invite_hash = NULL, invite_until = NULL
          WHERE invite_hash = ? AND EXISTS (SELECT 1 FROM household_members WHERE id = ?)`).bind(hash, id),
      ]);
      if (!joined.meta.changes) return conflict();
      break;
    }
    case "shopping": {
      const result = await db.prepare(`UPDATE household_members SET shopping_until =
        CASE WHEN ? THEN unixepoch() + 2700 ELSE NULL END WHERE user_id = ?`).bind(data.active ? 1 : 0, user).run();
      if (!result.meta.changes) return conflict();
      break;
    }
    case "buy":
    case "claim": {
      const expires = data.action === "claim" ? data.until : null;
      const now = Math.floor(Date.now() / 1000);
      if (expires !== null && (expires <= now || expires > now + 25 * 3600)) return c.json({ error: "invalid_time" }, 400);
      const label = data.label.replace(/\s+/g, " ");
      const key = label.normalize("NFKC").toLowerCase();
      const shopper = data.action === "buy" ? data.shopper ?? null : null;
      const [, inserted] = await db.batch([
        db.prepare(`DELETE FROM household_entries WHERE home = ${home} AND expires <= unixepoch()`).bind(user),
        db.prepare(`INSERT OR IGNORE INTO household_entries (id, home, kind, label, label_key, author, expires)
          SELECT ?, m.home, ?, ?, ?, m.id, ? FROM household_members m WHERE user_id = ?
          AND (?7 IS NULL OR EXISTS (SELECT 1 FROM visible_members s
            WHERE s.viewer = m.user_id AND s.id = ?7 AND s.shopping_until > unixepoch()))
          AND (SELECT count(*) FROM household_entries e WHERE e.home = m.home) < 150`)
          .bind(id, data.action, label, key, expires, user, shopper),
      ]);
      if (!inserted.meta.changes) return conflict();
      break;
    }
    case "remove": {
      const result = await db.prepare(`DELETE FROM household_entries WHERE home = ${home} AND id = ?2
        AND ${visibleAuthor} AND (kind = 'buy' OR author = ${member})`).bind(user, data.id).run();
      if (!result.meta.changes) return conflict();
      break;
    }
    case "block": {
      const result = await db.prepare(`INSERT OR IGNORE INTO household_blocks (blocker, blocked)
        SELECT ?1, user_id FROM visible_members WHERE viewer = ?1 AND id = ?2 AND user_id <> ?1`).bind(user, data.id).run();
      if (!result.meta.changes) return conflict();
      break;
    }
    case "report": {
      if (!(await c.env.INBOX_LIMIT.limit({ key: user })).success) return c.json({ error: "rate_limited" }, 429);
      // Snapshot the actual shared content, not an accusation supplied by the client.
      const source = data.kind === "member"
        ? `SELECT ?3, 'member', ?1, user_id, nickname FROM visible_members WHERE viewer = ?1 AND id = ?2 AND user_id <> ?1`
        : `SELECT ?3, 'entry', ?1, (SELECT user_id FROM household_members WHERE id = author), label
           FROM household_entries WHERE home = ${home} AND ${visibleAuthor} AND id = ?2
           AND (expires IS NULL OR expires > unixepoch()) AND (author IS NULL OR author <> ${member})`;
      const result = await db.prepare(`INSERT INTO review_inbox (id, kind, reporter, subject, content) ${source}`)
        .bind(user, data.id, id).run();
      if (!result.meta.changes) return conflict();
      break;
    }
    case "leave":
      await db.batch([
        db.prepare(`DELETE FROM household_entries WHERE home = ${home} AND
          (author = ${member} OR NOT EXISTS
          (SELECT 1 FROM household_members WHERE home = ${home} AND user_id <> ?1))`).bind(user),
        db.prepare("DELETE FROM household_members WHERE user_id = ?").bind(user),
      ]);
      break;
  }
  return c.json({ ok: true });
});
