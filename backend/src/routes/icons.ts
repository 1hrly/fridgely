import { Hono } from "hono";
import { raw } from "hono/html";
import { ICONS } from "../lib/icon-data";
import type { AppEnv } from "../types";

// The app icon, the rendered 3D Sprig, as tab icon, home-screen icon and the panel's header mark on every host
// (owner's request, 2026-12-21). Regenerate the sizes with `node scripts/icons.mjs` when the app icon changes.
export const icons = new Hono<AppEnv>();

const bytes = new Map(Object.entries(ICONS).map(([name, data]) => [name, Uint8Array.from(atob(data), (c) => c.charCodeAt(0))]));
const send = (name: string) => () => new Response(bytes.get(name)!, {
  headers: { "Content-Type": "image/png", "Cache-Control": "public, max-age=604800" },
});
for (const name of bytes.keys()) icons.get(`/${name}`, send(name));
// Browsers and iOS also ask for these by habit, whatever the page links.
icons.get("/favicon.ico", send("icon-32.png"));
icons.get("/apple-touch-icon-precomposed.png", send("apple-touch-icon.png"));

/** The <head> links for the icons above. */
export const ICON_LINKS = raw(`<link rel="icon" type="image/png" sizes="32x32" href="/icon-32.png">`
  + `<link rel="icon" type="image/png" sizes="64x64" href="/icon-64.png">`
  + `<link rel="apple-touch-icon" href="/apple-touch-icon.png">`);
