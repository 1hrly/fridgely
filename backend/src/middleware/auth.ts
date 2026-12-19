import { createMiddleware } from "hono/factory";
import { verify } from "hono/jwt";
import type { AppEnv } from "../types";

export const requireAuth = createMiddleware<AppEnv>(async (c, next) => {
  const token = c.req.header("Authorization")?.match(/^Bearer (.+)$/)?.[1];
  if (!token) return c.json({ error: "unauthorized" }, 401);
  let inventory = false;
  try {
    const payload = await verify(token, c.env.JWT_SECRET, "HS256");
    if (typeof payload.sub !== "string") throw new Error("missing sub");
    const deleting = c.req.method === "DELETE" && c.req.path === "/v1/me";
    inventory = payload.scope === "inventory";
    if ((payload.scope === "delete") !== deleting ||
        (inventory && !["/v1/events", "/v1/events/batch", "/v1/items", "/v1/recipes"].includes(c.req.path)) ||
        (payload.scope === "household") !== (c.req.path === "/v1/household") ||
        (payload.scope === "assistant" && !["/v1/assistant", "/v1/scans", "/v1/recipes/optimize", "/v1/reports"].includes(c.req.path)) ||
        (c.req.path === "/v1/reports" && payload.scope !== "assistant")) return c.json({ error: "forbidden" }, 403);
    if (payload.scope !== undefined) {
      if (!["assistant", "household", "delete", "inventory"].includes(String(payload.scope)) || typeof payload.generation !== "string") {
        return c.json({ error: "unauthorized" }, 401);
      }
      c.set("generation", payload.generation);
    }
    c.set("userId", payload.sub);
  } catch {
    return c.json({ error: "unauthorized" }, 401);
  }
  const generation = c.get("generation");
  if (generation !== undefined && !await c.env.DB.prepare(
    "SELECT 1 FROM apple_sessions WHERE subject = ? AND generation = ? AND expires > unixepoch()",
  ).bind(c.get("userId"), generation).first()) return c.json({ error: "unauthorized" }, 401);
  if (inventory) {
    const user = await c.env.DB.prepare("SELECT id FROM users WHERE apple_sub = ?").bind(c.get("userId")).first<{ id: string }>();
    if (!user) return c.json({ error: "unauthorized" }, 401);
    c.set("userId", user.id);
  }
  await next();
});
