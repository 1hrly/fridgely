import * as Sentry from "@sentry/cloudflare";
import { Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import type { Context } from "hono";
import { deleteCookie, getCookie, setCookie } from "hono/cookie";
import { sign, verify } from "hono/jwt";
import { type Env, collect } from "../stats/data";
import { jobEstimates, loadGithub, recordEvent, stepEstimates, verifySignature, workflowStats } from "../stats/github";
import { FONT_VERSION, font } from "../stats/fonts";
import { dashboard, liveSection, loginPage, setupPage } from "../stats/view";
import { fromThisSite } from "../lib/origin";
import type { AppEnv } from "../types";

// stats.1hrl.com: private control panel. Password is the STATS_PASSWORD Worker secret.
export const stats = new Hono<AppEnv>();
stats.use(Sentry.honoMiddleware(stats));

const COOKIE = "fridgely_stats";
const cookieKey = (env: Env) => env.JWT_SECRET + ":stats";
const envOf = (c: Context<AppEnv>) => c.env as Env;

stats.use("*", async (c, next) => {
  await next();
  if (!c.res.headers.has("Cache-Control")) c.header("Cache-Control", "no-store");
  c.header("X-Frame-Options", "DENY");
  c.header("X-Robots-Tag", "noindex, nofollow");
  c.header("Referrer-Policy", "same-origin");
});

// Geist and Geist Mono for the panel. Public like any web font; the versioned path lets browsers keep them a year.
stats.get("/fonts/:version/:file", (c) => {
  const bytes = c.req.param("version") === FONT_VERSION ? font(c.req.param("file")) : undefined;
  if (!bytes) return c.text("Not found", 404);
  return c.body(bytes, 200, { "Content-Type": "font/woff2", "Cache-Control": "public, max-age=31536000, immutable" });
});

// GitHub repository webhook: workflow_run, workflow_job and push events. Signed with GITHUB_WEBHOOK_SECRET.
stats.post("/hooks/github", bodyLimit({ maxSize: 2_000_000, onError: (c) => c.json({ error: "too_large" }, 413) }), async (c) => {
  const secret = envOf(c).GITHUB_WEBHOOK_SECRET;
  if (!secret) return c.json({ error: "not_configured" }, 503);
  const body = await c.req.text();
  if (!(await verifySignature(secret, body, c.req.header("X-Hub-Signature-256")))) return c.json({ error: "bad_signature" }, 401);
  const event = c.req.header("X-GitHub-Event") ?? "";
  if (event === "ping") return c.json({ ok: true });
  let payload: Record<string, unknown>;
  try { payload = JSON.parse(body); } catch { return c.json({ error: "invalid_json" }, 400); }
  const stored = await recordEvent(c.env.DB, event, payload);
  return c.json({ ok: true, stored });
});

const digest = async (value: string) => crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
const passwordMatches = async (given: string, expected: string) =>
  crypto.subtle.timingSafeEqual(await digest(given), await digest(expected));

const signedIn = async (c: Context<AppEnv>) => {
  const token = getCookie(c, COOKIE);
  if (!token) return false;
  try {
    return (await verify(token, cookieKey(envOf(c)), "HS256")).scope === "stats";
  } catch {
    return false;
  }
};

stats.get("/login", (c) => {
  if (!envOf(c).STATS_PASSWORD) return c.html(setupPage(), 503);
  return c.html(loginPage(c.req.query("failed") !== undefined));
});

stats.post("/login", bodyLimit({ maxSize: 4096 }), async (c) => {
  const env = envOf(c);
  if (!env.STATS_PASSWORD) return c.html(setupPage(), 503);
  if (!fromThisSite(c)) return c.text("Invalid origin", 403);
  const ip = c.req.header("CF-Connecting-IP") ?? "local";
  if (!(await env.INBOX_LIMIT.limit({ key: `stats-login:${ip}` })).success) return c.text("Too many attempts. Wait a minute.", 429);
  const form = await c.req.parseBody().catch(() => ({} as Record<string, unknown>));
  const password = typeof form.password === "string" ? form.password : "";
  if (!password || !(await passwordMatches(password, env.STATS_PASSWORD))) return c.redirect("/login?failed", 303);
  const maxAge = 30 * 86400;
  const token = await sign({ scope: "stats", exp: Math.floor(Date.now() / 1000) + maxAge }, cookieKey(env), "HS256");
  setCookie(c, COOKIE, token, { httpOnly: true, secure: true, sameSite: "Strict", path: "/", maxAge });
  return c.redirect("/", 303);
});

stats.post("/logout", (c) => {
  deleteCookie(c, COOKIE, { path: "/", secure: true });
  return c.redirect("/login", 303);
});

stats.get("/", async (c) => {
  if (!envOf(c).STATS_PASSWORD) return c.html(setupPage(), 503);
  if (!(await signedIn(c))) return c.redirect("/login", 302);
  return c.html(dashboard(await collect(envOf(c))));
});

// Polled every 10 s by the panel: the live builds block and which runs are in progress.
stats.get("/live", async (c) => {
  if (!envOf(c).STATS_PASSWORD || !(await signedIn(c))) return c.json({ error: "unauthorized" }, 401);
  const { runs } = await loadGithub(c.env.DB, 30);
  const data = { runs, workflows: workflowStats(runs), jobEstimates: jobEstimates(runs), stepPlans: stepEstimates(runs), now: Math.floor(Date.now() / 1000) };
  return c.json({
    running: runs.filter((run) => run.status !== "completed").map((run) => run.id).join(","),
    html: String(await liveSection(data)),
  });
});

stats.notFound((c) => c.text("Not found", 404));
