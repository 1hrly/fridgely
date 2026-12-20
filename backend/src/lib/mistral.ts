import type { Context } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types";
import { allowedOutput, guardrails } from "./moderation";

// Cache only validated interpretations. Resolve against the current inventory even on a cache hit.
export async function structuredResponse<T, R extends object>(
  c: Context<AppEnv>, request: object, schema: z.ZodType<T>, resolve: (proposal: T) => R | null,
  options?: { timeoutMs?: number; xai?: false; retry?: (proposal: T) => Promise<Response> | undefined },
): Promise<Response> {
  try {
    const body = JSON.stringify({ ...request, guardrails });
    const cache = options?.timeoutMs !== undefined || options?.retry || c.req.path.startsWith("/guest/") ? null : await caches.open("fridgely-moderated-v1").catch(() => null);
    // Guest scans never use the cache. Avoid a second copy and digest of the JPEG.
    const key = cache ? await cacheKey(c.req.url, c.get("generation") ?? c.get("userId"), body) : null;
    const hit = cache && key ? await cache.match(key).catch(() => undefined) : undefined;
    const cached = hit && schema.safeParse(await hit.json().catch(() => null));
    if (cached?.success) {
      const response = resolve(cached.data);
      return response ? c.json(response) : c.json({ error: "ambiguous_change" }, 422);
    }
    const timeoutMs = options?.timeoutMs ?? 25_000;
    // Photos go to xAI first; any xAI failure falls back to the same request on Mistral.
    const viaXai = options?.xai !== false && usesXai(c, request) ? await xaiVision(c, request, schema, timeoutMs) : null;
    let proposed: T;
    if (viaXai) proposed = viaXai;
    else {
      const res = await fetch("https://api.mistral.ai/v1/chat/completions", {
        method: "POST",
        headers: { Authorization: `Bearer ${c.env.MISTRAL_API_KEY}`, "Content-Type": "application/json" },
        redirect: "manual",
        signal: AbortSignal.timeout(timeoutMs),
        body,
      });
      if (!res.ok) {
        if (res.status === 403) return c.json({ error: "filtered" }, 403);
        console.warn(JSON.stringify({ event: "mistral.error", status: res.status }));
        return c.json({ error: "assistant_unavailable" }, res.status === 429 ? 429 : 502);
      }
      proposed = schema.parse(JSON.parse(completionText(await res.json<Completion>())));
    }
    const retry = options?.retry?.(proposed);
    if (retry) return await retry;
    const response = resolve(proposed);
    if (!response) return c.json({ error: "ambiguous_change" }, 422);
    if (!await allowedOutput(c.env, proposed)) return c.json({ error: "filtered" }, 403);
    if (cache && key) {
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

type Completion = { choices: { message: { content: string | { type: string; text?: string }[] } }[] };

// Reasoning models can return separate thinking and final text blocks.
function completionText(result: Completion) {
  const content = result.choices[0].message.content;
  return typeof content === "string" ? content : content.filter(b => b.type === "text").map(b => b.text).join("");
}

type Part = { type: string; image_url?: string | { url: string } };
type Message = { role: string; content: string | Part[] };

function usesXai(c: Context<AppEnv>, request: object) {
  const { messages } = request as { messages: Message[] };
  return !!c.env.XAI_API_KEY && !!c.env.XAI_VISION_MODEL
    && messages.some(m => Array.isArray(m.content) && m.content.some(p => p.type === "image_url"));
}

// Returns a schema-valid proposal from xAI, or null to fall back to Mistral.
async function xaiVision<T>(c: Context<AppEnv>, request: object, schema: z.ZodType<T>, timeoutMs: number) {
  const { messages, model: _model, prompt_cache_key: _key, reasoning_effort: _effort, ...rest } =
    request as { messages: Message[]; model?: string; prompt_cache_key?: string; reasoning_effort?: string };
  try {
    const res = await fetch("https://api.x.ai/v1/chat/completions", {
      method: "POST",
      headers: { Authorization: `Bearer ${c.env.XAI_API_KEY}`, "Content-Type": "application/json" },
      redirect: "manual",
      // Leave Mistral enough of the budget to answer if xAI stalls.
      signal: AbortSignal.timeout(Math.round(timeoutMs * 0.6)),
      body: JSON.stringify({
        ...rest, model: c.env.XAI_VISION_MODEL,
        messages: messages.map(m => typeof m.content === "string" ? m : {
          ...m, content: m.content.map(p => typeof p.image_url === "string" ? { ...p, image_url: { url: p.image_url, detail: "high" } } : p),
        }),
      }),
    });
    if (!res.ok) {
      console.warn(JSON.stringify({ event: "xai.error", status: res.status }));
      return null;
    }
    return schema.parse(JSON.parse(completionText(await res.json<Completion>())));
  } catch (error) {
    console.warn(JSON.stringify({ event: "xai.error", reason: error instanceof Error ? error.name : "unknown" }));
    return null;
  }
}
