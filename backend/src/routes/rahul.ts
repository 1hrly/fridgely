import * as Sentry from "@sentry/cloudflare";
import { Hono } from "hono";
import { html } from "hono/html";
import type { AppEnv } from "../types";
import { ICON_LINKS, icons } from "./icons";

// rahul.1hrl.com: only a welcome (owner's request, 2027-01-01). Public, so never add private data here.
export const rahul = new Hono<AppEnv>();
rahul.use(Sentry.honoMiddleware(rahul));
rahul.route("/", icons);
rahul.get("/", (c) => c.html(html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>Welcome RAHUL</title>${ICON_LINKS}
<style>
html,body{height:100%}
body{margin:0;display:grid;place-items:center;background:#fdfdfc;color:#171717;-webkit-font-smoothing:antialiased;
font-family:ui-rounded,"SF Pro Rounded",-apple-system,BlinkMacSystemFont,system-ui,"Segoe UI",Roboto,sans-serif}
@media(prefers-color-scheme:dark){body{background:#121110;color:#fafafa}}
h1{margin:0;padding:24px;font-size:clamp(32px,7vw,72px);line-height:1.15;font-weight:600;text-align:center;text-wrap:balance}
</style></head><body><h1>Welcome RAHUL</h1></body></html>`));
rahul.notFound((c) => c.redirect("/", 302));
