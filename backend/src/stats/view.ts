import { html, raw } from "hono/html";
import type { HtmlEscapedString } from "hono/utils/html";
import { TOKEN_URL } from "./cloudflare";
import { type Collected, type DayMark, type Group, type Level, type Service, type Status, DAYS, ago, formatDuration, overall } from "./data";
import { type Job, type Run, REPO, queueTime, runDuration } from "./github";

type H = HtmlEscapedString | Promise<HtmlEscapedString>;

// Layout and visual language follow the Cloudflare status page's "Kumo" style:
// hairline rules, dashed summary cards, collapsible groups with day-by-day history bars.
// System fonts only; no Cloudflare branding.
const STYLE = raw(`<style>
:root{color-scheme:light dark;
--base:#fff;--canvas:#fdfdfc;--hairline:#ededed;--line:rgba(10,10,10,.1);--tint:#f5f5f5;--interact:#d4d4d4;
--text:#171717;--strong:#0a0a0a;--subtle:#737373;--link:#193cb8;--brand:#056dff;
--ok:#009767;--minor:#edb200;--major:#e40014;--active:#155dfc;--none:#e5e5e5;
--ok-text:#007956;--minor-text:#cd8900;--major-text:#e40014;--active-text:#155dfc;
--ok-tint:#ecfdf5;--ok-ring:rgba(0,151,103,.5);--minor-tint:#fef9c2;--minor-ring:rgba(205,137,0,.5);
--major-tint:#ffe2e2;--major-ring:rgba(228,0,20,.45);--active-tint:#eff6ff;--active-ring:rgba(21,93,252,.45);
--s1:#257de0;--s2:#f47230;
--sans:ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif;--mono:ui-monospace,SFMono-Regular,Menlo,Monaco,Consolas,monospace}
@media (prefers-color-scheme:dark){:root{
--base:#151414;--canvas:#0f0f0f;--hairline:rgba(240,227,222,.1);--line:#333;--tint:#262626;--interact:#404040;
--text:#f5f5f5;--strong:#fafafa;--subtle:#a1a1a1;--link:#54a2ff;--brand:#3080ff;
--ok:#00d294;--minor:#fac800;--major:#fb2c36;--active:#54a2ff;--none:#3a3a3a;
--ok-text:#00d294;--minor-text:#fac800;--major-text:#ff6467;--active-text:#54a2ff;
--ok-tint:rgba(0,44,34,.3);--ok-ring:rgba(0,187,127,.4);--minor-tint:rgba(115,62,10,.3);--minor-ring:rgba(250,200,0,.35);
--major-tint:rgba(70,8,9,.4);--major-ring:rgba(251,44,54,.4);--active-tint:rgba(22,36,86,.45);--active-ring:rgba(84,162,255,.4);
--s1:#338ced;--s2:#e76624}}
*{box-sizing:border-box}html{scroll-padding-top:5rem}
body{margin:0;background:var(--base);color:var(--text);font:14px/1.43 var(--sans);-webkit-font-smoothing:antialiased}
a{color:var(--link);text-decoration:underline;text-underline-offset:.15em;text-decoration-thickness:.0625em}
.wrap{max-width:1200px;margin:0 auto;padding:0 16px}@media(min-width:640px){.wrap{padding:0 24px}}
header.top{position:sticky;top:0;z-index:40;border-bottom:1px solid var(--hairline);background:color-mix(in srgb,var(--base) 80%,transparent);backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px)}
.bar{display:flex;align-items:center;gap:8px;height:64px}
.brand{display:flex;align-items:center;gap:8px;color:var(--text);text-decoration:none;font-weight:600;font-size:16px;letter-spacing:-.025em;margin-right:16px}
.brand svg{width:22px;height:22px}
nav.main{display:none;gap:4px;flex:1}@media(min-width:1024px){nav.main{display:flex}}
nav.main a,.navlink{border-radius:6px;padding:6px 12px;font-size:13px;font-weight:500;color:var(--text);text-decoration:none;white-space:nowrap}
nav.main a:hover,.navlink:hover{background:var(--tint)}
nav.main a.on{background:var(--tint);box-shadow:0 0 0 1px var(--line)}
.right{margin-left:auto;display:flex;align-items:center;gap:4px}.right .navlink{color:var(--subtle)}@media(max-width:639px){.right .navlink{display:none}}.right .navlink:hover{color:var(--text)}
.right form{margin:0}.right button{font:500 13px var(--sans);color:var(--subtle);background:none;border:0;border-radius:6px;padding:6px 12px;cursor:pointer}
.right button:hover{background:var(--tint);color:var(--text)}
main{padding:40px 0 64px}main>*{min-width:0}.head>div{min-width:0}
.head{display:flex;flex-direction:column;gap:16px;margin-bottom:40px}@media(min-width:640px){.head{flex-direction:row;align-items:flex-end;justify-content:space-between}}
.page-title{margin:0;font-size:36px;line-height:1;font-weight:500;letter-spacing:-.025em;color:var(--text);text-wrap:balance}
@media(min-width:640px){.page-title{font-size:48px}}
.lede{margin:12px 0 0;color:var(--subtle);font-size:14px;max-width:42rem}
.eyebrow{font-family:var(--mono);font-size:12px;line-height:1.25;letter-spacing:-.02em;color:var(--subtle)}
.pill{display:inline-flex;align-items:center;gap:6px;height:26px;padding:0 10px;border-radius:999px;font:500 12px var(--sans);color:#fff;
background:linear-gradient(to bottom,color-mix(in oklch,var(--brand),white 15%),var(--brand));box-shadow:0 0 0 1px color-mix(in oklch,var(--brand),black 10%),inset 0 1px 0 color-mix(in oklch,var(--brand),white 30%);text-decoration:none;cursor:pointer;border:0}
.pulse{width:7px;height:7px;border-radius:50%;background:currentColor;animation:pulse 1.6s ease-in-out infinite}
@keyframes pulse{50%{opacity:.35}}@media(prefers-reduced-motion:reduce){.pulse{animation:none}}
.banner{display:flex;align-items:flex-start;gap:16px;border-radius:4px;border:1px dashed var(--ok-ring);background:var(--ok-tint);padding:20px 24px;margin-bottom:40px}
.banner svg{flex:none;width:28px;height:28px;color:var(--ok)}
.banner h2{margin:0;font-size:24px;line-height:1.33;font-weight:500;letter-spacing:-.025em}
.banner p{margin:8px 0 0;color:var(--subtle);max-width:42rem}
.banner.minor{border-color:var(--minor-ring);background:var(--minor-tint)}.banner.minor svg{color:var(--minor-text)}
.banner.major{border-color:var(--major-ring);background:var(--major-tint)}.banner.major svg{color:var(--major-text)}
.banner.active{border-color:var(--active-ring);background:var(--active-tint)}.banner.active svg{color:var(--active-text)}
.cards{display:flex;flex-wrap:wrap;gap:16px;margin-bottom:40px}
.card{flex:1;min-width:140px;display:flex;flex-direction:column;gap:12px;border:1px dashed var(--line);border-radius:4px;background:var(--base);padding:16px;text-decoration:none;color:inherit}
a.card:hover{border-color:var(--interact);background:var(--tint)}
.num{font-size:36px;line-height:1;font-weight:500;letter-spacing:-.025em;font-variant-numeric:tabular-nums;color:var(--text)}
.num small{font-size:16px;color:var(--subtle);font-weight:400;letter-spacing:0}
.t-ok{color:var(--ok-text)}.t-minor{color:var(--minor-text)}.t-major{color:var(--major-text)}.t-active{color:var(--active-text)}
section.block{margin:0 0 56px}
.sechead{display:flex;align-items:baseline;justify-content:space-between;gap:16px;margin-bottom:16px;flex-wrap:wrap}
.section-title{margin:0;font-size:20px;line-height:1.4;font-weight:500;letter-spacing:-.025em}@media(min-width:640px){.section-title{font-size:24px}}
.subtitle{margin:28px 0 12px;font-size:16px;font-weight:500;letter-spacing:-.025em}
.muted{color:var(--subtle)}.mono{font-family:var(--mono);font-size:12px;letter-spacing:-.02em}
.groups>details{border-top:2px solid var(--line)}.groups>details:last-child{border-bottom:2px solid var(--line)}
.groups summary{display:flex;align-items:center;gap:8px;padding:16px;cursor:pointer;list-style:none;border-bottom:2px solid var(--line)}
.groups details:not([open]) summary{border-bottom:0}
.groups summary::-webkit-details-marker{display:none}
.groups summary h2{margin:0;font-size:16px;font-weight:500;letter-spacing:-.025em}
.chev{width:16px;height:16px;color:var(--subtle);transition:transform .15s}details[open]>summary .chev{transform:rotate(90deg)}
.groups summary .eyebrow{margin-left:auto}
.rows>div{display:flex;flex-direction:column;gap:6px;padding:12px 16px;border-bottom:1px solid var(--hairline)}.rows>div:last-child{border-bottom:0}
@media(min-width:640px){.rows{margin-left:24px}}
.rowtop{display:flex;align-items:center;gap:8px}
.rowtop a,.rowtop span.name{display:flex;align-items:center;gap:8px;font-weight:500;color:var(--text);text-decoration:none;min-width:0}
.rowtop a:hover{color:var(--link)}
.state{margin-left:auto;font-family:var(--mono);font-size:12px;letter-spacing:-.02em;color:var(--subtle);display:flex;align-items:center;gap:6px;text-align:right}
.icon{width:16px;height:16px;flex:none}
.icon.operational{color:var(--ok)}.icon.degraded{color:var(--minor-text)}.icon.offline{color:var(--major)}.icon.progress{color:var(--active)}
.tl{display:block;width:100%;height:20px}.tlwrap{overflow:hidden}
.tltrack{width:300%;margin-left:-200%}.d90{display:none}@media(min-width:640px){.tltrack{width:100%;margin-left:0}.d90{display:inline}.d30{display:none}}
.tl .ok{fill:var(--ok)}.tl .minor{fill:var(--minor)}.tl .major{fill:var(--major)}.tl .active{fill:var(--active)}.tl .none{fill:var(--none)}
.tlfoot{display:flex;justify-content:space-between;font-family:var(--mono);font-size:11px;color:var(--subtle);letter-spacing:-.02em}
.panel{border:1px solid var(--line);border-radius:4px;background:var(--base);padding:16px 20px}
.grid2{display:grid;gap:16px;grid-template-columns:minmax(0,1fr)}@media(min-width:900px){.grid2{grid-template-columns:repeat(2,minmax(0,1fr))}}
.panel,.rows>div,.livecard{min-width:0}.lede,.sechead .eyebrow{overflow-wrap:anywhere}
table{width:100%;border-collapse:collapse;font-size:13px;font-variant-numeric:tabular-nums}
th{text-align:left;font:400 12px/1.25 var(--mono);letter-spacing:-.02em;color:var(--subtle);padding:8px 12px;border-bottom:1px solid var(--line);white-space:nowrap}
td{padding:10px 12px;border-bottom:1px solid var(--hairline);vertical-align:top}tr:last-child td{border-bottom:0}
td.n,th.n{text-align:right}
.scroll{overflow-x:auto}
.badge{display:inline-flex;align-items:center;gap:5px;height:20px;padding:0 8px;border-radius:999px;font:500 12px var(--sans);color:#fff;white-space:nowrap}
.b-success{background:#009767}.b-failure{background:#e40014}.b-running{background:#155dfc}.b-queued,.b-cancelled,.b-skipped{background:#737373}.b-neutral{background:#737373}
@media(prefers-color-scheme:dark){.b-success{background:#007956}.b-failure{background:#bf000f}.b-running{background:#1447e6}.b-queued,.b-cancelled,.b-skipped,.b-neutral{background:#525252}}
.chip{font:12px var(--mono);letter-spacing:-.02em;background:var(--tint);border-radius:4px;padding:1px 6px;white-space:nowrap}
.live{display:grid;gap:16px}
.livecard{border:1px dashed var(--active-ring);background:var(--active-tint);border-radius:4px;padding:16px 20px}
.livecard.over{border-color:var(--minor-ring);background:var(--minor-tint)}
.livetop{display:flex;align-items:center;gap:10px;flex-wrap:wrap}.livetop strong{font-size:16px;font-weight:500;letter-spacing:-.025em}
.livetop .eta{margin-left:auto;font:12px var(--mono);color:var(--text)}
.progress{height:6px;border-radius:999px;background:color-mix(in srgb,var(--active) 15%,transparent);margin:12px 0 10px;overflow:hidden}
.progress>i{display:block;height:100%;border-radius:999px;background:var(--active);transition:width 1s linear}
.over .progress{background:color-mix(in srgb,var(--minor) 20%,transparent)}.over .progress>i{background:var(--minor)}
.progress.unknown>i{width:30%!important;animation:slide 1.4s ease-in-out infinite}@keyframes slide{0%{margin-left:-30%}100%{margin-left:100%}}
.jobs{margin:10px 0 0;padding:0;list-style:none;display:grid;gap:4px;font-size:13px}
.jobs li{display:flex;gap:8px;align-items:center}.jobs li .mono{margin-left:auto}
.runs{border-top:1px solid var(--line)}
.runs details{border-bottom:1px solid var(--hairline)}.runs details.more{border:0}
.runs summary.moresum{display:block;padding:12px 4px;color:var(--link);font-size:13px}details.more[open]>summary.moresum{display:none}
.runs summary{display:grid;grid-template-columns:96px minmax(0,1fr) auto;gap:4px 16px;padding:12px 4px;cursor:pointer;list-style:none;align-items:start}
.runs summary::-webkit-details-marker{display:none}.runs summary:hover{background:var(--tint)}
@media(min-width:900px){.runs summary{grid-template-columns:96px minmax(0,1fr) 160px 110px 110px 120px}}
.runs .title{font-weight:500;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.runs .sub{color:var(--subtle);font-size:12px;margin-top:2px}
.runs .c{font:12px var(--mono);color:var(--subtle);letter-spacing:-.02em}
.runs .hide-sm{display:none}@media(min-width:900px){.runs .hide-sm{display:block}}
.runbody{padding:4px 4px 20px 112px}@media(max-width:899px){.runbody{padding-left:4px}}
.job{margin-top:12px}.job h4{margin:0 0 6px;font-size:13px;font-weight:500;display:flex;gap:8px;align-items:center}
.steps{display:grid;gap:2px}
.step{display:grid;grid-template-columns:minmax(0,1fr) 70px 140px;gap:12px;align-items:center;font-size:12px}
.step .sn{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:var(--subtle)}.step .sd{font:12px var(--mono);text-align:right}
.wf{height:8px;background:var(--tint);border-radius:2px;position:relative}.wf>i{position:absolute;top:0;bottom:0;border-radius:2px;background:var(--s1)}
.wf>i.failure{background:var(--major)}.wf>i.running{background:var(--active)}
.legend{display:flex;gap:16px;flex-wrap:wrap;font-size:12px;color:var(--subtle);margin:0 0 8px}
.legend i{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:6px;vertical-align:-1px}
.legend i.dash{height:0;width:14px;border-top:1.5px dashed var(--subtle);border-radius:0;vertical-align:3px}
svg.chart{display:block;width:100%;height:auto;overflow:visible}
svg.chart text{fill:var(--subtle);font:11px var(--mono)}svg.chart .grid{stroke:var(--hairline)}svg.chart .base{stroke:var(--line)}
svg.chart .med{stroke:var(--subtle);stroke-dasharray:3 3}
details.table summary{cursor:pointer;color:var(--subtle);font-size:12px;margin-top:8px}
pre{white-space:pre-wrap;word-break:break-all;font:11px/1.45 var(--mono);max-height:22rem;overflow:auto;background:var(--tint);padding:12px;border-radius:4px}
.connect{border:1px dashed var(--line);border-radius:4px;padding:20px 24px;display:flex;gap:16px;align-items:flex-start;flex-wrap:wrap}
.connect h3{margin:0 0 4px;font-size:16px;font-weight:500}.connect p{margin:0 0 12px;color:var(--subtle);max-width:44rem}
code{font:12px var(--mono);background:var(--tint);padding:1px 5px;border-radius:4px}
.tip{position:fixed;z-index:60;pointer-events:none;background:var(--strong);color:var(--base);padding:6px 9px;border-radius:6px;font-size:12px;line-height:1.35;max-width:320px;display:none;box-shadow:0 4px 14px rgba(0,0,0,.18)}
.tip b{display:block;font-weight:600}
footer{border-top:1px solid var(--line);padding:24px 0}footer .wrap{display:flex;flex-wrap:wrap;gap:24px;font-size:13px}
footer a{color:var(--subtle);text-decoration:none}footer a:hover{color:var(--link)}
.login{max-width:360px;margin:12vh auto;border:1px dashed var(--line);border-radius:4px;padding:28px}
.login input{display:block;width:100%;font:inherit;border:0;box-shadow:0 0 0 1px var(--line);border-radius:8px;background:var(--base);color:var(--text);height:40px;padding:0 12px;margin:8px 0 16px}
.login input:focus{outline:none;box-shadow:0 0 0 1.5px var(--brand)}
</style>`);

const ICON = {
  brand: raw(`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" aria-hidden="true"><rect x="5" y="2.5" width="14" height="19" rx="3"/><path d="M5 9.5h14M8.5 5.5v2M8.5 12.5v3"/></svg>`),
  operational: raw(`<svg class="icon operational" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><path d="M4.8 8.2l2.1 2.1 4.3-4.5" fill="none" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  degraded: raw(`<svg class="icon degraded" viewBox="0 0 16 16" aria-hidden="true"><path d="M8 1.5l7 12.5H1z" fill="currentColor"/><path d="M8 6v3.6" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round"/><circle cx="8" cy="11.7" r=".9" fill="var(--base)"/></svg>`),
  offline: raw(`<svg class="icon offline" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><path d="M5.5 5.5l5 5M10.5 5.5l-5 5" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round"/></svg>`),
  progress: raw(`<svg class="icon progress" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><path d="M8 4.5V8l2.4 1.6" fill="none" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  check: raw(`<svg viewBox="0 0 28 28" aria-hidden="true"><circle cx="14" cy="14" r="13" fill="currentColor"/><path d="M8.5 14.4l3.7 3.7 7.3-7.7" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  warn: raw(`<svg viewBox="0 0 28 28" aria-hidden="true"><path d="M14 2.5l12.5 22h-25z" fill="currentColor"/><path d="M14 10.5v6.5" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/><circle cx="14" cy="20.6" r="1.4" fill="#fff"/></svg>`),
  cross: raw(`<svg viewBox="0 0 28 28" aria-hidden="true"><circle cx="14" cy="14" r="13" fill="currentColor"/><path d="M9.5 9.5l9 9M18.5 9.5l-9 9" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/></svg>`),
  clock: raw(`<svg viewBox="0 0 28 28" aria-hidden="true"><circle cx="14" cy="14" r="13" fill="currentColor"/><path d="M14 7.5V14l4.5 3" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  chevron: raw(`<svg class="chev" viewBox="0 0 16 16" aria-hidden="true"><path d="M6 3.5L10.5 8 6 12.5" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  ext: raw(`<svg viewBox="0 0 12 12" width="10" height="10" aria-hidden="true"><path d="M4.5 2.5h5v5M9.5 2.5L3 9" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"/></svg>`),
};

/** Escapes text placed inside raw SVG strings. */
const esc = (value: string) => value.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);
const when = (at: number) => new Date(at * 1000).toISOString().replace("T", " ").slice(0, 16) + " UTC";
const shortDate = (iso: string) => new Date(iso + "T00:00:00Z").toLocaleDateString("en", { month: "short", day: "numeric", timeZone: "UTC" });
const STATE_TEXT: Record<Status, string> = { operational: "Operational", degraded: "Degraded", offline: "Offline", progress: "In progress" };

export const shell = (title: string, body: H, script = "") => html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>${title}</title>${STYLE}</head><body>${body}
<div class="tip" id="tip" role="tooltip"></div>${raw(script)}</body></html>`;

export const setupPage = () => shell("Fridgely · Control panel", html`<main class="wrap"><div class="login">
  <h1 class="section-title">Fridgely control panel</h1>
  <p class="muted">The panel is locked until a password is set. In <code>backend/</code> run
  <code>npx wrangler secret put STATS_PASSWORD</code> and choose a password.</p></div></main>`);

export const loginPage = (failed: boolean) => shell("Sign in · Fridgely control panel", html`<main class="wrap"><form class="login" method="post" action="/login">
  <div class="brand" style="margin-bottom:20px">${ICON.brand} Fridgely</div>
  <h1 class="section-title" style="margin-bottom:4px">Control panel</h1>
  <p class="muted" style="margin:0 0 20px">Builds, deploys, traffic and crashes in one place.</p>
  ${failed ? html`<p class="t-major" style="margin:0 0 12px">Wrong password. Try again.</p>` : ""}
  <label class="eyebrow">Password<input type="password" name="password" required autofocus autocomplete="current-password"></label>
  <button class="pill" type="submit" style="height:36px;padding:0 16px;font-size:14px">Sign in</button></form></main>`);

// ---------- pieces ----------

function timeline(history: DayMark[], label: string) {
  const pitch = 4, width = history.length * pitch - 1;
  let bars = "";
  history.forEach((mark, i) => {
    const tip = `${shortDate(mark.date)}|${mark.note}`;
    bars += `<rect x="${i * pitch}" y="0" width="3" height="16" rx="1" class="${mark.level}"/>`;
    bars += `<rect x="${i * pitch - 0.5}" y="0" width="${pitch}" height="16" fill="transparent" data-tip="${esc(tip)}"/>`;
  });
  const healthy = history.filter((m) => m.level === "ok").length, known = history.filter((m) => m.level !== "none").length;
  return html`<div class="tlwrap"><div class="tltrack"><svg class="tl" viewBox="0 0 ${width} 16" preserveAspectRatio="none" role="img"
    aria-label="${DAYS}-day history for ${label}: ${history.filter((m) => m.level === "major" || m.level === "minor").length} days with problems">${raw(bars)}</svg></div></div>
    <div class="tlfoot"><span><span class="d90">${DAYS} days ago</span><span class="d30">30 days ago</span></span>
      <span>${known ? `${Math.round((healthy / known) * 100)}% of recorded days healthy` : "No data yet"}</span><span>Today</span></div>`;
}

function serviceRow(service: Service) {
  const name = html`${ICON[service.status]}<span>${service.name}</span>`;
  const tone = service.status === "operational" ? "" : service.status === "degraded" ? "t-minor" : service.status === "offline" ? "t-major" : "t-active";
  return html`<div><div class="rowtop">
      ${service.link ? html`<a href="${service.link}" target="_blank" rel="noopener">${name}</a>`
        : service.anchor ? html`<a href="#${service.anchor}">${name}</a>` : html`<span class="name">${name}</span>`}
      <span class="state ${tone}">${service.detail}</span></div>
    ${timeline(service.history, service.name)}</div>`;
}

function groupBlock(group: Group) {
  return html`<details open><summary>${ICON.chevron}<h2>${group.name}</h2>
    <span class="eyebrow">${group.services.length} service${group.services.length === 1 ? "" : "s"} · ${group.source}</span></summary>
    <div class="rows">${group.services.map(serviceRow)}</div></details>`;
}

type Series = { label: string; color: string; values: number[] };
type ChartOptions = { format?: (v: number) => string; barColors?: string[]; tips?: string[]; median?: number; height?: number; labelEvery?: number;
  /** Rendered width in CSS pixels, so text stays 11 px: 540 for half-width panels, 1110 for full width. */ width?: number; decimals?: boolean };

function chart(id: string, labels: string[], series: Series[], options: ChartOptions = {}) {
  const format = options.format ?? ((v: number) => v.toLocaleString("en"));
  const W = options.width ?? 540, H = options.height ?? 180, left = 46, bottom = 24, top = 10;
  const totals = labels.map((_, i) => series.reduce((s, x) => s + (x.values[i] ?? 0), 0));
  const rawMax = Math.max(options.decimals ? 1 : 4, ...totals, options.median ?? 0);
  const magnitude = Math.pow(10, Math.floor(Math.log10(rawMax)));
  const ceiling = [1, 2, 2.5, 5, 10].map((m) => m * magnitude).find((v) => v >= rawMax) ?? rawMax;
  const plot = H - top - bottom, slot = (W - left) / Math.max(1, labels.length), bar = Math.max(2, Math.min(24, slot - 4));
  const y = (v: number) => top + plot * (1 - v / ceiling);
  let out = "";
  for (const v of [0, ceiling / 2, ceiling]) {
    out += `<line class="${v ? "grid" : "base"}" x1="${left}" x2="${W}" y1="${y(v)}" y2="${y(v)}"/>`;
    out += `<text x="${left - 8}" y="${y(v) + 4}" text-anchor="end">${esc(format(v))}</text>`;
  }
  const every = options.labelEvery ?? Math.max(1, Math.ceil(labels.length / 8));
  labels.forEach((label, i) => {
    const x = left + i * slot + (slot - bar) / 2;
    let base = 0;
    const visible = series.map((s, si) => ({ s, si, v: s.values[i] ?? 0 })).filter((p) => p.v > 0);
    visible.forEach((p, k) => {
      const y0 = y(base), y1 = y(base + p.v), gap = k > 0 ? 2 : 0;
      const h = Math.max(1, y0 - y1 - gap), r = k === visible.length - 1 ? Math.min(3, h / 2, bar / 2) : 0;
      const color = options.barColors?.[i] ?? p.s.color;
      out += `<path fill="${color}" d="M${x},${y0 - gap} V${y1 + r} Q${x},${y1} ${x + r},${y1} H${x + bar - r} Q${x + bar},${y1} ${x + bar},${y1 + r} V${y0 - gap} Z"/>`;
      base += p.v;
    });
    const tip = options.tips?.[i] ?? `${label}|${series.map((s) => `${s.label}: ${format(s.values[i] ?? 0)}`).join(" · ")}`;
    out += `<rect x="${left + i * slot}" y="${top}" width="${slot}" height="${plot}" fill="transparent" data-tip="${esc(tip)}"/>`;
    if ((labels.length - 1 - i) % every === 0) out += `<text x="${x + bar / 2}" y="${H - 6}" text-anchor="middle">${esc(label)}</text>`;
  });
  if (options.median) {
    out += `<line class="med" x1="${left}" x2="${W}" y1="${y(options.median)}" y2="${y(options.median)}"/>`;
  }
  const legend = series.length > 1 ? html`<div class="legend">${series.map((s) => html`<span><i style="background:${s.color}"></i>${s.label}</span>`)}</div>` : "";
  return html`${legend}<svg class="chart" id="${id}" viewBox="0 0 ${W} ${H}" role="img" aria-label="${series.map((s) => s.label).join(", ")} chart">${raw(out)}</svg>
    <details class="table"><summary>Show as table</summary><div class="scroll"><table><tr><th></th>${series.map((s) => html`<th class="n">${s.label}</th>`)}</tr>
    ${labels.map((label, i) => ({ label, i })).reverse().map(({ label, i }) => html`<tr><td>${label}</td>${series.map((s) => html`<td class="n">${format(s.values[i] ?? 0)}</td>`)}</tr>`)}
    </table></div></details>`;
}

const badge = (run: { status: string; conclusion: string | null }) => {
  if (run.status !== "completed") {
    return run.status === "in_progress" ? html`<span class="badge b-running"><span class="pulse"></span>Running</span>` : html`<span class="badge b-queued">Queued</span>`;
  }
  const c = run.conclusion ?? "neutral";
  const label = { success: "Passed", failure: "Failed", cancelled: "Cancelled", skipped: "Skipped", timed_out: "Timed out", action_required: "Needs action", startup_failure: "Failed", stale: "No update" }[c] ?? c;
  const tone = c === "success" ? "success" : ["failure", "timed_out", "startup_failure"].includes(c) ? "failure" : ["cancelled", "skipped"].includes(c) ? c : "neutral";
  return html`<span class="badge b-${tone}">${label}</span>`;
};

function steps(job: Job, now: number) {
  const start = job.started_at ?? job.created_at;
  const end = job.completed_at ?? now;
  const span = Math.max(1, end - start);
  return html`<div class="steps">${job.steps.map((step) => {
    const s = step.started_at ?? start, e = step.completed_at ?? (step.status === "completed" ? s : step.status === "in_progress" ? now : s);
    const tone = step.conclusion && !["success", "skipped"].includes(step.conclusion) ? "failure" : step.status === "in_progress" ? "running" : "";
    return html`<div class="step"><span class="sn" title="${step.name}">${step.name}</span>
      <span class="sd">${step.conclusion === "skipped" ? "skipped" : step.started_at ? formatDuration(e - s) : "—"}</span>
      <span class="wf"><i class="${tone}" style="left:${(((s - start) / span) * 100).toFixed(2)}%;width:${Math.max(0.6, ((e - s) / span) * 100).toFixed(2)}%"></i></span></div>`;
  })}</div>`;
}

// ---------- live builds (also served alone at /live for polling) ----------

export function liveSection(d: Pick<Collected, "runs" | "workflows" | "jobEstimates" | "now">) {
  const running = d.runs.filter((run) => run.status !== "completed");
  if (!running.length) {
    const last = d.runs.find((run) => run.status === "completed");
    return html`<div class="panel muted">No builds running.${last ? html` Last: <strong style="color:var(--text)">${last.workflow}</strong>
      ${last.conclusion === "success" ? "passed" : last.conclusion ?? "finished"} ${ago(d.now, last.updated_at)} in ${formatDuration(runDuration(last))}.` : ""}
      New builds appear here within seconds.</div>`;
  }
  return html`<div class="live">${running.map((run) => {
    const stats = d.workflows.find((w) => w.workflow === run.workflow);
    const expected = stats?.median;
    const elapsed = d.now - run.started_at;
    const over = expected !== undefined && elapsed > expected;
    const active = run.jobs.filter((job) => job.status !== "completed");
    return html`<div class="livecard${over ? " over" : ""}" data-run="${run.id}" data-start="${run.started_at}" data-expected="${expected ?? ""}">
      <div class="livetop">${badge(run)}<strong>${run.workflow}</strong><span class="chip">${run.branch}</span>
        <span class="eta" data-eta>${expected ? (over ? `${formatDuration(elapsed - expected)} over usual` : `~${formatDuration(expected - elapsed)} left`) : "First build: no estimate yet"}</span></div>
      <div class="progress${expected ? "" : " unknown"}"><i data-bar style="width:${expected ? Math.min(99, (elapsed / expected) * 100).toFixed(1) : 30}%"></i></div>
      <div class="mono" style="display:flex;gap:16px;flex-wrap:wrap">
        <span>Elapsed <b data-elapsed>${formatDuration(elapsed)}</b></span>
        <span>Usual ${formatDuration(expected)}${stats?.p90 ? ` · slow ${formatDuration(stats.p90)}` : ""}</span>
        <span>Expected done <b data-done>${expected ? new Date((run.started_at + expected) * 1000).toISOString().slice(11, 16) + " UTC" : "—"}</b></span>
        <span>Started by ${run.actor} · ${run.event}</span></div>
      <div style="margin-top:8px"><a href="${run.url}" target="_blank" rel="noopener">${run.title}</a></div>
      ${active.length || run.jobs.length ? html`<ul class="jobs">${(active.length ? active : run.jobs).map((job) => {
        const current = job.steps.find((s) => s.status === "in_progress");
        const done = job.steps.filter((s) => s.status === "completed").length;
        const typical = d.jobEstimates.get(`${run.workflow}/${job.name}`);
        return html`<li>${badge(job)}<span>${job.name}</span>
          <span class="muted">${current ? `step ${done + 1} of ${job.steps.length}: ${current.name}` : job.status === "queued" ? "waiting for a runner" : ""}</span>
          <span class="mono">${job.started_at ? formatDuration((job.completed_at ?? d.now) - job.started_at) : "—"}${typical ? ` / ~${formatDuration(typical)}` : ""}</span></li>`;
      })}</ul>` : ""}
    </div>`;
  })}</div>`;
}

// ---------- page ----------

const CF_DASH = "https://dash.cloudflare.com/20796cd3a0f5eb63e56d87b9224ad76b/workers/services/view/fridgely-api/production";

export function dashboard(d: Collected) {
  const o = overall(d.groups);
  const running = d.runs.filter((run) => run.status !== "completed");
  const cf = d.cloudflare.connected ? d.cloudflare : undefined;
  const banner = o.offline
    ? { tone: "major", icon: ICON.cross, title: `${o.worst.join(", ")} need${o.offline === 1 ? "s" : ""} attention`, text: "A service is failing. Details are in the sections below." }
    : o.degraded
      ? { tone: "minor", icon: ICON.warn, title: "Some services are degraded", text: `${o.degradedNames.join(", ")} ${o.degraded === 1 ? "is" : "are"} not fully healthy.` }
      : running.length
        ? { tone: "active", icon: ICON.clock, title: `${running.length === 1 ? "A build is" : `${running.length} builds are`} in progress`, text: "Everything else is operational. Follow it live below." }
        : { tone: "", icon: ICON.check, title: "All systems operational", text: "API, database, builds, deploys and the iPhone app are healthy." };

  const card = (label: string, value: number, tone: string, href: string) =>
    html`<a class="card" href="${href}"><span class="eyebrow">${label}</span><span class="num ${tone}">${value}</span></a>`;
  const stat = (label: string, value: H | string, note: H | string = "") =>
    html`<div class="card"><span class="eyebrow">${label}</span><span class="num">${value}</span>${note ? html`<span class="eyebrow">${note}</span>` : ""}</div>`;

  // Builds
  const completed = d.runs.filter((run) => run.status === "completed");
  const days14 = d.days.slice(-14);
  const last14 = days14.map((x) => x.day);
  const buildCharts = d.workflows.map((w) => {
    const recent = completed.filter((run) => run.workflow === w.workflow).slice(0, 30).reverse();
    if (!recent.length) return "";
    const color = (run: Run) => run.conclusion === "success" ? "var(--ok)" : run.conclusion === "cancelled" || run.conclusion === "skipped" ? "var(--none)" : "var(--major)";
    return html`<div class="panel"><div class="sechead" style="margin-bottom:8px"><strong>${w.workflow}</strong>
      <span class="eyebrow">last ${recent.length} runs · minutes</span></div>
      <div class="legend"><span><i style="background:var(--ok)"></i>Passed</span><span><i style="background:var(--major)"></i>Failed</span><span><i style="background:var(--none)"></i>Cancelled</span>
        ${w.median ? html`<span><i class="dash"></i>Typical ${formatDuration(w.median)}</span>` : ""}</div>
      ${chart(`dur-${w.workflow}`, recent.map((run) => new Date(run.created_at * 1000).toISOString().slice(5, 10)),
        [{ label: "Duration", color: "var(--ok)", values: recent.map((run) => runDuration(run) / 60) }],
        { decimals: true, format: (v) => (v >= 10 ? Math.round(v) : Math.round(v * 10) / 10).toString(), barColors: recent.map(color), median: w.median ? w.median / 60 : undefined,
          tips: recent.map((run) => `${run.title.slice(0, 80)}|${formatDuration(runDuration(run))} · ${run.conclusion} · ${run.branch} · ${when(run.created_at)}`) })}
    </div>`;
  });

  const deployLink = (at: number) => d.runs.find((run) => run.workflow === "Backend" && run.jobs.some((job) =>
    job.name.toLowerCase().includes("deploy") && job.completed_at && Math.abs(job.completed_at - at) < 300));

  return shell("Fridgely · Control panel", html`
<header class="top"><div class="wrap bar">
  <a class="brand" href="/">${ICON.brand}Fridgely</a>
  <nav class="main" aria-label="Sections">
    <a href="#overview" class="on">Overview</a><a href="#builds">Builds</a><a href="#deploys">Deploys</a>
    <a href="#traffic">Traffic</a><a href="#app">App</a><a href="#crashes">Crashes</a><a href="#errors">Errors</a></nav>
  <div class="right">
    <a class="navlink" href="https://github.com/${REPO}/actions" target="_blank" rel="noopener">GitHub ${ICON.ext}</a>
    <a class="navlink" href="${CF_DASH}" target="_blank" rel="noopener">Cloudflare ${ICON.ext}</a>
    <form method="post" action="/logout"><button>Sign out</button></form></div></div></header>

<main class="wrap" id="overview">
  <div class="head"><div><h1 class="page-title">Fridgely system status</h1>
    <p class="lede">Live view of the API, builds, deploys, traffic and app crashes for 1hrl.com.</p></div>
    <span class="eyebrow" style="display:flex;align-items:center;gap:8px"><span class="pulse t-ok" style="color:var(--ok)"></span>
      Updated <span id="updated">${new Date(d.now * 1000).toISOString().slice(11, 19)} UTC</span></span></div>

  <div class="banner ${banner.tone}">${banner.icon}<div><h2>${banner.title}</h2><p>${banner.text}</p></div></div>

  <div class="cards" role="group" aria-label="Service status">
    ${card("Operational", o.operational, "", "#services")}
    ${card("Degraded", o.degraded, o.degraded ? "t-minor" : "", "#services")}
    ${card("Offline", o.offline, o.offline ? "t-major" : "", "#services")}
    ${card("In progress", o.progress, o.progress ? "t-active" : "", "#live")}
  </div>

  <section class="block" id="live"><div class="sechead"><h2 class="section-title">Live builds</h2>
    <span class="eyebrow">Refreshes every 10 s · estimates use the median of the last 20 successful runs</span></div>
    <div id="live-body" data-running="${running.map((r) => r.id).join(",")}">${liveSection(d)}</div></section>

  <section class="block" id="services"><div class="sechead"><h2 class="section-title">Services</h2>
    <span class="eyebrow">Hover a day for details</span></div>
    <div class="groups">${d.groups.map(groupBlock)}</div></section>

  <section class="block" id="builds"><div class="sechead"><h2 class="section-title">Builds</h2>
    <span class="eyebrow">GitHub Actions · ${REPO} · last ${DAYS} days</span></div>
    ${d.githubConnected ? html`
    <div class="panel scroll"><table><tr><th>Workflow</th><th class="n">Runs</th><th class="n">Pass rate</th><th class="n">Typical</th><th class="n">Slow (p90)</th>
      <th class="n">Fastest</th><th class="n">Queue</th><th>Last result</th></tr>
      ${d.workflows.map((w) => {
        const decided = w.succeeded + w.failed;
        return html`<tr><td><strong>${w.workflow}</strong>${w.running.length ? html` <span class="badge b-running"><span class="pulse"></span>${w.running.length} running</span>` : ""}</td>
          <td class="n">${w.runs}</td><td class="n">${decided ? Math.round((w.succeeded / decided) * 100) + "%" : "—"}</td>
          <td class="n">${formatDuration(w.median)}</td><td class="n">${formatDuration(w.p90)}</td><td class="n">${formatDuration(w.fastest)}</td>
          <td class="n">${formatDuration(w.queue)}</td>
          <td>${w.lastFinished ? html`${badge(w.lastFinished)} <span class="muted">${ago(d.now, w.lastFinished.updated_at)}</span>` : "—"}</td></tr>`;
      })}</table></div>
    <div class="grid2" style="margin-top:16px">${buildCharts}</div>

    <h3 class="subtitle">Recent runs</h3>
    <div class="runs">${d.runs.slice(0, 60).map((run, index) => {
      const typical = d.workflows.find((w) => w.workflow === run.workflow)?.median;
      const duration = run.status === "completed" ? runDuration(run) : d.now - run.started_at;
      const delta = run.status === "completed" && typical && run.conclusion === "success" ? duration - typical : undefined;
      const queued = queueTime(run);
      return html`${index === 12 ? raw(`<details class="more"><summary class="moresum">Show ${Math.min(60, d.runs.length) - 12} older runs</summary>`) : ""}<details><summary>
        <span>${badge(run)}</span>
        <span style="min-width:0"><div class="title">${run.title}</div>
          <div class="sub">${run.workflow} · <span class="chip">${run.branch}</span> · ${run.event} · ${run.actor} · <span class="mono">${run.sha.slice(0, 7)}</span></div></span>
        <span class="c" title="${when(run.created_at)}">${ago(d.now, run.created_at)}</span>
        <span class="c hide-sm">${queued !== undefined ? `queued ${formatDuration(queued)}` : ""}</span>
        <span class="c hide-sm">${formatDuration(duration)}${delta !== undefined ? html` <span class="${delta > 60 ? "t-minor" : delta < -60 ? "t-ok" : ""}">${delta >= 0 ? "+" : "−"}${formatDuration(Math.abs(delta))}</span>` : ""}</span>
        <span class="c hide-sm"><a href="${run.url}" target="_blank" rel="noopener">#${String(run.id).slice(-6)} ${ICON.ext}</a></span>
      </summary><div class="runbody">
        <div class="mono muted">Started ${when(run.started_at)} · attempt ${run.attempt} · ${run.jobs.length} job${run.jobs.length === 1 ? "" : "s"}</div>
        ${run.jobs.length ? run.jobs.map((job) => html`<div class="job"><h4>${badge(job)} ${job.name}
          <span class="mono muted">${job.started_at ? formatDuration((job.completed_at ?? d.now) - job.started_at) : "not started"}${job.runner ? ` · ${job.runner}` : ""}</span></h4>
          ${job.steps.length ? steps(job, d.now) : html`<span class="muted">No step details.</span>`}</div>`)
        : html`<p class="muted">Job details arrive with the next webhook update.</p>`}
      </div></details>`;
    })}${d.runs.length > 12 ? raw("</details>") : ""}</div>

    ${d.commits.length ? html`<h3 class="subtitle">Recent commits</h3><div class="panel scroll"><table>
      <tr><th>Commit</th><th>Message</th><th>Branch</th><th>Author</th><th>When</th><th>Build</th></tr>
      ${d.commits.map((c) => {
        const run = d.runs.find((r) => r.sha === c.sha);
        return html`<tr><td><a class="mono" href="${c.url}" target="_blank" rel="noopener">${c.sha.slice(0, 7)}</a></td>
          <td>${c.message.split("\n")[0]}</td><td><span class="chip">${c.branch}</span></td><td>${c.author}</td>
          <td class="mono" title="${when(c.at)}">${ago(d.now, c.at)}</td><td>${run ? badge(run) : html`<span class="muted">—</span>`}</td></tr>`;
      })}</table></div>` : ""}
    ` : html`<div class="connect"><div><h3>Connect GitHub</h3>
      <p>Builds appear once the repository webhook to <code>https://stats.1hrl.com/hooks/github</code> is set up with the
      <code>GITHUB_WEBHOOK_SECRET</code> Worker secret.</p></div></div>`}
  </section>

  <section class="block" id="deploys"><div class="sechead"><h2 class="section-title">Deploys</h2>
    <span class="eyebrow">Cloudflare Workers · fridgely-api</span></div>
    ${cf ? html`<div class="cards">
      ${stat("Live version", cf.deployments[0]?.number ? `v${cf.deployments[0].number}` : "—", cf.deployments[0] ? ago(d.now, cf.deployments[0].at) : "")}
      ${stat("Deploys, 7 days", String(cf.deployments.filter((x) => d.now - x.at < 7 * 86400).length))}
      ${stat("Database size", cf.d1Size ? `${(cf.d1Size / 1024 / 1024).toFixed(2)}` : "—", html`MB · ${cf.d1Tables ?? "?"} tables`)}
    </div>
    <div class="panel scroll"><table><tr><th>When</th><th>Version</th><th>Change</th><th>Deployed by</th><th>Message</th></tr>
      ${cf.deployments.map((dep) => {
        const run = deployLink(dep.at);
        const change = { deployment: "Code deploy", secret: "Secret change", version_upload: "Code deploy", rollback: "Rollback" }[dep.trigger] ?? (dep.trigger || "Deploy");
        return html`<tr><td class="mono" title="${when(dep.at)}">${ago(d.now, dep.at)}</td>
          <td class="mono">${dep.number ? `v${dep.number}` : dep.version.slice(0, 8)}</td><td>${change}</td>
          <td>${run ? html`<a href="${run.url}" target="_blank" rel="noopener">GitHub Actions</a>` : html`${dep.source === "wrangler" ? "Wrangler CLI" : dep.source || "—"}`}
            <div class="muted" style="font-size:12px">${dep.author}</div></td>
          <td>${dep.message || run?.title || html`<span class="muted">—</span>`}</td></tr>`;
      })}</table></div>` : connectCloudflare(d.cloudflare.connected ? "" : d.cloudflare.reason)}
  </section>

  <section class="block" id="traffic"><div class="sechead"><h2 class="section-title">Traffic and performance</h2>
    <span class="eyebrow">Last 24 hours · Cloudflare analytics</span></div>
    ${cf ? (() => {
      const req = cf.hourly.reduce((s, h) => s + h.requests, 0), err = cf.hourly.reduce((s, h) => s + h.errors, 0);
      const weighted = (key: "cpuP50" | "cpuP99" | "wallP50" | "wallP99") => req ? cf.hourly.reduce((s, h) => s + h[key] * h.requests, 0) / req : 0;
      const ms = (v: number) => (v >= 1000 ? `${(v / 1000).toFixed(1)} s` : `${Math.round(v)} ms`);
      const zoneToday = cf.zone.at(-1);
      return html`<div class="cards">
        ${stat("Requests", req.toLocaleString("en"), `${Math.round(req / 24).toLocaleString("en")} / hour`)}
        ${stat("Error rate", req ? `${((err / req) * 100).toFixed(2)}%` : "0%", `${err} errors`)}
        ${stat("CPU time", ms(weighted("cpuP50")), `p99 ${ms(weighted("cpuP99"))}`)}
        ${stat("Response time", ms(weighted("wallP50")), `p99 ${ms(weighted("wallP99"))}`)}
        ${stat("Website visitors", zoneToday ? zoneToday.visitors.toLocaleString("en") : "—", zoneToday ? `${zoneToday.pageViews} page views today` : "")}
      </div>
      <div class="grid2">
        <div class="panel"><strong>Requests per hour</strong>
          ${chart("requests", cf.hourly.map((h) => h.hour.slice(11, 13) + "h"), [
            { label: "Successful", color: "var(--s1)", values: cf.hourly.map((h) => h.requests - h.errors) },
            { label: "Errors", color: "var(--major)", values: cf.hourly.map((h) => h.errors) }], { labelEvery: 4 })}</div>
        <div class="panel"><strong>Response time per hour, ms</strong>
          ${chart("latency", cf.hourly.map((h) => h.hour.slice(11, 13) + "h"), [
            { label: "Median", color: "var(--s1)", values: cf.hourly.map((h) => Math.round(h.wallP50)) }], { labelEvery: 4,
            tips: cf.hourly.map((h) => `${h.hour.slice(11, 16)} UTC|median ${ms(h.wallP50)} · p99 ${ms(h.wallP99)} · CPU ${ms(h.cpuP50)}`) })}</div>
        <div class="panel"><strong>Database queries per day</strong>
          ${chart("d1", last14.map((x) => x.slice(5)), [
            { label: "Reads", color: "var(--s1)", values: last14.map((x) => cf.d1.find((r) => r.date === x)?.reads ?? 0) },
            { label: "Writes", color: "var(--s2)", values: last14.map((x) => cf.d1.find((r) => r.date === x)?.writes ?? 0) }])}</div>
        <div class="panel"><strong>1hrl.com visitors per day</strong>
          ${chart("visitors", last14.map((x) => x.slice(5)), [
            { label: "Visitors", color: "var(--s1)", values: last14.map((x) => cf.zone.find((r) => r.date === x)?.visitors ?? 0) }],
            { tips: last14.map((x) => { const r = cf.zone.find((z) => z.date === x);
              return r ? `${x}|${r.visitors} visitors · ${r.pageViews} page views · ${r.requests} requests · ${r.threats} threats blocked` : `${x}|No visitors`; }) })}</div>
      </div>${cf.problems.length ? html`<p class="eyebrow">Partial data: ${cf.problems.join("; ")}</p>` : ""}`;
    })() : html`<p class="muted">Connect Cloudflare above to see traffic, latency and database load.</p>`}
  </section>

  <section class="block" id="app"><div class="sechead"><h2 class="section-title">iPhone app</h2>
    <span class="eyebrow">Anonymous daily opens · versions</span></div>
    <div class="cards">
      ${stat("Active today", String(d.totals.today))}
      ${stat("Active, 7 days", String(d.totals.week))}
      ${stat("Active, 30 days", String(d.totals.month))}
      ${stat("Signed-in accounts", String(d.totals.accounts))}
    </div>
    <div class="grid2">
      <div class="panel"><strong>Active installs per day</strong>
        ${chart("installs", days14.map((x) => x.day.slice(5)), [{ label: "Installs", color: "var(--s1)", values: days14.map((x) => x.installs) }])}</div>
      <div class="panel"><strong>App versions, 7 days</strong>
        ${d.versions.length ? html`<table><tr><th>Version</th><th class="n">Installs</th></tr>
          ${d.versions.map((v) => html`<tr><td class="mono">${v.app_version}</td><td class="n">${v.installs}</td></tr>`)}</table>`
        : html`<p class="muted">No app opens recorded yet. Each install reports once a day when opened.</p>`}</div>
    </div>
  </section>

  <section class="block" id="crashes"><div class="sechead"><h2 class="section-title">Crashes and hangs</h2>
    <span class="eyebrow">Apple MetricKit · delivered about once a day</span></div>
    <div class="cards">
      ${stat("Crash-free installs", d.totals.week ? `${(Math.max(0, 1 - d.totals.crashed_installs / d.totals.week) * 100).toFixed(1)}%` : "—", "7 days")}
      ${stat("Crashes, 24 h", String(d.totals.crashes_day))}
      ${stat("Hangs, 24 h", String(d.totals.hangs_day))}
    </div>
    <div class="panel"><strong>Crashes and hangs per day</strong>
      ${chart("diagnostics", days14.map((x) => x.day.slice(5)), [
        { label: "Crashes", color: "var(--s1)", values: days14.map((x) => x.crashes) },
        { label: "Hangs", color: "var(--s2)", values: days14.map((x) => x.hangs) }], { width: 1110 })}</div>
    <h3 class="subtitle">Top problems</h3>
    ${d.signatures.length ? html`<div class="panel scroll"><table><tr><th>Type</th><th>Where</th><th class="n">Reports</th><th class="n">Installs</th><th>Versions</th><th>Last seen</th></tr>
      ${d.signatures.map((s) => html`<tr><td>${badge({ status: "completed", conclusion: s.kind === "crash" ? "failure" : "neutral" })} ${s.kind}</td>
        <td><span class="mono">${s.signature}</span><details class="table"><summary>Latest report</summary><pre>${s.detail.slice(0, 8000)}</pre></details></td>
        <td class="n">${s.count}</td><td class="n">${s.installs}</td><td class="mono">${s.versions}</td><td class="mono">${ago(d.now, s.last)}</td></tr>`)}</table></div>`
    : html`<div class="panel muted">No crashes or hangs reported. iOS delivers MetricKit reports about once a day, the next time the app opens.</div>`}
  </section>

  <section class="block" id="errors"><div class="sechead"><h2 class="section-title">Server errors</h2>
    <span class="eyebrow">Unhandled API errors · kept 30 days</span></div>
    ${d.errors.length ? html`<div class="panel scroll"><table><tr><th>When</th><th>Request</th><th>Message</th></tr>
      ${d.errors.map((e) => html`<tr><td class="mono" title="${when(e.at)}">${ago(d.now, e.at)}</td><td class="mono">${e.method} ${e.path}</td><td>${e.message}</td></tr>`)}</table></div>`
    : html`<div class="panel muted">No server errors recorded.</div>`}
    <p class="eyebrow" style="margin-top:12px">Hourly job: ${d.cron ? `${ago(d.now, d.cron.at)} · ${d.cron.detail}` : "no run recorded yet"} · Database answered in ${d.dbMs} ms</p>
  </section>
</main>
<footer><div class="wrap">
  <a href="https://1hrl.com" target="_blank" rel="noopener">1hrl.com</a>
  <a href="https://github.com/${REPO}" target="_blank" rel="noopener">Repository</a>
  <a href="https://github.com/${REPO}/actions" target="_blank" rel="noopener">GitHub Actions</a>
  <a href="${CF_DASH}" target="_blank" rel="noopener">Worker</a>
  <a href="${CF_DASH.replace("/production", "/production/observability/logs")}" target="_blank" rel="noopener">Logs</a>
  <a href="https://1hrl.com/privacy" target="_blank" rel="noopener">Privacy</a>
</div></footer>`, CLIENT);
}

function connectCloudflare(reason: string) {
  return html`<div class="connect"><div><h3>Connect Cloudflare</h3>
    <p>Deploy history, traffic, latency and database load need a read-only Cloudflare token.
    ${reason && reason !== "missing" ? html`Last attempt failed: <code>${reason}</code>.` : ""}</p>
    <p>1. <a href="${TOKEN_URL}" target="_blank" rel="noopener">Create the read-only token</a> (prefilled, then <em>Continue to summary</em> → <em>Create token</em>).<br>
    2. In <code>backend/</code> run <code>npx wrangler secret put CF_STATS_TOKEN</code> and paste it.</p></div></div>`;
}

const CLIENT = `<script>
(()=>{const tip=document.getElementById("tip");
const show=(el,e)=>{const [a,b]=(el.dataset.tip||"").split("|");tip.innerHTML="";const t=document.createElement("b");t.textContent=a;tip.append(t);
 if(b){tip.append(document.createTextNode(b))}tip.style.display="block";
 const x=Math.min(e.clientX+14,innerWidth-tip.offsetWidth-8),y=e.clientY-tip.offsetHeight-12;tip.style.left=x+"px";tip.style.top=(y<8?e.clientY+18:y)+"px"};
document.addEventListener("mousemove",e=>{const el=e.target.closest&&e.target.closest("[data-tip]");if(el)show(el,e);else tip.style.display="none"});
const fmt=s=>{s=Math.max(0,Math.round(s));if(s<60)return s+"s";const h=Math.floor(s/3600),m=Math.floor(s%3600/60),r=s%60;return h?h+"h "+m+"m":m+"m "+String(r).padStart(2,"0")+"s"};
const tick=()=>{const now=Date.now()/1000;document.querySelectorAll(".livecard").forEach(c=>{const start=+c.dataset.start,exp=+c.dataset.expected||0,el=now-start;
 const e=c.querySelector("[data-elapsed]");if(e)e.textContent=fmt(el);if(!exp)return;
 const over=el>exp;c.classList.toggle("over",over);const eta=c.querySelector("[data-eta]");if(eta)eta.textContent=over?fmt(el-exp)+" over usual":"~"+fmt(exp-el)+" left";
 const bar=c.querySelector("[data-bar]");if(bar)bar.style.width=Math.min(99,el/exp*100).toFixed(1)+"%"})};
setInterval(tick,1000);tick();
const body=document.getElementById("live-body");
const poll=async()=>{try{const r=await fetch("/live",{headers:{accept:"application/json"},cache:"no-store"});if(r.status===401||r.redirected){location.reload();return}
 const j=await r.json();if(j.running!==body.dataset.running){location.reload();return}body.innerHTML=j.html;tick();
 document.getElementById("updated").textContent=new Date().toISOString().slice(11,19)+" UTC"}catch{}};
setInterval(poll,10000);setTimeout(()=>location.reload(),5*60*1000);
const links=[...document.querySelectorAll("nav.main a")],secs=links.map(a=>document.querySelector(a.getAttribute("href")));
addEventListener("scroll",()=>{let i=0;secs.forEach((s,k)=>{if(s&&s.getBoundingClientRect().top<120)i=k});links.forEach((a,k)=>a.classList.toggle("on",k===i))},{passive:true});
})();
</script>`;
