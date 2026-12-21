import { Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import { html } from "hono/html";
import { z } from "zod";
import { fromThisSite } from "../lib/origin";
import type { AppEnv } from "../types";
import { ICON_LINKS } from "./icons";

export const reports = new Hono<AppEnv>();
export const information = new Hono<AppEnv>();

const report = z.strictObject({
  kind: z.enum(["recipe", "answer", "scan", "plate"]),
  content: z.string().trim().min(1).max(12000),
});

reports.post("/", bodyLimit({ maxSize: 64_000, onError: (c) => c.json({ error: "too_large" }, 413) }), async (c) => {
  const result = report.safeParse(await c.req.json().catch(() => null));
  if (!result.success) return c.json({ error: "invalid_input" }, 400);
  const user = c.get("userId");
  if (!(await c.env.INBOX_LIMIT.limit({ key: user })).success) return c.json({ error: "rate_limited" }, 429);
  await c.env.DB.prepare("INSERT INTO review_inbox (id, kind, reporter, content) VALUES (?, ?, ?, ?)")
    .bind(crypto.randomUUID(), result.data.kind, user, result.data.content).run();
  c.header("Cache-Control", "no-store");
  return c.json({ ok: true }, 201);
});

const page = (title: string, body: ReturnType<typeof html>) => html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="same-origin"><title>${title} | Fridgely</title>${ICON_LINKS}
<style>
body{margin:0;color:#241f39;background:linear-gradient(#d8eaff,#fffcf7 26rem) no-repeat;
font:1.05rem/1.6 "Avenir Next","Trebuchet MS",sans-serif}
main{max-width:40rem;margin:auto;padding:clamp(1.25rem,5vw,4rem)}
h1,h2{line-height:1.2;letter-spacing:-.04em} h1{font-size:clamp(2rem,7vw,3.5rem)}
nav{display:flex;gap:1rem;flex-wrap:wrap} strong{margin-right:auto}
a{color:#5226b4;text-underline-offset:.2em}
input,textarea,button{box-sizing:border-box;font:inherit;border-radius:1rem;padding:.7rem 1rem}
input,textarea{display:block;width:100%;margin:.4rem 0 1.25rem;border:1px solid #897ba8}
button{color:inherit;background:#ffd04a;border:0;cursor:pointer}
</style></head><body><main><nav><strong>Fridgely</strong><a href="/privacy">Privacy Policy</a>
<a href="/support">Contact Support</a></nav><h1>${title}</h1>${body}</main></body></html>`;

information.get("/privacy", (c) => c.html(page("Privacy Policy", html`
  <p>Fridgely helps you manage groceries and plan meals. You can do this manually without an account.
  We don't sell your data, serve ads or track you across apps.</p>
  <h2>On your iPhone</h2>
  <p>Your profile, fridge, saved recipes, preferences, activity and meal diary (including optional plate thumbnails)
  are stored locally. Reminders are local. Store check reads labels on the device. Optional voice commands
  use on-device recognition. Workouts read with Apple Health permission reorder meal ideas locally.
  Widgets use a small shared snapshot. Lock Screen activities may show cooking or shopping details.</p>
  <h2>Optional AI processing</h2>
  <p>With your permission, our Cloudflare service sends requests to <a href="https://legal.mistral.ai/terms/privacy-policy">Mistral AI</a>
  for inference and safety moderation. Optional setup reactions use a separate permission for that tour.
  We request fresh lines for groups of possible choices. Your answers stay on your phone during setup.
  Other AI requests can include the local date. For fridge scans, we send your chosen compressed photo
  to identify groceries and visible dates. Our service compares results with your list without sending the list to Mistral
  for this scan. For plate scans, we also send eligible stock to match portions. Nutrition is calculated from catalog data.</p>
  <p>Chat uses your message, up to six earlier exchanges in the open chat, and groceries (names, quantities, units, categories and dates).
  It uses your first name, age and gender if provided, check-in time and reminder preferences to personalize replies.
  Chat and recipes use servings, goals, dietary preferences, exclusions such as allergies, equipment, pantry, cooking preferences,
  usual amounts and ingredient priorities. Recipes can also use weather conditions. We don't send your Apple ID, workout data, city,
  trip dates or raw activity log to Mistral. Don't include unrelated personal information in photos or messages.</p>
  <p>We don't archive scan photos. Our service caches checked AI results for up to 15 minutes, not the raw photos or prompts.
  Mistral may retain requests and responses for abuse monitoring under its service terms.
  Use Profile &gt; Turn off AI processing to stop future sharing. This doesn't recall data already processed.</p>
  <h2>Other services you choose</h2>
  <p>Optional inventory sync stores grocery names, quantities, storage zones, dates and the stock change history
  in Cloudflare D1 until you delete your account. It does not upload photos, local reservations or the meal diary.
  Signing in for AI or Shared kitchen does not enable inventory sync.</p>
  <p>For weather, your entered city and its approximate coordinates go to <a href="https://open-meteo.com/en/terms">Open-Meteo</a>.
  Clear the city in My kitchen to stop. Apple handles Sign in with Apple. We use an app-specific Apple identifier for authentication
  and store a session reference for up to seven days after sign-in. Cloudflare handles network requests and operational logs.</p>
  <p>In Shared kitchen, members can see your nickname, shopping status, shared grocery labels and claims. We keep
  membership and posts until you remove them, leave or delete your account. Blocks persist until account deletion.
  No household photos are shared.</p>
  <h2>App health</h2>
  <p>To find and fix crashes, the app sends Apple's crash, hang and performance reports (MetricKit) and counts once a day
  that it was opened. These include a random install ID created by the app, the app and iOS versions and the device model.
  They are not linked to your account and contain no groceries, photos or messages. We delete them after 90 days.</p>
  <p>We also use Sentry to diagnose crashes, errors and slow operations in the app and its online services.
  Diagnostics can include stack traces, app and device versions, diagnostic identifiers, timing and technical logs.
  We do not enable screen recording or send chat transcripts, photos or grocery lists to Sentry.</p>
  <h2>Reports, support and deletion</h2>
  <p>We use reports, the reported content and associated account identifiers to investigate safety concerns.
  Support uses the email and message you submit to respond. We clear inbox records after 30 days.
  To remove an earlier support request, contact us using the same email address.</p>
  <p>Profile &gt; Account &gt; Delete Account removes your account, household contributions, linked reports and server records.
  Profile &gt; Delete Profile removes local records on this phone, not your cloud account. Manage camera, microphone,
  speech and notification permissions in iOS Settings and workout access in Health.</p>
  <p><a href="/support">Contact Fridgely about privacy, support or safety</a></p>`)));

information.get("/support", (c) => c.html(page("Contact Support", html`
  <p>Reach the Fridgely team about a problem, unsafe content or a privacy request.
  Please don't include passwords, medical details or private photos.</p>
  <form method="post" action="/support">
    <label>Reply email<input type="email" name="email" required maxlength="254" autocomplete="email"></label>
    <label>What happened?<textarea name="message" required maxlength="2000" rows="6"></textarea></label>
    <p>We use these details to respond to your request and remove them after 30 days.</p>
    <button type="submit">Send to Fridgely</button>
  </form>`)));

information.post("/support", bodyLimit({ maxSize: 28000 }), async (c) => {
  if (!fromThisSite(c)) return c.text("Invalid origin", 403);
  const limited = await c.env.INBOX_LIMIT.limit({ key: `support:${c.req.header("CF-Connecting-IP") ?? "local"}` });
  if (!limited.success) return c.text("Too many requests. Please try again in a minute.", 429);
  const input = z.strictObject({ email: z.email().max(254), message: z.string().trim().min(1).max(2000) })
    .safeParse(await c.req.parseBody().catch(() => null));
  if (!input.success) return c.html(page("Check your message", html`<p>Enter a valid email and message. <a href="/support">Try again</a></p>`), 400);
  await c.env.DB.prepare("INSERT INTO review_inbox (id, kind, content, reply_to) VALUES (?, 'support', ?, ?)")
    .bind(crypto.randomUUID(), input.data.message, input.data.email).run();
  return c.html(page("Message received", html`<p>Thank you. Your message is in the Fridgely support inbox.</p>`), 201);
});
