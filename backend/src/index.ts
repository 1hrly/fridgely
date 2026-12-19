import { Hono } from "hono";
import { requireAuth } from "./middleware/auth";
import { auth } from "./routes/auth";
import { items } from "./routes/items";
import { me } from "./routes/me";
import { recipes } from "./routes/recipes";
import { replies } from "./routes/replies";
import { scans } from "./routes/scans";
import { webhooks } from "./routes/webhooks";
import { runCheckins } from "./scheduler";
import type { AppEnv } from "./types";

const app = new Hono<AppEnv>();

app.get("/health", (c) => c.json({ ok: true }));
app.route("/auth", auth);
app.route("/webhooks", webhooks);

app.use("/v1/*", requireAuth);
app.route("/v1/me", me);
app.route("/v1/scans", scans);
app.route("/v1/items", items);
app.route("/v1/recipes", recipes);
app.route("/v1/replies", replies);

app.onError((err, c) => {
  console.error(JSON.stringify({ event: "request.error", path: c.req.path, message: err.message }));
  return c.json({ error: "internal_error" }, 500);
});

export default {
  fetch: app.fetch,
  async scheduled(controller, env) {
    const sent = await runCheckins(env, new Date(controller.scheduledTime));
    console.log(JSON.stringify({ event: "checkins.done", sent }));
  },
} satisfies ExportedHandler<Env>;
