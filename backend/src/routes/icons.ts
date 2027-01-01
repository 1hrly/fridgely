import { Hono } from "hono";
import { raw } from "hono/html";
import { ICONS, ONE_ICONS } from "../lib/icon-data";
import type { AppEnv } from "../types";

/** Serves one icon set at the shared paths, so every page's ICON_LINKS picks up its host's icon. */
function serve(set: Record<string, string>) {
  const routes = new Hono<AppEnv>();
  const bytes = new Map(Object.entries(set).map(([name, data]) => [name, Uint8Array.from(atob(data), (c) => c.charCodeAt(0))]));
  const send = (name: string) => () => new Response(bytes.get(name)!, {
    headers: { "Content-Type": "image/png", "Cache-Control": "public, max-age=604800" },
  });
  for (const name of bytes.keys()) routes.get(`/${name}`, send(name));
  // Browsers and iOS also ask for these by habit, whatever the page links.
  routes.get("/favicon.ico", send("icon-32.png"));
  routes.get("/apple-touch-icon-precomposed.png", send("apple-touch-icon.png"));
  return routes;
}

// The app icon, the rendered 3D Sprig, as tab icon, home-screen icon and the panel's header mark on the API host
// (owner's request, 2026-12-21). Regenerate with `node scripts/icons.mjs` when the app icon changes.
export const icons = serve(ICONS);
/** 1hrl.com and stats.1hrl.com show a plain "1" (owner's requests, 2026-12-27 and 2027-01-01). */
export const oneIcons = serve(ONE_ICONS);

/** The <head> links for the icons above. Browsers keep icons for a week, so raise `v` whenever an icon changes. */
export const ICON_LINKS = raw(`<link rel="icon" type="image/png" sizes="32x32" href="/icon-32.png?v=2">`
  + `<link rel="icon" type="image/png" sizes="64x64" href="/icon-64.png?v=2">`
  + `<link rel="apple-touch-icon" href="/apple-touch-icon.png?v=2">`);
/** stats.1hrl.com switched from the Sprig icon to the same "1", so its pages use a new cache-busting version. */
export const STATS_ICON_LINKS = raw(`<link rel="icon" type="image/png" sizes="32x32" href="/icon-32.png?v=3">`
  + `<link rel="icon" type="image/png" sizes="64x64" href="/icon-64.png?v=3">`
  + `<link rel="apple-touch-icon" href="/apple-touch-icon.png?v=3">`);
