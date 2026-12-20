import type { Context } from "hono";

/**
 * True when a form post comes from this site. Browsers send Sec-Fetch-Site, which is
 * checked first: a page with a no-referrer policy makes Chrome send "Origin: null"
 * even for its own forms. Older browsers fall back to comparing Origin.
 */
export function fromThisSite(c: Context) {
  const site = c.req.header("Sec-Fetch-Site");
  if (site) return site === "same-origin";
  const origin = c.req.header("Origin");
  return !origin || origin === new URL(c.req.url).origin;
}
