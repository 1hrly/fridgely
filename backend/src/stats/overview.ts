import { GUEST_DAILY_LIMIT } from "../lib/limits";
import { ICON_LINKS } from "../routes/icons";
import { type Collected, dayList, overall } from "./data";
import type { Credit } from "./external";
import { runDuration } from "./github";
import page from "./overview.html";

// rahul.1hrl.com: the numbers behind overview.html, which holds the whole design and draws them in the browser.

/** The page's one script, which its Content-Security-Policy allows by hash. */
export const OVERVIEW_SCRIPT = page.match(/<script>[\s\S]*<\/script>/)![0];
/** Geist, the design's typeface, comes from Google Fonts. */
export const OVERVIEW_FONTS = { style: "https://fonts.googleapis.com", font: "https://fonts.gstatic.com" };

const dayOf = (epoch: number) => new Date(epoch * 1000).toISOString().slice(0, 10);

export function overview({ data, credit, domain, guestRequests }: {
  data: Collected; credit: Credit; domain: { registered: number; expires: number }; guestRequests: number;
}) {
  const { now } = data;
  const dates = dayList(), today = dates.at(-1)!;
  const byDay = new Map(dates.map((date) => [date, { date, commits: 0, app: 0, server: 0, passed: 0, failed: 0 }]));
  for (const commit of data.commits) { const day = byDay.get(dayOf(commit.at)); if (day) day.commits++; }
  for (const run of data.runs) {
    const day = byDay.get(dayOf(run.created_at));
    if (!day) continue;
    if (run.workflow === "Backend") day.server++; else day.app++;
    if (run.conclusion === "success") day.passed++; else if (run.conclusion === "failure" || run.conclusion === "timed_out") day.failed++;
  }
  const every = [...byDay.values()], born = dayOf(domain.registered);
  const sum = (key: "passed" | "failed") => every.reduce((total, day) => total + day[key], 0);
  const { operational, degraded, offline, worst, degradedNames } = overall(data.groups);
  const broken = [...worst, ...degradedNames];
  const model = {
    now, today,
    days: every.filter((day) => day.date >= born),
    week: every.slice(-14).map(({ date, app, server }) => ({
      date, app, server,
      job: data.cronDays.find((row) => row.day === date)?.runs ?? 0,
      phones: data.days.find((row) => row.day === date)?.installs ?? 0,
    })),
    builds: { passed: sum("passed"), failed: sum("failed") },
    latest: data.runs.slice(0, 3).map((run) => ({
      title: run.title, app: run.workflow !== "Backend", at: run.created_at, seconds: runDuration(run),
      state: run.status !== "completed" ? "running" : run.conclusion === "success" ? "passed"
        : run.conclusion === "failure" || run.conclusion === "timed_out" ? "failed" : "stopped",
    })),
    site: {
      name: "1hrl.com", registered: domain.registered, expires: domain.expires,
      age: Math.floor((now - domain.registered) / 86400), left: Math.max(0, Math.ceil((domain.expires - now) / 86400)),
    },
    credit, guest: { used: guestRequests, limit: GUEST_DAILY_LIMIT }, phones: data.totals.week,
    health: {
      short: broken.length ? `${broken.length} to check` : "All healthy",
      long: broken.length ? `Check ${broken.join(", ")}` : `All ${operational + degraded + offline} services working`,
    },
  };
  return page.replace("<!--ICONS-->", () => String(ICON_LINKS))
    .replace("<!--DATA-->", () => JSON.stringify(model).replace(/</g, "\\u003c"));
}
