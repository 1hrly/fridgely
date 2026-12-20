import type { Context } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types";
import { allowedOutput, guardrails } from "./moderation";

// Cache only validated interpretations. Resolve against the current inventory even on a cache hit.
export async function structuredResponse<T, R extends object>(
  c: Context<AppEnv>, request: object, schema: z.ZodType<T>, resolve: (proposal: T) => R | null,
  options?: { timeoutMs?: number; retry?: (proposal: T) => Promise<Response> | undefined },
): Promise<Response> {
  try {
    const body = JSON.stringify({ ...request, guardrails });
    const cache = options || c.req.path.startsWith("/guest/") ? null : await caches.open("fridgely-moderated-v1").catch(() => null);
    const key = await cacheKey(c.req.url, c.get("generation") ?? c.get("userId"), body);
    const hit = await cache?.match(key).catch(() => undefined);
    const cached = hit && schema.safeParse(await hit.json().catch(() => null));
    if (cached?.success) {
      const response = resolve(cached.data);
      return response ? c.json(response) : c.json({ error: "ambiguous_change" }, 422);
    }
    const res = await fetch("https://api.mistral.ai/v1/chat/completions", {
      method: "POST",
      headers: { Authorization: `Bearer ${c.env.MISTRAL_API_KEY}`, "Content-Type": "application/json" },
      redirect: "manual",
      signal: AbortSignal.timeout(options?.timeoutMs ?? 25_000),
      body,
    });
    if (!res.ok) {
      if (res.status === 403) return c.json({ error: "filtered" }, 403);
      console.warn(JSON.stringify({ event: "mistral.error", status: res.status }));
      return c.json({ error: "assistant_unavailable" }, res.status === 429 ? 429 : 502);
    }
    const result = await res.json<{ choices: { message: { content: string | { type: string; text?: string }[] } }[] }>();
    const content = result.choices[0].message.content;
    // Reasoning models can return separate thinking and final text blocks.
    const text = typeof content === "string" ? content : content.filter(b => b.type === "text").map(b => b.text).join("");
    const proposed = schema.parse(JSON.parse(text));
    const retry = options?.retry?.(proposed);
    if (retry) return await retry;
    const response = resolve(proposed);
    if (!response) return c.json({ error: "ambiguous_change" }, 422);
    if (!await allowedOutput(c.env, proposed)) return c.json({ error: "filtered" }, 403);
    if (cache) {
      const entry = Response.json(proposed, { headers: { "Cache-Control": "max-age=900" } });
      await cache.put(key, entry).catch(() => console.warn(JSON.stringify({ event: "assistant.cache_write_failed" })));
    }
    return c.json(response);
  } catch (error) {
    console.warn(JSON.stringify({
      event: "mistral.error",
      reason: error instanceof Error ? error.name : "unknown",
      fields: error instanceof z.ZodError ? error.issues.map((issue) => [issue.path, issue.code]) : undefined,
    }));
    return c.json({ error: "invalid_assistant_response" }, 502);
  }
}

async function cacheKey(url: string, userId: string, body: string) {
  const bytes = new TextEncoder().encode(`${JSON.stringify(userId)}:${body}`);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  const id = Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
  return new URL(`/internal/assistant/${id}`, url);
}
