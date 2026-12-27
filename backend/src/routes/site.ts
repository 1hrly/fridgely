import * as Sentry from "@sentry/cloudflare";
import { Hono } from "hono";
import { html } from "hono/html";
import type { AppEnv } from "../types";
import { ICON_LINKS, oneIcons } from "./icons";
import { information } from "./review";

// 1hrl.com: a one-line homepage plus the privacy and support pages the app and App Store link to.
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

// The homepage is one line (owner's request, 2026-12-21): contact by mail only.
site.get("/", (c) => {
  c.header("Cache-Control", "public, max-age=300");
  return c.html(html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>1hrl</title>${ICON_LINKS}
<style>
html,body{height:100%}
body{margin:0;display:grid;place-items:center;background:#fdfdfc;color:#171717;-webkit-font-smoothing:antialiased;
font-family:ui-rounded,"SF Pro Rounded",-apple-system,BlinkMacSystemFont,system-ui,"Segoe UI",Roboto,sans-serif}
@media(prefers-color-scheme:dark){body{background:#121110;color:#fafafa}}
p{margin:0;padding:24px;font-size:clamp(32px,7vw,72px);line-height:1.15;font-weight:600;text-align:center;text-wrap:balance}
a{color:inherit;text-decoration:underline;text-decoration-thickness:.06em;text-underline-offset:.12em}
</style></head><body><p>Only talking by mail:<br><a href="mailto:me@1hrl.com">me@1hrl.com</a></p></body></html>`);
});

site.route("/", oneIcons);
site.route("/", information);
site.notFound((c) => c.redirect("/", 302));
