import { Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import { sign, verifyWithJwks } from "hono/jwt";
import type { AppEnv } from "../types";

export const auth = new Hono<AppEnv>();

export async function issueSession(env: Env, sub: string, scope: "assistant" | "household" | "delete" | "inventory") {
  const exp = Math.floor(Date.now() / 1000) + (scope === "delete" ? 300 : 7 * 86400);
  const session = await env.DB.prepare(`INSERT INTO apple_sessions(subject, generation, expires) VALUES (?, ?, ?)
    ON CONFLICT(subject) DO UPDATE SET expires = MAX(expires, excluded.expires) RETURNING generation`)
    .bind(sub, crypto.randomUUID(), exp).first<{ generation: string }>();
  if (!session) throw new Error("Session unavailable");
  return sign({ sub, scope, exp, generation: session.generation }, env.JWT_SECRET, "HS256");
}

// The free-profile build lacks Sign in with Apple. Disabled unless explicitly configured.
auth.post("/preview", bodyLimit({ maxSize: 512, onError: (c) => c.json({ error: "too_large" }, 413) }), async (c) => {
  const expected = c.env.PREVIEW_ACCESS_CODE;
  const valid = /^[a-f0-9]{64}$/;
  if (!expected || !valid.test(expected)) return c.json({ error: "preview_disabled" }, 404);
  const body = await c.req.json<{ code?: string }>().catch(() => null);
  const encoder = new TextEncoder();
  if (typeof body?.code !== "string" || !valid.test(body.code) ||
      !crypto.subtle.timingSafeEqual(encoder.encode(body.code), encoder.encode(expected))) {
    return c.json({ error: "unauthorized" }, 401);
  }
  c.header("Cache-Control", "no-store");
  return c.json({ token: await issueSession(c.env, "preview:owner", "assistant") });
});

// The assistant does not need a cloud copy of the user's profile or inventory.
auth.post("/apple", bodyLimit({ maxSize: 8192, onError: (c) => c.json({ error: "too_large" }, 413) }), async (c) => {
  const body = await c.req.json<{ identity_token?: string; scope?: string; terms?: number }>().catch(() => null);
  if (typeof body?.identity_token !== "string") return c.json({ error: "invalid_input" }, 400);
  if (body.scope === "household" && body.terms !== 1) return c.json({ error: "terms_required" }, 403);
  const apple = await verifyWithJwks(body.identity_token, {
    jwks_uri: "https://appleid.apple.com/auth/keys",
    allowedAlgorithms: ["RS256"],
    verification: { iss: "https://appleid.apple.com", aud: "com.fridgely.app" },
  }, { signal: AbortSignal.timeout(5000) }).catch(() => null);
  if (!apple?.exp || typeof apple.sub !== "string" || !apple.sub) return c.json({ error: "unauthorized" }, 401);
  const scope = body.scope === "household" || body.scope === "delete" || body.scope === "inventory" ? body.scope : "assistant";
  if (scope === "inventory") {
    await c.env.DB.prepare("INSERT INTO users(id, apple_sub) VALUES (?, ?) ON CONFLICT(apple_sub) DO NOTHING")
      .bind(crypto.randomUUID(), apple.sub).run();
  }
  if (scope === "delete" && (typeof apple.iat !== "number" || apple.iat < Date.now() / 1000 - 300)) {
    return c.json({ error: "reauthenticate" }, 401);
  }
  const token = await issueSession(c.env, apple.sub, scope);
  c.header("Cache-Control", "no-store");
  return c.json({ token });
});
