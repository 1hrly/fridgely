import { Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import { z } from "zod";
import { catalog, measure } from "../lib/catalog";
import type { AppEnv } from "../types";

export const events = new Hono<AppEnv>();

const instant = z.number().min(0).max(253402300799);
const amount = z.number().min(0).max(1_000_000_000);
const batch = z.strictObject({
  id: z.string().min(1).max(128),
  catalogId: z.string().min(1).max(256),
  name: z.string().trim().min(1).max(100),
  category: z.string().max(60).optional(),
  unit: z.string().max(24).optional(),
  initialQtyBase: amount.positive(),
  remainingQtyBase: amount,
  addedAt: instant,
  zone: z.enum(["fridge", "freezer", "pantry"]),
  zoneEnteredAt: instant,
  openedAt: instant.optional(),
  visualRipenessScore: z.number().min(0).max(1),
  labelExpiryDate: instant.optional(),
}).refine((b) => b.initialQtyBase >= b.remainingQtyBase && b.catalogId === measure(b.name, b.unit ?? "").catalogId);
const event = z.strictObject({
  id: z.uuid(), groupId: z.uuid(), previousId: z.uuid().optional(),
  kind: z.enum(["SCAN_IN", "MANUAL_SCRUB", "RECIPE_COOKED", "PLATE_LOGGED", "MOVED_ZONE",
    "NOTIFICATION_CALIBRATED", "MARKED_SPOILED", "OPENED", "UNDO"]),
  timestamp: instant, batch, deltaQtyBase: z.number().min(-1_000_000_000).max(1_000_000_000),
  consumedBase: amount, wastedBase: amount,
}).refine((e) => {
  if (e.id === e.previousId || (e.kind !== "MARKED_SPOILED" && e.wastedBase !== 0)) return false;
  switch (e.kind) {
    case "SCAN_IN": return e.deltaQtyBase > 0 && e.consumedBase === 0;
    case "PLATE_LOGGED":
    case "RECIPE_COOKED": return e.consumedBase > 0 && Math.abs(e.deltaQtyBase + e.consumedBase) < 1e-6;
    case "MOVED_ZONE":
    case "OPENED": return e.deltaQtyBase === 0 && e.consumedBase === 0;
    case "UNDO": return !!e.previousId && e.consumedBase === 0;
    case "MARKED_SPOILED": return e.wastedBase > 0;
    default: return true;
  }
});
const input = z.strictObject({ events: z.array(event).min(1).max(40) });

events.post("/batch", bodyLimit({
  maxSize: 128_000, onError: (c) => c.json({ error: "too_large" }, 413),
}), async (c) => {
  const parsed = input.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) return c.json({ error: "invalid_input" }, 400);
  const user = c.get("userId");
  const db = c.env.DB;
  const insert = db.prepare(`INSERT INTO stock_ledger_events
    (user_id, event_id, batch_id, group_id, kind, delta_qty_base, timestamp, payload, base_unit)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(user_id,event_id) DO UPDATE SET payload=excluded.payload WHERE payload <> excluded.payload`);
  const statements = parsed.data.events.map((e) => insert.bind(user, e.id, e.batch.id, e.groupId, e.kind,
    e.deltaQtyBase, e.timestamp, JSON.stringify(e), measure(e.batch.name, e.batch.unit ?? "").unit));
  try {
    await db.batch([
      db.prepare(`INSERT INTO ingredient_catalog(id, spec)
        SELECT json_extract(value, '$.id'), value FROM json_each(?) WHERE true
        ON CONFLICT(id) DO UPDATE SET spec=excluded.spec WHERE spec <> excluded.spec`).bind(JSON.stringify(catalog)),
      ...statements,
    ]);
  } catch (error) {
    if (error instanceof Error && error.message.includes("ledger_conflict")) {
      return c.json({ error: "stock_conflict" }, 409);
    }
    throw error;
  }
  return c.json({ ok: true });
});

events.get("/", async (c) => {
  c.header("Cache-Control", "private, no-store");
  const after = z.coerce.number().int().nonnegative().safeParse(c.req.query("after") ?? 0);
  if (!after.success) return c.json({ error: "invalid_cursor" }, 400);
  const { results } = await c.env.DB.prepare(`SELECT sequence, payload FROM stock_ledger_events
    WHERE user_id = ? AND sequence > ? ORDER BY sequence LIMIT 101`)
    .bind(c.get("userId"), after.data).all<{ sequence: number; payload: string }>();
  const page = results.slice(0, 100);
  return c.json({ owner: c.get("userId"), events: page.map((row) => JSON.parse(row.payload)),
    cursor: page.at(-1)?.sequence ?? after.data, more: results.length > page.length });
});
