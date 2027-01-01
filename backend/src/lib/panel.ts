import * as Sentry from "@sentry/cloudflare";
import { type Context, Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import { deleteCookie, getCookie, setCookie } from "hono/cookie";
import { sign, verify } from "hono/jwt";
import { icons } from "../routes/icons";
import type { Env } from "../stats/data";
import { loginPage, setupPage } from "../stats/view";
import type { AppEnv } from "../types";
import { fromThisSite } from "./origin";
import { caller } from "./security";

// The lock shared by the private pages, stats.1hrl.com and rahul.1hrl.com: one password, a cookie per host.

// __Host-: browsers only accept it over HTTPS, for exactly this host.
const COOKIE = "__Host-stats";
// Includes the password, so changing it signs out every device.
const cookieKey = (env: Env) => `${env.JWT_SECRET}:stats:${env.STATS_PASSWORD}`;
export const envOf = (c: Context<AppEnv>) => c.env as Env;

const digest = async (value: string) => crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
// Phones can type the same characters in another Unicode form or paste a stray space, so both sides are normalized.
const tidy = (value: string) => value.normalize("NFC").trim();
const passwordMatches = async (given: string, expected: string) =>
  crypto.subtle.timingSafeEqual(await digest(tidy(given)), await digest(tidy(expected)));

const TRIES = 10, WINDOW = 15 * 60;
const callerHash = async (c: Context<AppEnv>) => {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(c.env.JWT_SECRET + ":login"), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(caller(c))))));
};

export const signedIn = async (c: Context<AppEnv>) => {
  const token = getCookie(c, COOKIE);
  if (!token || !envOf(c).STATS_PASSWORD) return false;
  try {
    return (await verify(token, cookieKey(envOf(c)), "HS256")).scope === "stats";
  } catch {
    return false;
  }
};

/** The response to send instead of a private page, or nothing when signed in. */
export async function requireSignIn(c: Context<AppEnv>) {
  if (!envOf(c).STATS_PASSWORD) return c.html(setupPage(), 503);
  // Arriving straight from a correct password without the cookie means the browser refused to keep it: say so.
  if (!(await signedIn(c))) return c.redirect(c.req.query("signedin") !== undefined ? "/login?nocookie" : "/login", 302);
}

/** A private host's app with its headers, icons, sign-in and sign-out. */
export function lockedPanel() {
  const panel = new Hono<AppEnv>();
  panel.use(Sentry.honoMiddleware(panel));
  panel.use("*", async (c, next) => {
    await next();
    if (!c.res.headers.has("Cache-Control")) c.header("Cache-Control", "no-store");
    c.header("X-Frame-Options", "DENY");
    c.header("X-Robots-Tag", "noindex, nofollow");
    c.header("Referrer-Policy", "same-origin");
  });
  // Tab and home-screen icons. Public, because the sign-in page shows them too.
  panel.route("/", icons);

  panel.get("/login", (c) => {
    if (!envOf(c).STATS_PASSWORD) return c.html(setupPage(), 503);
    return c.html(loginPage(c.req.query("failed") !== undefined ? "wrong" : c.req.query("nocookie") !== undefined ? "nocookie" : undefined));
  });

  panel.post("/login", bodyLimit({ maxSize: 4096 }), async (c) => {
    const env = envOf(c);
    if (!env.STATS_PASSWORD) return c.html(setupPage(), 503);
    // Every refusal shows the sign-in page with its reason, never a bare text page.
    if (!fromThisSite(c)) return c.html(loginPage("blocked"), 403);
    // Count this try before checking it, so parallel guesses can't slip past. A refused try isn't recorded.
    const who = await callerHash(c);
    const counted = await env.DB.prepare(`INSERT INTO login_attempts (caller, at) SELECT ?1, unixepoch()
      WHERE (SELECT count(*) FROM login_attempts WHERE caller = ?1 AND at > unixepoch() - ?2) < ?3 RETURNING id`)
      .bind(who, WINDOW, TRIES).first();
    if (!counted) return c.html(loginPage("busy"), 429);
    const form = await c.req.parseBody().catch(() => ({} as Record<string, unknown>));
    const password = typeof form.password === "string" ? form.password : "";
    if (!password || !(await passwordMatches(password, env.STATS_PASSWORD))) return c.redirect("/login?failed", 303);
    await env.DB.prepare("DELETE FROM login_attempts WHERE caller = ?").bind(who).run();
    const maxAge = 30 * 86400;
    const token = await sign({ scope: "stats", exp: Math.floor(Date.now() / 1000) + maxAge }, cookieKey(env), "HS256");
    // Lax, not Strict: Safari on iPhone withheld the Strict cookie, so phones went straight back to sign-in
    // (owner's report, 2026-12-21). Posts still need fromThisSite, and the panel can't be framed.
    setCookie(c, COOKIE, token, { httpOnly: true, secure: true, sameSite: "Lax", path: "/", maxAge });
    return c.redirect("/?signedin", 303);
  });

  panel.post("/logout", (c) => {
    deleteCookie(c, COOKIE, { path: "/", secure: true });
    return c.redirect("/login", 303);
  });
  panel.notFound((c) => c.text("Not found", 404));
  return panel;
}
