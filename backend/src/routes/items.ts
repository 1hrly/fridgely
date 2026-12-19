import { Hono } from "hono";
import { type AppEnv, notImplemented } from "../types";

export const items = new Hono<AppEnv>();

items.get("/", async (c) => {
  const { results } = await c.env.DB.prepare(
    "SELECT id, name, category, quantity, unit, expires_at, status, created_at, updated_at FROM fridge_items WHERE user_id = ? AND status = 'active' ORDER BY expires_at IS NULL, expires_at",
  )
    .bind(c.get("userId"))
    .all();
  return c.json({ items: results });
});

items.post("/", () => notImplemented("items.create"));
items.patch("/:id", () => notImplemented("items.update"));
items.delete("/:id", () => notImplemented("items.delete"));
items.post("/:id/logs", () => notImplemented("items.log"));
