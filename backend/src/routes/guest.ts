import { tour } from "./tour";
import { Hono } from "hono";
import { GUEST_DAILY_LIMIT } from "../lib/limits";
import { caller } from "../lib/security";
import type { AppEnv } from "../types";
import { assistant } from "./assistant";
import { recipes } from "./recipes";
import { reports } from "./review";

// Guest requests use only the supplied snapshot. Never route them to saved
// inventory, account or household handlers, or accept a caller's identity.
export const guest = new Hono<AppEnv>();
const paths = new Set(["/guest/tour", "/guest/assistant", "/guest/scans", "/guest/recipes/optimize", "/guest/reports"]);
guest.use("*", async (c, next) => {
  if (c.req.method !== "POST" || !paths.has(c.req.path)) return c.notFound();
  c.header("Cache-Control", "private, no-store");
  if (!(await c.env.INBOX_LIMIT.limit({ key: `guest:${caller(c)}` })).success) {
    return c.json({ error: "rate_limited" }, 429);
  }
  // A single atomic write caps requests across all edge locations. A failed
  // quota check must never fall through to a paid provider request.
  const allowed = await c.env.DB.prepare(`
    INSERT INTO guest_usage (id, day, requests) VALUES (1, date('now'), 1)
    ON CONFLICT(id) DO UPDATE SET day = excluded.day,
      requests = CASE WHEN day = excluded.day THEN requests + 1 ELSE 1 END
    WHERE day <> excluded.day OR requests < ${GUEST_DAILY_LIMIT}
    RETURNING requests
  `).first();
  if (!allowed) return c.json({ error: "daily_limit" }, 429);
  c.set("userId", "guest:" + crypto.randomUUID());
  await next();
});
guest.route("/", assistant);
guest.route("/recipes", recipes);
guest.route("/reports", reports);
guest.route("/", tour);
