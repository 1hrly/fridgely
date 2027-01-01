import * as Sentry from "@sentry/cloudflare";
import { Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import type { Context } from "hono";
import { deleteCookie, getCookie, setCookie } from "hono/cookie";
import { sign, verify } from "hono/jwt";
import { type Env, collect } from "../stats/data";
import { jobPlans, loadGithub, recordEvent, stepEstimates, verifySignature, workflowStats } from "../stats/github";
import { PANEL_SCRIPTS, dashboard, liveSection, loginPage, setupPage } from "../stats/view";
import { fromThisSite } from "../lib/origin";
import { caller, scriptCsp } from "../lib/security";
import { icons } from "./icons";
import type { AppEnv } from "../types";

// stats.1hrl.com: private control panel. Password is the STATS_PASSWORD Worker secret.
export const stats = new Hono<AppEnv>();
stats.use(Sentry.honoMiddleware(stats));

// __Host-: browsers only accept it over HTTPS, for exactly this host.
const COOKIE = "__Host-stats";
// Includes the password, so changing it signs out every device.
const cookieKey = (env: Env) => `${env.JWT_SECRET}:stats:${env.STATS_PASSWORD}`;
let panelCsp: Promise<string> | undefined;
const envOf = (c: Context<AppEnv>) => c.env as Env;

stats.use("*", async (c, next) => {
  await next();
  if (!c.res.headers.has("Cache-Control")) c.header("Cache-Control", "no-store");
  c.header("X-Frame-Options", "DENY");
  c.header("X-Robots-Tag", "noindex, nofollow");
  c.header("Referrer-Policy", "same-origin");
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

// Tab and home-screen icons. Public, because the sign-in page shows them too.
stats.route("/", icons);

const digest = async (value: string) => crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
// Phones can type the same characters in another Unicode form or paste a stray space, so both sides are normalized.
const tidy = (value: string) => value.normalize("NFC").trim();
const passwordMatches = async (given: string, expected: string) =>
  crypto.subtle.timingSafeEqual(await digest(tidy(given)), await digest(tidy(expected)));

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
  return c.html(loginPage(c.req.query("failed") !== undefined ? "wrong" : c.req.query("nocookie") !== undefined ? "nocookie" : undefined));
});

stats.post("/login", bodyLimit({ maxSize: 4096 }), async (c) => {
  const env = envOf(c);
  if (!env.STATS_PASSWORD) return c.html(setupPage(), 503);
  // Every refusal shows the sign-in page with its reason, never a bare text page.
  if (!fromThisSite(c)) return c.html(loginPage("blocked"), 403);
  if (!(await env.INBOX_LIMIT.limit({ key: `stats-login:${caller(c)}` })).success) return c.html(loginPage("busy"), 429);
  const form = await c.req.parseBody().catch(() => ({} as Record<string, unknown>));
  const password = typeof form.password === "string" ? form.password : "";
  if (!password || !(await passwordMatches(password, env.STATS_PASSWORD))) return c.redirect("/login?failed", 303);
  const maxAge = 30 * 86400;
  const token = await sign({ scope: "stats", exp: Math.floor(Date.now() / 1000) + maxAge }, cookieKey(env), "HS256");
  // Lax, not Strict: Safari on iPhone withheld the Strict cookie, so phones went straight back to sign-in
  // (owner's report, 2026-12-21). Posts still need fromThisSite, and the panel can't be framed.
  setCookie(c, COOKIE, token, { httpOnly: true, secure: true, sameSite: "Lax", path: "/", maxAge });
  return c.redirect("/?signedin", 303);
});

stats.post("/logout", (c) => {
  deleteCookie(c, COOKIE, { path: "/", secure: true });
  return c.redirect("/login", 303);
});

stats.get("/", async (c) => {
  if (!envOf(c).STATS_PASSWORD) return c.html(setupPage(), 503);
  // Arriving straight from a correct password without the cookie means the browser refused to keep it: say so.
  if (!(await signedIn(c))) return c.redirect(c.req.query("signedin") !== undefined ? "/login?nocookie" : "/login", 302);
  c.header("Content-Security-Policy", await (panelCsp ??= scriptCsp(PANEL_SCRIPTS, "'self' https://api.github.com")));
  return c.html(dashboard(await collect(envOf(c))));
});

// Polled every 10 s by the panel: the live builds block and which runs are in progress.
stats.get("/live", async (c) => {
  if (!envOf(c).STATS_PASSWORD || !(await signedIn(c))) return c.json({ error: "unauthorized" }, 401);
  const { runs } = await loadGithub(c.env.DB, 30);
  const data = { runs, workflows: workflowStats(runs), jobPlans: jobPlans(runs), stepPlans: stepEstimates(runs), now: Math.floor(Date.now() / 1000) };
  return c.json({
    running: runs.filter((run) => run.status !== "completed").map((run) => run.id).join(","),
    html: String(await liveSection(data)),
  });
});

stats.notFound((c) => c.text("Not found", 404));
