import * as Sentry from "@sentry/cloudflare";
import { Hono } from "hono";
import { html } from "hono/html";
import type { AppEnv } from "../types";
import { information } from "./review";

// 1hrl.com: public homepage plus the privacy and support pages the App Store links to.
export const site = new Hono<AppEnv>();
site.use(Sentry.honoMiddleware(site));

site.use("*", async (c, next) => {
  const url = new URL(c.req.url);
  if (url.hostname.startsWith("www.")) {
    url.hostname = url.hostname.slice(4);
    return c.redirect(url.toString(), 301);
  }
  await next();
});

site.get("/", (c) => {
  c.header("Cache-Control", "public, max-age=300");
  return c.html(html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Fridgely · Know what's in your fridge</title>
<meta name="description" content="Fridgely keeps track of your groceries, warns you before food goes off and suggests meals from what you already have.">
<style>
body{margin:0;color:#241f39;background:linear-gradient(#d8eaff,#fffcf7 32rem) no-repeat;min-height:100vh;
font:1.1rem/1.6 "Avenir Next","Trebuchet MS",sans-serif}
main{max-width:46rem;margin:auto;padding:clamp(1.5rem,6vw,5rem) clamp(1.25rem,5vw,3rem)}
nav{display:flex;gap:1.25rem;flex-wrap:wrap;align-items:center}nav strong{margin-right:auto;font-size:1.25rem}
a{color:#5226b4;text-underline-offset:.2em}
h1{font-size:clamp(2.4rem,8vw,4.2rem);line-height:1.05;letter-spacing:-.045em;margin:3.5rem 0 1rem}
.lead{font-size:1.25rem;max-width:34rem}
ul{padding:0;list-style:none;display:grid;gap:1rem;grid-template-columns:repeat(auto-fit,minmax(12rem,1fr));margin:2.5rem 0}
li{background:#fff;border-radius:1.25rem;padding:1.1rem 1.25rem;box-shadow:0 1px 0 #e7e1f5}
li b{display:block}
.pill{display:inline-block;background:#ffd04a;border-radius:999px;padding:.6rem 1.2rem;font-weight:600}
footer{margin-top:4rem;font-size:.9rem;color:#6c6487}
</style></head><body><main>
<nav><strong>Fridgely</strong><a href="/privacy">Privacy</a><a href="/support">Support</a></nav>
<h1>Know what's in your fridge.</h1>
<p class="lead">Fridgely keeps track of your groceries, reminds you before food goes off and suggests meals from what you already have.</p>
<p><span class="pill">Coming soon to iPhone</span></p>
<ul>
<li><b>Scan your shelves</b>Snap a photo and Fridgely lists what it sees.</li>
<li><b>Fresh-date reminders</b>Gentle nudges before anything spoils.</li>
<li><b>Cook from your fridge</b>Recipe ideas that use what needs eating first.</li>
</ul>
<footer>© ${new Date().getUTCFullYear()} 1hrl · <a href="/privacy">Privacy Policy</a> · <a href="/support">Contact Support</a></footer>
</main></body></html>`);
});

site.route("/", information);
site.notFound((c) => c.redirect("/", 302));
