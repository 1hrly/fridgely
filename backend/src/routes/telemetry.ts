import { Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import { z } from "zod";
import type { AppEnv } from "../types";

// Anonymous app health from the iOS app: daily opens and Apple MetricKit diagnostics.
// No account, grocery or personal data. install_id is a random per-install UUID.
export const telemetry = new Hono<AppEnv>();

const label = z.string().trim().min(1).max(64);
const device = z.strictObject({
  install_id: z.uuid(),
  app_version: label,
  os_version: label,
  device: label,
});

const diagnostics = device.extend({
  diagnostics: z.array(z.strictObject({
    kind: z.enum(["crash", "hang", "cpu", "disk"]),
    signature: z.string().trim().min(1).max(300),
    detail: z.string().max(16_000),
    occurred_at: z.number().int().positive(),
  })).min(1).max(20),
});

const limit = bodyLimit({ maxSize: 340_000, onError: (c) => c.json({ error: "too_large" }, 413) });

telemetry.use("*", async (c, next) => {
  c.header("Cache-Control", "no-store");
  const ip = c.req.header("CF-Connecting-IP") ?? "local";
  if (!(await c.env.INBOX_LIMIT.limit({ key: `telemetry:${ip}` })).success) return c.json({ error: "rate_limited" }, 429);
  await next();
});

telemetry.post("/launch", limit, async (c) => {
  const input = device.safeParse(await c.req.json().catch(() => null));
  if (!input.success) return c.json({ error: "invalid_input" }, 400);
  const d = input.data;
  await c.env.DB.prepare(`INSERT INTO app_launches (day, install_id, app_version, os_version, device)
    VALUES (date('now'), ?, ?, ?, ?) ON CONFLICT (day, install_id) DO UPDATE SET
    app_version = excluded.app_version, os_version = excluded.os_version, device = excluded.device`)
    .bind(d.install_id, d.app_version, d.os_version, d.device).run();
  return c.json({ ok: true });
});

telemetry.post("/diagnostics", limit, async (c) => {
  const input = diagnostics.safeParse(await c.req.json().catch(() => null));
  if (!input.success) return c.json({ error: "invalid_input" }, 400);
  const d = input.data;
  const now = Math.floor(Date.now() / 1000);
  await c.env.DB.batch(d.diagnostics.map((item) => c.env.DB.prepare(`INSERT INTO app_diagnostics
    (kind, install_id, app_version, os_version, device, signature, detail, occurred_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)`)
    .bind(item.kind, d.install_id, d.app_version, d.os_version, d.device, item.signature, item.detail,
      Math.min(item.occurred_at, now))));
  return c.json({ ok: true }, 201);
});
