import { env, exports } from "cloudflare:workers";
import { describe, expect, it, vi } from "vitest";
import { app } from "../src/index";

const install = "6f1c3c1e-8f7a-4b8e-9a51-1d6d2f0f6a11";
const device = { install_id: install, app_version: "1.0 (42)", os_version: "iOS 26.2", device: "iPhone16,1" };
const post = (path: string, body: unknown) => exports.default.fetch("https://api.example/telemetry/" + path, {
  method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
});
const stats = (path: string, init?: RequestInit) => exports.default.fetch("https://stats.1hrl.com" + path, { redirect: "manual", ...init });
const withPassword = { ...env, STATS_PASSWORD: "correct horse" };

describe("telemetry", () => {
  it("counts one launch per install per day", async () => {
    expect((await post("launch", device)).status).toBe(200);
    expect((await post("launch", { ...device, app_version: "1.1 (43)" })).status).toBe(200);
    const rows = await env.DB.prepare("SELECT app_version FROM app_launches WHERE install_id = ?").bind(install).all();
    expect(rows.results).toEqual([{ app_version: "1.1 (43)" }]);
  });

  it("rejects malformed reports and extra fields", async () => {
    expect((await post("launch", { ...device, install_id: "me" })).status).toBe(400);
    expect((await post("launch", { ...device, email: "a@b.c" })).status).toBe(400);
    expect((await post("diagnostics", { ...device, diagnostics: [] })).status).toBe(400);
  });

  it("stores MetricKit diagnostics", async () => {
    const response = await post("diagnostics", { ...device, diagnostics: [
      { kind: "crash", signature: "EXC_BREAKPOINT · Fridgely ScanView.body", detail: "{}", occurred_at: 1_800_000_000 },
      { kind: "hang", signature: "Hang 2.1 s · Fridgely InventoryView", detail: "{}", occurred_at: 1_800_000_000 },
    ] });
    expect(response.status).toBe(201);
    const count = await env.DB.prepare("SELECT count(*) AS n FROM app_diagnostics").first<{ n: number }>();
    expect(count?.n).toBe(2);
  });
});

describe("stats.1hrl.com", () => {
  it("stays locked without a configured password", async () => {
    const response = await stats("/");
    expect(response.status).toBe(503);
    expect(await response.text()).toContain("STATS_PASSWORD");
  });

  it("requires sign-in and shows health once signed in", async () => {
    const { stats: statsApp } = await import("../src/routes/stats");
    const run = (path: string, init?: RequestInit) => statsApp.request("https://stats.1hrl.com" + path, init, withPassword);
    expect((await run("/")).headers.get("Location")).toBe("/login");
    const signIn = await (await run("/login")).text();
    expect(signIn).toContain('<label for="password">Enter password</label>');
    expect(signIn).not.toMatch(/fridgely|sprig"/i); // public, so it never names the app
    expect(signIn).toContain('<link rel="apple-touch-icon" href="/apple-touch-icon.png?v=3">');
    expect(signIn).toContain('autocapitalize="none" autocorrect="off" spellcheck="false"');
    expect(signIn).toContain('<button class="go" type="submit"');
    expect(signIn).not.toContain('class="err"');

    const login = (password: string) => run("/login", {
      method: "POST", body: new URLSearchParams({ password }), headers: { "Content-Type": "application/x-www-form-urlencoded" },
    });
    const wrong = await login("nope");
    expect(wrong.headers.get("Location")).toBe("/login?failed");
    expect(wrong.headers.get("Set-Cookie")).toBeNull();

    expect(await (await run("/login?failed")).text()).toContain('<p class="err" id="problem" role="alert">Wrong password</p>');

    const right = await login("correct horse");
    const cookie = right.headers.get("Set-Cookie") ?? "";
    expect(cookie).toContain("HttpOnly");
    expect(cookie).toContain("Secure");
    // Lax, because Safari on iPhone didn't send a Strict cookie back and phones looped on the sign-in page.
    expect(cookie).toContain("SameSite=Lax");
    expect(right.headers.get("Location")).toBe("/?signedin");
    // A phone keyboard's stray space or another Unicode form of the same text still matches.
    expect((await login(" correct horse ")).headers.get("Location")).toBe("/?signedin");
    expect((await login("correct horse".normalize("NFD"))).headers.get("Location")).toBe("/?signedin");
    // Coming back from a correct password without the cookie means the browser refused it, and the page says so.
    expect((await run("/?signedin")).headers.get("Location")).toBe("/login?nocookie");
    expect(await (await run("/login?nocookie")).text()).toContain("keep the sign-in. Allow cookies for this site");

    const page = await run("/", { headers: { Cookie: cookie.split(";")[0] } });
    expect(page.status).toBe(200);
    expect(page.headers.get("Cache-Control")).toBe("no-store");
    const body = await page.text();
    expect(body).toContain("Crash-free installs");
    expect(body).toContain("EXC_BREAKPOINT");

    // Day bars: a repeating pattern paints the common state, and only the days that differ get their own rect.
    const bars = body.match(/<svg class="tl"[\s\S]*?<\/svg>/g) ?? [];
    expect(bars.length).toBeGreaterThan(0);
    for (const bar of bars) {
      expect(bar).toContain('patternUnits="userSpaceOnUse"');
      expect((bar.match(/<rect /g) ?? []).length).toBeLessThan(90);
    }

    // Every status track carries its own numbers beside its bar; one shared key explains the colors.
    const tracks = body.match(/<div class="svc">[\s\S]*?<svg class="tl"/g) ?? [];
    expect(tracks.length).toBe(bars.length);
    for (const track of tracks) expect(track).toMatch(/<dl class="facts"><div><dt>/);
    expect(body.match(/Healthy/g)?.length).toBe(1);
    expect(body).toContain("<dt>Errors (24h)</dt>");
    expect(body).toContain("<dt>Crash-free (7d)</dt>");
    // Without a Cloudflare token, the rows and the section that need it are left out.
    expect(body).not.toContain('id="traffic"');
    expect(body).not.toContain("<h3 title=\"Worker deploys per day\">");

    // Sprig plays from the app's own Lottie file, and the 3D app icon is the header mark.
    expect(body).toMatch(/<canvas class="sprig"[^>]*data-lottie="lottie-(allClear|uncertain|repair|thinking)"/);
    expect(body).toContain('"nm":"Fridgely / ');
    expect(body).toContain('<img class="appicon" src="data:image/png;base64,');

    // SF Pro Rounded comes from the system font stack; no web font is downloaded.
    expect(body).toContain('--sans:ui-rounded,"SF Pro Rounded",-apple-system,BlinkMacSystemFont');
    expect(body).not.toContain("@font-face");
    expect((await stats("/fonts/1/geist.woff2")).status).toBe(404);
  });

  it("counts the hourly job's due runs only from the first one recorded", async () => {
    const { stats: statsApp } = await import("../src/routes/stats");
    const run = (path: string, init?: RequestInit) => statsApp.request("https://stats.1hrl.com" + path, init, withPassword);
    // Logging starts mid-day: one run this hour is all that was due, not one for every hour since midnight.
    await env.DB.prepare("INSERT INTO cron_runs (at, ok) VALUES (?, 1)").bind(Math.floor(Date.now() / 3_600_000) * 3600 + 5).run();
    const login = await run("/login", {
      method: "POST", body: new URLSearchParams({ password: "correct horse" }), headers: { "Content-Type": "application/x-www-form-urlencoded" },
    });
    const body = await (await run("/", { headers: { Cookie: (login.headers.get("Set-Cookie") ?? "").split(";")[0] } })).text();
    expect(body).toContain("<dt>Runs today</dt><dd class=\"\">1 of 1</dd>");
    expect(body).toMatch(/1 run(&quot;|")/);
    expect(body).not.toMatch(/\d+ missing/);
  });

  it("accepts sign-in from its own page and rejects other sites", async () => {
    const { stats: statsApp } = await import("../src/routes/stats");
    const login = (headers: Record<string, string>) => statsApp.request("https://stats.1hrl.com/login", {
      method: "POST", body: new URLSearchParams({ password: "correct horse" }),
      headers: { "Content-Type": "application/x-www-form-urlencoded", ...headers },
    }, { ...env, STATS_PASSWORD: "correct horse" });
    // Chrome sends "Origin: null" for a form on a page that limits referrers.
    expect((await login({ Origin: "null", "Sec-Fetch-Site": "same-origin" })).status).toBe(303);
    const refused = await login({ Origin: "https://evil.example", "Sec-Fetch-Site": "cross-site" });
    expect(refused.status).toBe(403);
    expect(refused.headers.get("Set-Cookie")).toBeNull();
    expect(await refused.text()).toContain("Sign-in was blocked");
    expect((await login({ Origin: "https://evil.example" })).status).toBe(403);
  });

  it("does not accept a stats cookie as an API token", async () => {
    const { sign } = await import("hono/jwt");
    const token = await sign({ sub: "u1", scope: "stats" }, env.JWT_SECRET + ":stats", "HS256");
    const response = await exports.default.fetch("https://api.example/v1/items", { headers: { Authorization: "Bearer " + token } });
    expect(response.status).toBe(401);
  });

  it("records unhandled API errors", async () => {
    // A database that fails only the support insert makes the route throw.
    const DB = new Proxy(env.DB, { get: (db, key) => key === "prepare"
      ? (sql: string) => { if (sql.includes("review_inbox")) throw new Error("kaboom"); return db.prepare(sql); }
      : Reflect.get(db, key).bind?.(db) ?? Reflect.get(db, key) });
    const response = await app.request("https://api.example/support", {
      method: "POST", body: new URLSearchParams({ email: "a@example.com", message: "hi" }),
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
    }, { ...env, DB });
    expect(response.status).toBe(500);
    await new Promise((resolve) => setTimeout(resolve, 20));
    const row = await env.DB.prepare("SELECT path, message FROM api_errors").first();
    expect(row).toEqual({ path: "/support", message: "kaboom" });
  });
});

describe("1hrl.com", () => {
  it("serves the homepage and privacy policy, and redirects www", async () => {
    const home = await exports.default.fetch("https://1hrl.com/");
    const homeHtml = await home.text();
    expect(homeHtml).toContain('<a href="mailto:me@1hrl.com">me@1hrl.com</a>');
    expect(homeHtml).toContain('<link rel="icon" type="image/png" sizes="32x32" href="/icon-32.png?v=3">');
    const privacy = await exports.default.fetch("https://1hrl.com/privacy");
    expect(privacy.status).toBe(200);
    expect(await privacy.text()).toContain('href="/apple-touch-icon.png?v=3"');
    const www = await exports.default.fetch("https://www.1hrl.com/privacy", { redirect: "manual" });
    expect(www.headers.get("Location")).toBe("https://1hrl.com/privacy");
  });
});

describe("app icon", () => {
  it("serves each size on every host, the same 1 everywhere", async () => {
    const sizes: [string, number][] = [["/icon-32.png", 32], ["/icon-64.png", 64], ["/apple-touch-icon.png", 180], ["/favicon.ico", 32]];
    for (const host of ["https://1hrl.com", "https://stats.1hrl.com", "http://api"]) {
      for (const [path, size] of sizes) {
        const res = await exports.default.fetch(host + path);
        expect(res.status, host + path).toBe(200);
        expect(res.headers.get("Content-Type")).toBe("image/png");
        const png = new DataView(await res.arrayBuffer());
        expect(png.getUint32(0)).toBe(0x89504e47);
        expect([png.getUint32(16), png.getUint32(20)]).toEqual([size, size]);
      }
    }
    const icon = async (host: string) => new Uint8Array(await (await exports.default.fetch(host + "/icon-64.png")).arrayBuffer());
    const [one, panel, api] = await Promise.all(["https://1hrl.com", "https://stats.1hrl.com", "http://api"].map(icon));
    expect(panel).toEqual(one);
    expect(api).toEqual(one);
  });
});

describe("control panel: GitHub builds", () => {
  const secret = "webhook-test-secret";
  const panelEnv = { ...env, STATS_PASSWORD: "correct horse", GITHUB_WEBHOOK_SECRET: secret };
  const hmac = async (body: string) => {
    const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
    const bytes = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(body)));
    return "sha256=" + [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
  };
  const deliver = async (event: string, payload: unknown, signature?: string) => {
    const { stats: statsApp } = await import("../src/routes/stats");
    const body = JSON.stringify(payload);
    return statsApp.request("https://stats.1hrl.com/hooks/github", {
      method: "POST", body, headers: { "X-GitHub-Event": event, "X-Hub-Signature-256": signature ?? await hmac(body), "Content-Type": "application/json" },
    }, panelEnv);
  };
  const iso = (secondsAgo: number) => new Date(Date.now() - secondsAgo * 1000).toISOString();
  const run = (id: number, status: string, conclusion: string | null, startedAgo: number, updatedAgo: number) => ({
    id, name: "iOS", display_title: `Build ${id}`, head_branch: "iphone-preview", head_sha: "abc1234def", event: "push",
    status, conclusion, run_attempt: 1, created_at: iso(startedAgo), run_started_at: iso(startedAgo), updated_at: iso(updatedAgo),
    html_url: `https://github.com/1hrly/fridgely/actions/runs/${id}`, actor: { login: "1hrly" },
  });
  const repository = { full_name: "1hrly/fridgely" };

  it("rejects unsigned and wrongly signed deliveries", async () => {
    expect((await deliver("workflow_run", { repository, workflow_run: run(1, "queued", null, 10, 10) }, "sha256=" + "0".repeat(64))).status).toBe(401);
    expect((await deliver("workflow_run", { repository, workflow_run: run(1, "queued", null, 10, 10) }, "")).status).toBe(401);
    expect((await deliver("ping", { zen: "hi" })).status).toBe(200);
  });

  it("keeps the newest state when events arrive out of order", async () => {
    expect((await deliver("workflow_run", { repository, workflow_run: run(10, "completed", "success", 300, 0) })).status).toBe(200);
    await deliver("workflow_run", { repository, workflow_run: run(10, "in_progress", null, 300, 200) });
    const row = await env.DB.prepare("SELECT status, conclusion FROM gh_runs WHERE id = 10").first();
    expect(row).toEqual({ status: "completed", conclusion: "success" });
    await deliver("workflow_job", { repository, workflow_job: { id: 7, run_id: 10, name: "build", status: "completed", conclusion: "success",
      created_at: iso(300), started_at: iso(280), completed_at: iso(5), runner_name: "macos-15",
      steps: [{ name: "Compile", status: "completed", conclusion: "success", number: 1, started_at: iso(270), completed_at: iso(10) }] } });
    await deliver("workflow_job", { repository, workflow_job: { id: 7, run_id: 10, name: "build", status: "in_progress", conclusion: null,
      created_at: iso(300), started_at: iso(280), steps: [] } });
    const job = await env.DB.prepare("SELECT status, steps FROM gh_jobs WHERE id = 7").first<{ status: string; steps: string }>();
    expect(job?.status).toBe("completed");
    expect(JSON.parse(job!.steps)[0].name).toBe("Compile");
  });

  it("ignores other repositories and records pushed commits", async () => {
    const other = await deliver("workflow_run", { repository: { full_name: "someone/else" }, workflow_run: run(99, "queued", null, 5, 5) });
    expect(await other.json()).toEqual({ ok: true, stored: false });
    await deliver("push", { repository, ref: "refs/heads/main", commits: [{ id: "abc1234def", message: "Add control panel\n\nbody",
      author: { username: "1hrly" }, timestamp: iso(400), url: "https://github.com/1hrly/fridgely/commit/abc1234def" }] });
    expect(await env.DB.prepare("SELECT branch, message FROM gh_commits").first()).toEqual({ branch: "main", message: "Add control panel\n\nbody" });
  });

  it("estimates time left from each job's usual time, leaving out the wait for a runner", async () => {
    const { stats: statsApp } = await import("../src/routes/stats");
    const job = (id: number, runId: number, status: string, conclusion: string | null, startedAgo: number, completedAgo?: number, name = "build") => ({
      repository, workflow_job: { id, run_id: runId, name, status, conclusion, created_at: iso(startedAgo + 60), started_at: iso(startedAgo),
        completed_at: completedAgo === undefined ? null : iso(completedAgo), runner_name: "macos-15", steps: [] } });
    await env.DB.batch([env.DB.prepare("DELETE FROM gh_jobs"), env.DB.prepare("DELETE FROM gh_runs")]);
    // Three past builds: the build job took 240, 300 and 270 s after a minute's wait for a runner; the install job was skipped.
    for (const [id, took] of [[11, 240], [12, 300], [13, 270]]) {
      const ago = 3600 + id * 600;
      await deliver("workflow_run", { repository, workflow_run: run(id, "completed", "success", ago, ago - 60 - took) });
      await deliver("workflow_job", job(id * 10, id, "completed", "success", ago - 60, ago - 60 - took));
      await deliver("workflow_job", job(id * 10 + 1, id, "completed", "skipped", ago - 60 - took, ago - 60 - took, "install"));
    }
    // Waiting nine minutes for a Mac: GitHub stamps the queued job with a start time, which must not count as running.
    await deliver("workflow_run", { repository, workflow_run: run(20, "in_progress", null, 540, 5) });
    await deliver("workflow_job", job(200, 20, "queued", null, 540));
    // Running for 100 s of its usual 270 s.
    await deliver("workflow_run", { repository, workflow_run: run(22, "in_progress", null, 130, 5) });
    await deliver("workflow_job", job(220, 22, "in_progress", null, 100));
    await deliver("workflow_run", { repository, workflow_run: run(21, "in_progress", null, 8 * 3600, 7 * 3600) });
    const login = await statsApp.request("https://stats.1hrl.com/login", {
      method: "POST", body: new URLSearchParams({ password: "correct horse" }), headers: { "Content-Type": "application/x-www-form-urlencoded" },
    }, panelEnv);
    const cookie = (login.headers.get("Set-Cookie") ?? "").split(";")[0];
    const page = await (await statsApp.request("https://stats.1hrl.com/", { headers: { Cookie: cookie } }, panelEnv)).text();
    expect(page).toContain("Building now");
    const block = (id: number) => page.match(new RegExp(`<article class="build[^"]*" data-live data-run="${id}"[\\s\\S]*?</article>`))?.[0] ?? "";
    // Usual: the 270 s median of the build job plus the minute's wait.
    expect(block(22)).toMatch(/<dt data-left-label>Time left<\/dt><dd class="" data-left>~2m (49|50|51)s</);
    expect(block(22)).toMatch(/4\d% done · usually 5m 30s/);
    expect(block(22)).toContain('data-pending="0" data-usual="330" data-queue="60"');
    expect(block(22)).toContain('<article class="build" ');
    expect(block(20)).toContain("Waiting for a runner");
    expect(block(20)).toMatch(/data-left>~4m 30s</);
    expect(block(20)).toContain('<article class="build" ');
    expect(block(20)).toContain('data-job-start=""');
    expect(page).toMatch(/<time datetime="[\d-]+T[\d:.]+Z" data-t="\d+" data-f="t">\d\d:\d\d UTC<\/time>/);
    expect(page).not.toContain("of recorded days healthy");
    expect(page).toContain("Deploys and traffic</h2>");
    expect(page).toContain("CF_STATS_TOKEN");
    expect(page).toContain("No update");
    // The browser recomputes time left with the same function the tests below exercise.
    expect(page).toContain("const jobLeft=(data, job, now) =>");
    expect(page).not.toMatch(/const jobLeft=[^\n]*__name/);
    const live = await statsApp.request("https://stats.1hrl.com/live", { headers: { Cookie: cookie } }, panelEnv);
    const body = await live.json<{ running: string; html: string }>();
    expect(body.running.split(",").sort()).toEqual(["20", "22"]);
    expect(body.html).toContain("Waiting for a runner");
    expect((await statsApp.request("https://stats.1hrl.com/live", {}, panelEnv)).status).toBe(401);
  });

  it("follows the running job's steps and this runner's pace", async () => {
    const { jobLeft } = await import("../src/stats/view");
    const plan = JSON.stringify([{ name: "Set up job", seconds: 2 }, { name: "Compile", seconds: 180 }, { name: "Package", seconds: 160 }, { name: "Complete job", seconds: 2 }]);
    const data = { plan, jobPlan: "344", state: "running" };
    const now = 100_000, at = (t: number) => new Date(t * 1000).toISOString();
    const step = (name: string, start: number, end?: number) => ({ name, status: end === undefined ? "in_progress" : "completed", started_at: at(start), completed_at: end === undefined ? null : at(end) });
    /** A build that compiled in `compile` seconds and has been packaging for `packaging` seconds. */
    const building = (compile: number, packaging: number) => {
      const begun = now - 2 - compile - packaging;
      return jobLeft(data, { name: "build", status: "in_progress", started_at: at(begun),
        steps: [step("Set up job", begun, begun + 2), step("Compile", begun + 2, begun + 2 + compile), step("Package", begun + 2 + compile)] }, now);
    };
    // Usual speed, a minute into packaging: 100 s of packaging and 2 s to wrap up.
    expect(Math.round(building(180, 60).left)).toBe(102);
    // A Mac twice as slow at compiling packages twice as slowly too.
    expect(Math.round(building(360, 60).left)).toBe(264);
    // Packaging far past its usual time: the estimate stretches instead of reading "over".
    expect(building(180, 500).left).toBeGreaterThan(0);
    // No live steps yet: the job's usual time minus what it ran; not started: all of it; finished: nothing.
    expect(jobLeft(data, { name: "build", status: "in_progress", started_at: at(now - 44), steps: [] }, now).left).toBe(300);
    expect(jobLeft({ ...data, state: "queued" }, undefined, now)).toEqual({ left: 344, started: false, begun: 0 });
    expect(jobLeft(data, { name: "build", status: "completed", conclusion: "success", started_at: at(now - 300) }, now).left).toBe(0);
  });
});

describe("control panel: statistics", () => {
  it("computes typical, slow and fastest durations", async () => {
    const { median, percentile } = await import("../src/stats/github");
    expect(median([300, 100, 200])).toBe(200);
    expect(median([100, 200])).toBe(150);
    expect(percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 0.9)).toBe(9);
    expect(median([])).toBeUndefined();
  });

  it("estimates each step from recent successful jobs, in the order of the latest one", async () => {
    const { stepEstimates } = await import("../src/stats/github");
    const step = (name: string, start: number, seconds: number) => ({ name, status: "completed", conclusion: "success", started_at: start, completed_at: start + seconds });
    const job = (id: number, compile: number, conclusion = "success") => ({ id, run_id: id, name: "build", status: "completed", conclusion, created_at: 0,
      started_at: 0, completed_at: 10 + compile, runner: "", steps: [step("Set up job", 0, 2), step("Compile", 2, compile), step("Complete job", 2 + compile, 0)] });
    const runOf = (id: number, compile: number, conclusion?: string) => ({ id, workflow: "iOS", title: "", branch: "main", sha: "", event: "push", actor: "",
      status: "completed", conclusion: "success", attempt: 1, created_at: 0, started_at: 0, updated_at: 0, url: "", jobs: [job(id, compile, conclusion)] });
    const plans = stepEstimates([runOf(1, 100), runOf(2, 200), runOf(3, 900, "failure"), runOf(4, 120)]);
    expect(plans.get("iOS/build")).toEqual([{ name: "Set up job", seconds: 2 }, { name: "Compile", seconds: 120 }, { name: "Complete job", seconds: 0 }]);
  });
});

describe("security", () => {
  it("moves plain http to https at the edge and sends protective headers everywhere", async () => {
    for (const host of ["1hrl.com", "stats.1hrl.com", "api"]) {
      const plain = await exports.default.fetch(`http://${host}/login?a=1`, { headers: { "CF-Ray": "test" }, redirect: "manual" });
      expect(plain.status).toBe(308);
      expect(plain.headers.get("Location")).toBe(`https://${host}/login?a=1`);
    }
    for (const url of ["https://1hrl.com/", "https://1hrl.com/support", "https://stats.1hrl.com/login", "https://api/health"]) {
      const { headers } = await exports.default.fetch(url);
      expect(headers.get("Strict-Transport-Security"), url).toContain("max-age=");
      expect(headers.get("X-Content-Type-Options")).toBe("nosniff");
      expect(headers.get("Content-Security-Policy")).toContain("default-src 'none'");
      expect(headers.get("Content-Security-Policy")).not.toContain("script-src");
    }
  });

  it("signs out every device when the password changes, and allows only the panel's own scripts", async () => {
    const { stats: statsApp } = await import("../src/routes/stats");
    const login = await statsApp.request("https://stats.1hrl.com/login", {
      method: "POST", body: new URLSearchParams({ password: "first one" }), headers: { "CF-Connecting-IP": "203.0.113.77" },
    }, { ...env, STATS_PASSWORD: "first one" });
    const Cookie = (login.headers.get("Set-Cookie") ?? "").split(";")[0];
    const open = (password: string) => statsApp.request("https://stats.1hrl.com/", { headers: { Cookie } }, { ...env, STATS_PASSWORD: password });
    const panel = await open("first one");
    expect(panel.status).toBe(200);
    expect((await open("second one")).headers.get("Location")).toBe("/login");

    const csp = panel.headers.get("Content-Security-Policy") ?? "";
    const scripts = [...(await panel.text()).matchAll(/<script>([\s\S]*?)<\/script>/g)].map((match) => match[1]);
    expect(scripts.length).toBe(2);
    for (const script of scripts) {
      const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(script)));
      expect(csp).toContain(`'sha256-${btoa(String.fromCharCode(...hash))}'`);
    }
    expect(csp.split("script-src")[1]).not.toContain("unsafe-inline");
  });

  it("counts one IPv6 network as one caller", async () => {
    const { caller } = await import("../src/lib/security");
    const key = (ip: string) => caller({ req: { header: () => ip } } as never);
    expect(key("2001:db8::1")).toBe(key("2001:0db8:0:0:ffff::2"));
    expect(key("2001:db8:0:1::1")).not.toBe(key("2001:db8::1"));
    expect(key("203.0.113.7")).toBe("203.0.113.7");
  });
});

describe("rahul.1hrl.com", () => {
  const signIn = (password: string, ip = "198.51.100.9") => exports.default.fetch("https://rahul.1hrl.com/login", {
    method: "POST", redirect: "manual", body: new URLSearchParams({ password }), headers: { "CF-Connecting-IP": ip },
  });

  it("stays locked and unnamed until signed in, then shows real numbers", async () => {
    const { rahul } = await import("../src/routes/rahul");
    const locked = await rahul.request("https://rahul.1hrl.com/", {}, withPassword);
    expect(locked.headers.get("Location")).toBe("/login");
    expect(await (await rahul.request("https://rahul.1hrl.com/login", {}, withPassword)).text()).not.toMatch(/rahul|fridgely/i);

    const login = await rahul.request("https://rahul.1hrl.com/login", { method: "POST", body: new URLSearchParams({ password: "correct horse" }) }, withPassword);
    const Cookie = (login.headers.get("Set-Cookie") ?? "").split(";")[0];
    vi.stubGlobal("fetch", async () => new Response("offline", { status: 503 }));
    try {
      const page = await rahul.request("https://rahul.1hrl.com/", { headers: { Cookie } }, withPassword);
      const body = await page.text();
      expect(page.status).toBe(200);
      const model = JSON.parse(body.match(/id="data">(.*?)<\/script>/)![1]);
      expect(model.site.registered).toBe(Date.parse("2026-12-17T15:00:58Z") / 1000); // the fallback when the registry can't be reached
      expect(model.credit).toEqual({ key: "unknown", balance: null, problem: "no_key" });
      const script = [...body.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((match) => match[1]);
      expect(script.length).toBe(1);
      const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(script[0])));
      expect(page.headers.get("Content-Security-Policy")).toContain(`'sha256-${btoa(String.fromCharCode(...hash))}'`);
    } finally {
      vi.unstubAllGlobals();
    }
  });

  it("shows the balance once the management key is set, and never sends the keys to the page", async () => {
    const { rahul } = await import("../src/routes/rahul");
    const connected = { ...withPassword, XAI_API_KEY: "app-key-secret", XAI_MANAGEMENT_KEY: "management-secret" };
    const login = await rahul.request("https://rahul.1hrl.com/login", { method: "POST", body: new URLSearchParams({ password: "correct horse" }) }, connected);
    const seen: string[] = [];
    vi.stubGlobal("fetch", async (url: string, init?: RequestInit) => {
      seen.push(`${url} ${new Headers(init?.headers).get("Authorization")}`);
      if (url.endsWith("/v1/api-key")) return Response.json({ team_id: "team-1" });
      if (url.endsWith("/prepaid/balance")) return Response.json({ changes: [{ changeOrigin: "PURCHASE", amount: { val: "-2500" }, createTime: "2026-12-20T00:00:00Z" }], total: { val: "-2500" } });
      if (url.endsWith("/invoice/preview")) return Response.json({ coreInvoice: { prepaidCreditsUsed: { val: "500" } } });
      return new Response("", { status: 503 });
    });
    try {
      const body = await (await rahul.request("https://rahul.1hrl.com/", { headers: { Cookie: (login.headers.get("Set-Cookie") ?? "").split(";")[0] } }, connected)).text();
      expect(JSON.parse(body.match(/id="data">(.*?)<\/script>/)![1]).credit.balance).toMatchObject({ left: 20, added: 25, usedThisMonth: 5 });
      expect(body).not.toContain("secret");
      expect(seen).toContain("https://management-api.x.ai/v1/billing/teams/team-1/prepaid/balance Bearer management-secret");
      expect(seen.filter((call) => call.includes("management-secret")).every((call) => call.startsWith("https://management-api.x.ai/"))).toBe(true);
    } finally {
      vi.unstubAllGlobals();
    }
  });

  it("reads xAI's negative cents as credit and takes off this month's use", async () => {
    const { readBalance } = await import("../src/stats/external");
    expect(readBalance({
      changes: [
        { changeOrigin: "PURCHASE", topupStatus: "SUCCEEDED", amount: { val: "-5000" }, createTime: "2026-12-20T00:00:00Z" },
        { changeOrigin: "PURCHASE", topupStatus: "FAILED_TO_CHARGE", amount: { val: "-9900" }, createTime: "2026-12-30T00:00:00Z" },
        { changeOrigin: "SPEND", amount: { val: "500" }, createTime: "2026-12-31T00:00:00Z" },
      ], total: { val: "-4500" },
    }, { coreInvoice: { prepaidCreditsUsed: { val: "125" } } }))
      .toEqual({ left: 43.75, added: 50, usedThisMonth: 1.25, toppedUpAt: Date.parse("2026-12-20T00:00:00Z") / 1000 });
  });

  it("refuses an eleventh wrong password, even when guesses arrive together", async () => {
    const { rahul } = await import("../src/routes/rahul");
    const guess = (password: string, ip: string) => rahul.request("https://rahul.1hrl.com/login", {
      method: "POST", body: new URLSearchParams({ password }), headers: { "CF-Connecting-IP": ip },
    }, withPassword);
    const statuses = (await Promise.all(Array.from({ length: 14 }, (_, i) => guess("guess" + i, "198.51.100.20")))).map((res) => res.status);
    expect(statuses.filter((status) => status === 303).length).toBe(10);
    expect(statuses.filter((status) => status === 429).length).toBe(4);
    expect((await guess("correct horse", "198.51.100.20")).status).toBe(429);
    expect((await guess("correct horse", "198.51.100.21")).headers.get("Location")).toBe("/?signedin");
    const stored = await env.DB.prepare("SELECT caller FROM login_attempts").all<{ caller: string }>();
    expect(JSON.stringify(stored.results)).not.toContain("198.51.100");
  });

  it("is served on its own host", async () => {
    expect((await signIn("x")).status).toBe(503); // no password in the test environment
  });
});
