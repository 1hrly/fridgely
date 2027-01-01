import type { Context } from "hono";

/** For pages without scripts, which is every page except the signed-in panel. */
export const STRICT_CSP = "default-src 'none'; style-src 'unsafe-inline'; img-src 'self' data:; form-action 'self'; base-uri 'none'; frame-ancestors 'none'";

/** Only Cloudflare's edge adds CF-Ray, so local development over http is left alone. */
export function redirectToHttps(request: Request) {
  const url = new URL(request.url);
  if (url.protocol !== "http:" || !request.headers.has("CF-Ray")) return null;
  url.protocol = "https:";
  return new Response(null, { status: 308, headers: { Location: url.toString() } });
}

/** Headers every host sends. A route may set its own Content-Security-Policy. */
export function secured(response: Response) {
  const out = new Response(response.body, response);
  out.headers.set("Strict-Transport-Security", "max-age=31536000");
  out.headers.set("X-Content-Type-Options", "nosniff");
  if (!out.headers.has("Referrer-Policy")) out.headers.set("Referrer-Policy", "same-origin");
  if (!out.headers.has("Content-Security-Policy")) out.headers.set("Content-Security-Policy", STRICT_CSP);
  return out;
}

/** Allows exactly the given inline scripts (each a full <script> element) and nothing injected beside them. */
export async function scriptCsp(scripts: string[], connect: string) {
  const hashes = await Promise.all(scripts.map(async (script) => {
    const code = script.replace(/^<script>/, "").replace(/<\/script>$/, "");
    const hash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(code));
    return `'sha256-${btoa(String.fromCharCode(...new Uint8Array(hash)))}'`;
  }));
  return `${STRICT_CSP}; script-src ${hashes.join(" ")}; connect-src ${connect}`;
}

/** Who to count for rate limits. One IPv6 customer owns a whole /64, so its addresses share a count. */
export function caller(c: Context) {
  const ip = c.req.header("CF-Connecting-IP") ?? "local";
  if (!ip.includes(":") || ip.includes(".")) return ip;
  const [head, tail] = ip.split("::");
  const left = head ? head.split(":") : [], right = tail ? tail.split(":") : [];
  const groups = tail === undefined ? left : [...left, ...Array(Math.max(0, 8 - left.length - right.length)).fill("0"), ...right];
  return groups.slice(0, 4).map((group) => parseInt(group, 16).toString(16)).join(":") + "::/64";
}
