import { bodyLimit } from "hono/body-limit";
import { collect } from "../stats/data";
import { jobPlans, loadGithub, recordEvent, stepEstimates, verifySignature, workflowStats } from "../stats/github";
import { PANEL_SCRIPTS, dashboard, liveSection } from "../stats/view";
import { envOf, lockedPanel, requireSignIn, signedIn } from "../lib/panel";
import { scriptCsp } from "../lib/security";

// stats.1hrl.com: private control panel. Password is the STATS_PASSWORD Worker secret.
export const stats = lockedPanel();
let panelCsp: Promise<string> | undefined;

// GitHub repository webhook: workflow_run, workflow_job and push events. Signed with GITHUB_WEBHOOK_SECRET.
stats.post("/hooks/github", bodyLimit({ maxSize: 2_000_000, onError: (c) => c.json({ error: "too_large" }, 413) }), async (c) => {
  const secret = envOf(c).GITHUB_WEBHOOK_SECRET;
  if (!secret) return c.json({ error: "not_configured" }, 503);
  const body = await c.req.text();
  if (!(await verifySignature(secret, body, c.req.header("X-Hub-Signature-256")))) return c.json({ error: "bad_signature" }, 401);
  const event = c.req.header("X-GitHub-Event") ?? "";
  if (event === "ping") return c.json({ ok: true });
  let payload: Record<string, unknown>;
  try { payload = JSON.parse(body); } catch { return c.json({ error: "invalid_json" }, 400); }
  const stored = await recordEvent(c.env.DB, event, payload);
  return c.json({ ok: true, stored });
});

stats.get("/", async (c) => {
  const refused = await requireSignIn(c);
  if (refused) return refused;
  c.header("Content-Security-Policy", await (panelCsp ??= scriptCsp(PANEL_SCRIPTS, "'self' https://api.github.com")));
  return c.html(dashboard(await collect(envOf(c))));
});

// Polled every 10 s by the panel: the live builds block and which runs are in progress.
stats.get("/live", async (c) => {
  if (!envOf(c).STATS_PASSWORD || !(await signedIn(c))) return c.json({ error: "unauthorized" }, 401);
  const { runs } = await loadGithub(c.env.DB, 30);
  const data = { runs, workflows: workflowStats(runs), jobPlans: jobPlans(runs), stepPlans: stepEstimates(runs), now: Math.floor(Date.now() / 1000) };
  return c.json({
    running: runs.filter((run) => run.status !== "completed").map((run) => run.id).join(","),
    html: String(await liveSection(data)),
  });
});

stats.notFound((c) => c.text("Not found", 404));
