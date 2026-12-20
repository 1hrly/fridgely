import { Hono } from "hono";
import { requireAuth } from "./middleware/auth";
import { assistant } from "./routes/assistant";
import { auth } from "./routes/auth";
import { events } from "./routes/events";
import { guest } from "./routes/guest";
import { household } from "./routes/household";
import { items } from "./routes/items";
import { me } from "./routes/me";
import { recipes } from "./routes/recipes";
import { replies } from "./routes/replies";
import { information, reports } from "./routes/review";
import { webhooks } from "./routes/webhooks";
import { shelfLife } from "./routes/shelfLife";
import { runCheckins } from "./scheduler";
import type { AppEnv } from "./types";

const app = new Hono<AppEnv>();

app.get("/health", (c) => c.json({ ok: true }));
app.route("/", information);
app.route("/", shelfLife);
app.route("/auth", auth);
app.route("/guest", guest);
app.route("/webhooks", webhooks);

app.use("/v1/*", requireAuth);
app.route("/v1/me", me);
app.route("/v1/reports", reports);
app.route("/v1", assistant);
app.route("/v1/household", household);
app.route("/v1/items", items);
app.route("/v1/events", events);
app.route("/v1/recipes", recipes);
app.route("/v1/replies", replies);

app.onError((err, c) => {
  console.error(JSON.stringify({ event: "request.error", path: c.req.path, message: err.message }));
  return c.json({ error: "internal_error" }, 500);
});

export default {
  fetch: app.fetch,
  async scheduled(controller, env) {
    await env.DB.batch([
      env.DB.prepare("DELETE FROM apple_sessions WHERE expires <= unixepoch()"),
      env.DB.prepare("DELETE FROM review_inbox WHERE created_at <= unixepoch() - 30 * 86400"),
      env.DB.prepare("DELETE FROM household_entries WHERE expires <= unixepoch()"),
    ]);
    const sent = await runCheckins(env, new Date(controller.scheduledTime));
    console.log(JSON.stringify({ event: "checkins.done", sent }));
  },
} satisfies ExportedHandler<Env>;
