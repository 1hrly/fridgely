import { monitoring } from "./monitoring";
import * as Sentry from "@sentry/cloudflare";
import { Hono } from "hono";
import { requireAuth } from "./middleware/auth";
import { assistant } from "./routes/assistant";
import { auth } from "./routes/auth";
import { events } from "./routes/events";
import { guest } from "./routes/guest";
import { household } from "./routes/household";
import { items } from "./routes/items";
import { me } from "./routes/me";
import { rahul } from "./routes/rahul";
import { recipes } from "./routes/recipes";
import { replies } from "./routes/replies";
import { redirectToHttps, secured } from "./lib/security";
import { icons } from "./routes/icons";
import { information, reports } from "./routes/review";
import { webhooks } from "./routes/webhooks";
import { shelfLife } from "./routes/shelfLife";
import { site } from "./routes/site";
import { stats } from "./routes/stats";
import { telemetry } from "./routes/telemetry";
import { runCheckins } from "./scheduler";
import type { AppEnv } from "./types";

export const app = new Hono<AppEnv>();
app.use(Sentry.honoMiddleware(app));

app.get("/health", (c) => c.json({ ok: true }));
app.route("/", icons);
app.route("/", information);
app.route("/", shelfLife);
app.route("/auth", auth);
app.route("/guest", guest);
app.route("/webhooks", webhooks);
app.route("/telemetry", telemetry);

app.use("/v1/*", requireAuth);
// Each of these can call paid AI, so one account can't run up the bill. Guests have their own limits.
for (const path of ["/v1/assistant", "/v1/scans", "/v1/recipes", "/v1/recipes/optimize"]) {
  app.use(path, async (c, next) => {
    if (!(await c.env.AI_LIMIT.limit({ key: c.get("userId") })).success) return c.json({ error: "rate_limited" }, 429);
    await next();
  });
}
app.route("/v1/me", me);
app.route("/v1/reports", reports);
app.route("/v1", assistant);
app.route("/v1/household", household);
app.route("/v1/items", items);
app.route("/v1/events", events);
app.route("/v1/recipes", recipes);
app.route("/v1/replies", replies);

app.onError((err, c) => {
  console.error(JSON.stringify({ event: "request.error", path: c.req.path, message: err.message }));
  // Shown on stats.1hrl.com. Never record request bodies or headers.
  const record = c.env.DB.prepare("INSERT INTO api_errors (method, path, message) VALUES (?, ?, ?)")
    .bind(c.req.method, c.req.routePath || c.req.path.slice(0, 200), err.message.slice(0, 500)).run().catch(() => {});
  try { c.executionCtx.waitUntil(record); } catch { /* no execution context in unit tests */ }
  return c.json({ error: "internal_error" }, 500);
});

const heartbeat = (env: Env, ok: boolean, detail: string) => env.DB.batch([
  env.DB.prepare("INSERT INTO heartbeats (name, at, detail) VALUES ('cron', unixepoch(), ?) ON CONFLICT (name) DO UPDATE SET at = excluded.at, detail = excluded.detail").bind(detail),
  env.DB.prepare("INSERT INTO cron_runs (at, ok, detail) VALUES (unixepoch(), ?, ?)").bind(ok ? 1 : 0, detail),
]);

const worker = {
  // stats.1hrl.com is the private health dashboard, rahul.1hrl.com the owner's overview, 1hrl.com the public homepage; anything else is the API.
  async fetch(request, env, ctx) {
    const redirect = redirectToHttps(request);
    if (redirect) return redirect;
    const host = new URL(request.url).hostname;
    const target = host.startsWith("stats.") ? stats : host.startsWith("rahul.") ? rahul : host === "1hrl.com" || host === "www.1hrl.com" ? site : app;
    return secured(await target.fetch(request, env, ctx));
  },
  async scheduled(controller, env) {
    await env.DB.batch([
      env.DB.prepare("DELETE FROM apple_sessions WHERE expires <= unixepoch()"),
      env.DB.prepare("DELETE FROM review_inbox WHERE created_at <= unixepoch() - 30 * 86400"),
      env.DB.prepare("DELETE FROM household_entries WHERE expires <= unixepoch()"),
      env.DB.prepare("DELETE FROM app_launches WHERE day < date('now', '-90 days')"),
      env.DB.prepare("DELETE FROM app_diagnostics WHERE received_at <= unixepoch() - 90 * 86400"),
      env.DB.prepare("DELETE FROM api_errors WHERE at <= unixepoch() - 30 * 86400"),
      env.DB.prepare("DELETE FROM login_attempts WHERE at <= unixepoch() - 86400"),
      env.DB.prepare("DELETE FROM cron_runs WHERE at <= unixepoch() - 90 * 86400"),
      env.DB.prepare("DELETE FROM gh_jobs WHERE run_id IN (SELECT id FROM gh_runs WHERE created_at <= unixepoch() - 180 * 86400)"),
      env.DB.prepare("DELETE FROM gh_runs WHERE created_at <= unixepoch() - 180 * 86400"),
      env.DB.prepare("DELETE FROM gh_commits WHERE at <= unixepoch() - 180 * 86400"),
    ]);
    let sent: number;
    try {
      sent = await runCheckins(env, new Date(controller.scheduledTime));
    } catch (error) {
      await heartbeat(env, false, "Failed: " + String(error).slice(0, 200));
      throw error;
    }
    await heartbeat(env, true, `Sent ${sent} check-ins`);
    Sentry.logger.info("Hourly check-ins completed");
    console.log(JSON.stringify({ event: "checkins.done", sent }));
  },
} satisfies ExportedHandler<Env>;

export default Sentry.withSentry(monitoring, worker);
