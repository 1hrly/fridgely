import { html, raw } from "hono/html";
import type { HtmlEscapedString } from "hono/utils/html";
import { TOKEN_URL } from "./cloudflare";
import { type Collected, type DayMark, type Group, type Level, type Service, DAYS, ago, formatDuration, overall } from "./data";
import { FONT_VERSION } from "./fonts";
import { type Job, type Run, REPO, queueTime, runDuration } from "./github";

type H = HtmlEscapedString | Promise<HtmlEscapedString>;

// Design system copied from the Cloudflare status page ("Kumo" tokens), without its branding or licensed fonts:
// - No cards, shadows or rounded containers. A 2px rule opens each group, a 1px hairline separates rows.
// - Two typefaces: Geist for names and titles, small grey Geist Mono for anything that reads as metadata.
// - Warm off-white surfaces. Color is reserved for status: the day bars, progress ticks and outcome marks.
// - Tight negative tracking on headings, 0.1 s transitions.
// The 90-day bar is one SVG: a repeating pattern paints the most common state, and only the other days get a rect.
const STYLE = raw(`<style>
@font-face{font-family:"Geist";font-style:normal;font-weight:400 600;font-display:swap;src:url(/fonts/${FONT_VERSION}/geist.woff2) format("woff2")}
@font-face{font-family:"Geist Mono";font-style:normal;font-weight:400 600;font-display:swap;src:url(/fonts/${FONT_VERSION}/geist-mono.woff2) format("woff2")}
:root{color-scheme:light dark;
--canvas:#fdfdfc;--base:#fff;--recessed:#f9f7f6;--fill:#f0ebe8;--interact:#d9d2ce;
--line:rgba(38,38,38,.1);--hairline:#f0f0f0;
--text-strong:#171717;--text:#262626;--text-subtle:#707070;--text-placeholder:#a1a1a1;--text-inactive:#d4d4d4;
--brand:#d04400;--brand-hover:#b33a00;--link:#c33d08;
--ok:#009966;--minor:#f0b100;--major:#ff6900;--outage:#fb2c36;--info:#2b7fff;
--ok-tint:#d0fae5;--warn-tint:#fef9c2;--danger-tint:#ffe2e2;--info-tint:#dbeafe;
--success-text:#006045;--warning-text:#894b00;--danger-text:#c10007;--info-text:#193cb8;
--s1:#8c8480;--s2:var(--interact);--header:rgba(255,255,255,.8);
--sans:"Geist",ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif;
--mono:"Geist Mono",ui-monospace,SFMono-Regular,Menlo,Consolas,monospace}
@media (prefers-color-scheme:dark){:root{
--canvas:#121110;--base:#171615;--recessed:#1d1b1a;--fill:#2b2725;--interact:#46403c;
--line:rgba(245,240,237,.13);--hairline:rgba(245,240,237,.07);
--text-strong:#fafafa;--text:#ededed;--text-subtle:#a1a1a1;--text-placeholder:#737373;--text-inactive:#525252;
--brand:#f05a1a;--brand-hover:#ff7a3d;--link:#ff8a4c;
--ok:#00bc7d;--minor:#fdc700;--major:#ff8904;--outage:#ff6467;--info:#51a2ff;
--ok-tint:rgba(0,153,102,.18);--warn-tint:rgba(240,177,0,.16);--danger-tint:rgba(251,44,54,.18);--info-tint:rgba(43,127,255,.2);
--success-text:#5ee9b5;--warning-text:#ffdf20;--danger-text:#ffa2a2;--info-text:#8ec5ff;
--s1:#8f8782;--s2:#4a4440;--header:rgba(23,22,21,.8)}}
*{box-sizing:border-box}html{scroll-padding-top:5rem}
body{margin:0;background:var(--canvas);color:var(--text);font:400 16px/24px var(--sans);-webkit-font-smoothing:antialiased}
a{color:var(--link);text-decoration:underline;text-underline-offset:.15em;text-decoration-thickness:.0625em;transition:color .1s}
a:hover{color:var(--brand-hover)}
:focus-visible{outline:2px solid var(--brand);outline-offset:2px}
.wrap{max-width:1200px;margin:0 auto;padding:0 16px}@media(min-width:640px){.wrap{padding:0 24px}}
header.top{position:sticky;top:0;z-index:40;border-bottom:1px solid var(--hairline);background:var(--header);backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px)}
.bar{display:flex;align-items:center;gap:8px;height:64px}
.brand{display:flex;align-items:center;gap:8px;color:var(--text);text-decoration:none;font-weight:500;font-size:16px;letter-spacing:-.4px;margin-right:16px}
.brand:hover{color:var(--text)}.brand svg{width:20px;height:20px}
nav.main{display:none;gap:2px;flex:1}@media(min-width:1024px){nav.main{display:flex}}
nav.main a,.navlink{display:inline-flex;align-items:center;gap:4px;border-radius:6px;padding:6px 10px;font-size:14px;line-height:20px;color:var(--text-subtle);text-decoration:none;white-space:nowrap;transition:color .1s,background-color .1s}
nav.main a:hover,.navlink:hover{color:var(--text);background:var(--recessed)}
nav.main a.on{color:var(--text);background:var(--fill)}
.right{margin-left:auto;display:flex;align-items:center;gap:2px}@media(max-width:639px){.right .navlink{display:none}}
.right form{margin:0}
.right button.text{font:400 14px/20px var(--sans);color:var(--text-subtle);background:none;border:0;border-radius:6px;padding:6px 10px;cursor:pointer;transition:color .1s,background-color .1s}
.right button.text:hover{background:var(--recessed);color:var(--text)}
.iconbtn{display:inline-grid;place-items:center;width:32px;height:32px;padding:0;border:0;border-radius:6px;background:none;color:var(--text-subtle);cursor:pointer;transition:color .1s,background-color .1s}
.iconbtn:hover{background:var(--recessed);color:var(--text)}.iconbtn svg{width:16px;height:16px}
.spin svg{animation:spin .5s ease-in-out infinite}@keyframes spin{to{transform:rotate(360deg)}}
main{padding:40px 0 64px}main>*,.head>div{min-width:0}
.head{display:flex;flex-direction:column;gap:12px;margin-bottom:40px}@media(min-width:640px){.head{flex-direction:row;align-items:flex-end;justify-content:space-between}}
.page-title{margin:0;font-size:36px;line-height:36px;font-weight:500;letter-spacing:-.9px;color:var(--text);text-wrap:balance}
@media(min-width:640px){.page-title{font-size:48px;line-height:48px;letter-spacing:-1.2px}}
.lede{margin:12px 0 0;color:var(--text-subtle);max-width:42rem;overflow-wrap:anywhere}
.eyebrow,.mono{font:400 12px/15px var(--mono);letter-spacing:-.24px;color:var(--text-subtle)}
.mono b,.eyebrow b{font-weight:500;color:var(--text)}
.status{display:flex;align-items:flex-start;gap:12px;padding:20px 16px;border-top:2px solid var(--line)}
.status svg{flex:none;width:24px;height:24px;margin-top:2px}
.status h2{margin:0;font-size:24px;line-height:28px;font-weight:500;letter-spacing:-.6px}
.status p{margin:4px 0 0;color:var(--text-subtle)}
.status.ok svg{color:var(--ok)}.status.minor svg{color:var(--minor)}.status.major svg{color:var(--outage)}.status.active svg{color:var(--info)}
.stats{display:flex;flex-wrap:wrap;overflow:hidden;border-top:2px solid var(--line);border-bottom:1px solid var(--hairline);margin-bottom:24px}
.status+.stats{border-top:1px solid var(--hairline);margin-bottom:64px}
.stat{flex:1 1 170px;display:flex;flex-direction:column;gap:10px;min-width:0;padding:16px;margin:-1px 0 0 -1px;border-left:1px solid var(--hairline);border-top:1px solid var(--hairline);color:inherit;text-decoration:none;transition:background-color .1s}
a.stat:hover{background:var(--recessed);color:inherit}
.num{font-size:36px;line-height:36px;font-weight:500;letter-spacing:-.9px;font-variant-numeric:tabular-nums;color:var(--text)}
.num small{font-size:16px;color:var(--text-subtle);font-weight:400;letter-spacing:0}
.t-ok{color:var(--success-text)}.t-minor{color:var(--warning-text)}.t-major{color:var(--danger-text)}.t-active{color:var(--info-text)}
section.block{margin:0 0 64px}
.sechead{display:flex;align-items:baseline;justify-content:space-between;gap:4px 16px;margin-bottom:16px;flex-wrap:wrap}
.sechead .eyebrow{overflow-wrap:anywhere}
.section-title{margin:0;font-size:24px;line-height:28px;font-weight:500;letter-spacing:-.6px}
.subtitle,.ctitle{margin:40px 0 12px;font-size:16px;line-height:20px;font-weight:500;letter-spacing:-.4px}.ctitle{margin:0}
.muted{color:var(--text-subtle)}
.groups{display:grid;gap:16px}
.groups>details{border-top:2px solid var(--line)}
.groups summary{display:flex;align-items:center;gap:8px;padding:16px;cursor:pointer;list-style:none;border-bottom:2px solid var(--line);transition:background-color .1s}
.groups details:not([open])>summary{border-bottom-color:transparent}
.groups summary::-webkit-details-marker{display:none}.groups summary:hover{background:var(--recessed)}
.groups summary h2{margin:0;font-size:16px;line-height:20px;font-weight:500;letter-spacing:-.4px}
.groups summary .eyebrow{margin-left:auto;text-align:right}
.chev{width:16px;height:16px;flex:none;color:var(--text-subtle);transition:transform .1s}details[open]>summary .chev{transform:rotate(90deg)}
.rows>div{display:flex;flex-direction:column;gap:6px;min-width:0;padding:12px 16px;border-bottom:1px solid var(--hairline)}
.rowtop{display:flex;align-items:center;gap:8px;min-width:0}
.rowtop a,.rowtop span.name{display:flex;align-items:center;gap:8px;font-size:16px;line-height:24px;font-weight:500;color:var(--text);text-decoration:none;min-width:0}
.rowtop a:hover{color:var(--link)}
.state{margin-left:auto;font:400 12px/15px var(--mono);letter-spacing:-.24px;color:var(--text-subtle);text-align:right}
.plus{flex:none;display:inline-grid;place-items:center;width:24px;height:24px;margin-right:-4px;padding:0;border:0;border-radius:4px;background:none;color:var(--text-subtle);cursor:pointer;transition:color .1s,background-color .1s}
.plus:hover{background:var(--fill);color:var(--text)}.plus svg{width:14px;height:14px;transition:transform .1s}.plus[aria-expanded=true] svg{transform:rotate(45deg)}
.icon{width:16px;height:16px;flex:none}
.icon.operational{color:var(--text-inactive)}.icon.degraded{color:var(--minor)}.icon.offline{color:var(--outage)}.icon.progress{color:var(--info)}
.tlwrap{overflow:hidden}.tl{display:block;width:100%;height:20px}
.tltrack{width:300%;margin-left:-200%}.d90{display:none}@media(min-width:640px){.tltrack{width:100%;margin-left:0}.d90{display:inline}.d30{display:none}}
.tl .ok{fill:var(--ok)}.tl .minor{fill:var(--minor)}.tl .major{fill:var(--major)}.tl .outage{fill:var(--outage)}.tl .active{fill:var(--info)}.tl .none{fill:var(--fill)}
.tl .cur{fill:var(--text-strong);opacity:0;pointer-events:none}.tl:hover .cur{opacity:.3}
.tlfoot{display:flex;justify-content:space-between;gap:12px;font:400 12px/15px var(--mono);letter-spacing:-.24px;color:var(--text-subtle)}
.issues{padding:6px 0 2px;font-size:14px;line-height:20px}.issues ul{margin:0;padding:0;list-style:none;display:grid;gap:6px}
.issues li{display:grid;grid-template-columns:12px 64px minmax(0,1fr);gap:8px;align-items:center}.issues p{margin:0;color:var(--text-subtle)}
.mark{display:inline-block;width:4px;height:14px;border-radius:1px;background:var(--text-placeholder);flex:none}
.mark.ok,.mark.success{background:var(--ok)}.mark.minor{background:var(--minor)}.mark.major{background:var(--major)}.mark.failure,.mark.outage{background:var(--outage)}
.mark.active,.mark.running{background:var(--info)}.mark.none,.mark.cancelled{background:var(--interact)}
.st{display:inline-flex;align-items:center;gap:6px;vertical-align:middle;font:500 12px/16px var(--mono);letter-spacing:-.24px;color:var(--text);white-space:nowrap}
.mark.running{animation:blink 1s ease-in-out infinite}@keyframes blink{50%{opacity:.3}}
.live{border-top:2px solid var(--line)}
.liverow{min-width:0;padding:16px;border-bottom:1px solid var(--hairline)}
.livetop{display:flex;align-items:center;gap:8px 12px;flex-wrap:wrap}.livetop strong{font-size:16px;line-height:24px;font-weight:500;letter-spacing:-.4px}
.livetop .eta{margin-left:auto;font:400 12px/15px var(--mono);letter-spacing:-.24px;color:var(--text)}
.prog{display:block;width:100%;height:20px;margin:12px 0}
.prog .track{fill:var(--fill)}.prog .done{fill:var(--info)}.over .prog .done{fill:var(--minor)}
.prog .sweep{animation:sweep 1.8s steps(117) infinite}@keyframes sweep{from{transform:translateX(-108px)}to{transform:translateX(360px)}}
.livemeta{display:flex;gap:4px 16px;flex-wrap:wrap}
.livetitle{margin-top:8px;font-size:14px;line-height:20px}
.jobs{margin:12px 0 0;padding:12px 0 0;border-top:1px solid var(--hairline);list-style:none;display:grid;gap:6px;font-size:14px;line-height:20px}
.jobs li{display:flex;gap:8px 12px;align-items:center;flex-wrap:wrap}.jobs li .mono{margin-left:auto}
.tbl{border-top:2px solid var(--line);overflow-x:auto}
table{width:100%;border-collapse:collapse;font-size:14px;line-height:20px;font-variant-numeric:tabular-nums}
th{text-align:left;font:400 12px/15px var(--mono);letter-spacing:-.24px;color:var(--text-subtle);padding:12px 16px;border-bottom:1px solid var(--line);white-space:nowrap}
td{padding:12px 16px;border-bottom:1px solid var(--hairline);vertical-align:top}
td.n,th.n{text-align:right}td strong{font-weight:500}
.grid2{display:grid;gap:24px;grid-template-columns:minmax(0,1fr)}@media(min-width:900px){.grid2{grid-template-columns:repeat(2,minmax(0,1fr))}}
.chartbox{min-width:0;border-top:2px solid var(--line);padding:16px 0 0}.chartbox>.sechead{margin-bottom:12px}
.chartbox table{margin-top:-4px}
.stats+.grid2,.stats+.chartbox,.stats+.tbl{margin-top:40px}
.runs{border-top:2px solid var(--line)}
.runs details{border-bottom:1px solid var(--hairline)}.runs details.older{border:0}
.runs summary.olderhead{display:block;padding:12px 16px;color:var(--link);font-size:14px;line-height:20px}details.older[open]>summary.olderhead{display:none}
.runs summary{display:grid;grid-template-columns:88px minmax(0,1fr) auto;gap:4px 16px;padding:12px 16px;cursor:pointer;list-style:none;align-items:start;transition:background-color .1s}
.runs summary::-webkit-details-marker{display:none}.runs summary:hover{background:var(--recessed)}
@media(min-width:900px){.runs summary{grid-template-columns:88px minmax(0,1fr) 120px 110px 120px 110px}}
.runs .title{font-size:14px;line-height:20px;font-weight:500;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.runs .sub{color:var(--text-subtle);font-size:12px;line-height:16px;margin-top:4px}
.runs .c{font:400 12px/20px var(--mono);color:var(--text-subtle);letter-spacing:-.24px}
.runs .hide-sm{display:none}@media(min-width:900px){.runs .hide-sm{display:block}}
.runbody{padding:4px 16px 20px 120px;font-size:14px;line-height:20px}@media(max-width:899px){.runbody{padding-left:16px}}
.job{margin-top:16px}.job h4{margin:0 0 8px;font-size:14px;line-height:20px;font-weight:500;display:flex;gap:8px 12px;align-items:center;flex-wrap:wrap}
.steps{display:grid;gap:4px}
.step{display:grid;grid-template-columns:minmax(0,1fr) 70px 160px;gap:12px;align-items:center;font-size:12px;line-height:16px}
.step .sn{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:var(--text-subtle)}.step .sd{font:12px var(--mono);letter-spacing:-.24px;text-align:right}
.wf{height:8px;background:var(--fill);border-radius:1px;position:relative}.wf>i{position:absolute;top:0;bottom:0;border-radius:1px;background:var(--s1)}
.wf>i.failure{background:var(--outage)}.wf>i.running{background:var(--info)}
.legend{display:flex;gap:6px 16px;flex-wrap:wrap;font:400 12px/15px var(--mono);letter-spacing:-.24px;color:var(--text-subtle);margin:0 0 12px}
.legend span{display:inline-flex;align-items:center;gap:6px}
.legend i{display:inline-block;width:4px;height:12px;border-radius:1px}
.legend i.dash{height:0;width:14px;border-top:1.5px dashed var(--text-subtle);border-radius:0}
svg.chart{display:block;width:100%;height:auto;overflow:visible}
svg.chart text{fill:var(--text-subtle);font:11px var(--mono)}svg.chart .grid{stroke:var(--hairline)}svg.chart .base{stroke:var(--line)}
svg.chart .med{stroke:var(--text-subtle);stroke-dasharray:3 3}
details.table summary{cursor:pointer;font:400 12px/15px var(--mono);letter-spacing:-.24px;color:var(--text-subtle);margin-top:8px;transition:color .1s}details.table summary:hover{color:var(--text)}
details.table[open]{margin-bottom:8px}
pre{white-space:pre-wrap;word-break:break-all;font:11px/1.45 var(--mono);max-height:22rem;overflow:auto;background:var(--recessed);border-left:2px solid var(--line);padding:12px;margin:8px 0 0}
.empty,.connect{border-top:2px solid var(--line);border-bottom:1px solid var(--hairline);padding:16px;font-size:14px;line-height:20px;color:var(--text-subtle)}
.empty strong{font-weight:500;color:var(--text)}
.connect h3{margin:0 0 4px;font-size:16px;line-height:24px;font-weight:500;letter-spacing:-.4px;color:var(--text)}.connect p{margin:0 0 8px;max-width:44rem}
code,.chip{font:400 12px/16px var(--mono);letter-spacing:-.24px;background:var(--fill);color:var(--text);border-radius:4px;padding:2px 6px;white-space:nowrap}
.footnote{margin:12px 0 0}
.tip{position:fixed;z-index:60;pointer-events:none;background:var(--text-strong);color:var(--canvas);padding:6px 8px;border-radius:4px;font:400 12px/16px var(--mono);letter-spacing:-.24px;max-width:320px;display:none}
.tip b{display:block;font:500 13px/18px var(--sans);letter-spacing:-.1px}
footer{border-top:1px solid var(--hairline);padding:24px 0}footer .wrap{display:flex;flex-wrap:wrap;gap:8px 24px;font:400 12px/15px var(--mono);letter-spacing:-.24px}
footer a{color:var(--text-subtle);text-decoration:none}footer a:hover{color:var(--text)}
.login{max-width:380px;margin:14vh auto 0;border-top:2px solid var(--line);padding:24px 0}
.login .brand{margin:0 0 24px}.login .section-title{margin:0 0 4px}.login p{margin:0 0 20px;color:var(--text-subtle);font-size:14px;line-height:20px}
.login input{display:block;width:100%;font:400 16px/24px var(--sans);border:1px solid var(--line);border-radius:6px;background:var(--base);color:var(--text);height:40px;padding:0 12px;margin:8px 0 16px;transition:border-color .1s}
.login input:hover{border-color:var(--interact)}.login input:focus{outline:2px solid var(--brand);outline-offset:-1px}
.btn{display:inline-flex;align-items:center;height:36px;padding:0 16px;border:0;border-radius:6px;background:var(--brand);color:#fff;font:500 14px/20px var(--sans);cursor:pointer;transition:background-color .1s}
.btn:hover{background:var(--brand-hover)}
@media(prefers-reduced-motion:reduce){*{transition:none!important}.spin svg,.mark.running,.prog .sweep{animation:none}}
</style>`);

const ICON = {
  brand: raw(`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" aria-hidden="true"><rect x="5" y="2.5" width="14" height="19" rx="3"/><path d="M5 9.5h14M8.5 5.5v2M8.5 12.5v3"/></svg>`),
  operational: raw(`<svg class="icon operational" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><path d="M4.8 8.2l2.1 2.1 4.3-4.5" fill="none" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  degraded: raw(`<svg class="icon degraded" viewBox="0 0 16 16" aria-hidden="true"><path d="M8 1.5l7 12.5H1z" fill="currentColor"/><path d="M8 6v3.6" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round"/><circle cx="8" cy="11.7" r=".9" fill="var(--base)"/></svg>`),
  offline: raw(`<svg class="icon offline" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><path d="M5.5 5.5l5 5M10.5 5.5l-5 5" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round"/></svg>`),
  progress: raw(`<svg class="icon progress" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><path d="M8 4.5V8l2.4 1.6" fill="none" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  check: raw(`<svg viewBox="0 0 28 28" aria-hidden="true"><circle cx="14" cy="14" r="13" fill="currentColor"/><path d="M8.5 14.4l3.7 3.7 7.3-7.7" fill="none" stroke="var(--canvas)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  warn: raw(`<svg viewBox="0 0 28 28" aria-hidden="true"><path d="M14 2.5l12.5 22h-25z" fill="currentColor"/><path d="M14 10.5v6.5" stroke="var(--canvas)" stroke-width="2.2" stroke-linecap="round"/><circle cx="14" cy="20.6" r="1.4" fill="var(--canvas)"/></svg>`),
  cross: raw(`<svg viewBox="0 0 28 28" aria-hidden="true"><circle cx="14" cy="14" r="13" fill="currentColor"/><path d="M9.5 9.5l9 9M18.5 9.5l-9 9" stroke="var(--canvas)" stroke-width="2.2" stroke-linecap="round"/></svg>`),
  clock: raw(`<svg viewBox="0 0 28 28" aria-hidden="true"><circle cx="14" cy="14" r="13" fill="currentColor"/><path d="M14 7.5V14l4.5 3" fill="none" stroke="var(--canvas)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  chevron: raw(`<svg class="chev" viewBox="0 0 16 16" aria-hidden="true"><path d="M6 3.5L10.5 8 6 12.5" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  plus: raw(`<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M8 2.5v11M2.5 8h11" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/></svg>`),
  refresh: raw(`<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M13.25 8A5.25 5.25 0 1 1 11.7 4.3"/><path d="M13.25 2.25V5.5H10"/></svg>`),
  ext: raw(`<svg viewBox="0 0 12 12" width="10" height="10" aria-hidden="true"><path d="M4.5 2.5h5v5M9.5 2.5L3 9" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"/></svg>`),
};

/** Escapes text placed inside raw SVG strings. */
const esc = (value: string) => value.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);
const when = (at: number) => new Date(at * 1000).toISOString().replace("T", " ").slice(0, 16) + " UTC";
const shortDate = (iso: string) => new Date(iso + "T00:00:00Z").toLocaleDateString("en", { month: "short", day: "numeric", timeZone: "UTC" });

// Pattern ids only need to be unique within one page.
let uid = 0;
const nextId = () => `p${(++uid).toString(36)}`;
/** One day per 4 user units: a 3-wide bar and a 1-wide gap, so 90 days span 359. */
const PITCH = 4;
const tick = (id: string, cls: string) =>
  `<pattern id="${id}" width="${PITCH}" height="16" patternUnits="userSpaceOnUse"><rect width="3" height="16" rx="1" class="${cls}"/></pattern>`;

export const shell = (title: string, body: H, script = "") => html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>${title}</title>
<link rel="preload" href="/fonts/${FONT_VERSION}/geist.woff2" as="font" type="font/woff2" crossorigin>
<link rel="preload" href="/fonts/${FONT_VERSION}/geist-mono.woff2" as="font" type="font/woff2" crossorigin>${STYLE}</head><body>${body}
<div class="tip" id="tip" role="tooltip"></div>${raw(script)}</body></html>`;

export const setupPage = () => shell("Fridgely · Control panel", html`<main class="wrap"><div class="login">
  <div class="brand">${ICON.brand} Fridgely</div>
  <h1 class="section-title">Control panel</h1>
  <p>The panel is locked until a password is set. In <code>backend/</code> run
  <code>npx wrangler secret put STATS_PASSWORD</code> and choose a password.</p></div></main>`);

export const loginPage = (failed: boolean) => shell("Sign in · Fridgely control panel", html`<main class="wrap"><form class="login" method="post" action="/login">
  <div class="brand">${ICON.brand} Fridgely</div>
  <h1 class="section-title">Control panel</h1>
  <p>Builds, deploys, traffic and crashes in one place.</p>
  ${failed ? html`<p class="t-major">Wrong password. Try again.</p>` : ""}
  <label class="eyebrow">Password<input type="password" name="password" required autofocus autocomplete="current-password"></label>
  <button class="btn" type="submit">Sign in</button></form></main>`);

// ---------- pieces ----------

function timeline(history: DayMark[], label: string) {
  // Paint the most common state with a repeating pattern, then draw a rect only for the days that differ.
  const counts = new Map<Level, number>();
  for (const mark of history) counts.set(mark.level, (counts.get(mark.level) ?? 0) + 1);
  const base = [...counts].sort((a, b) => b[1] - a[1])[0]?.[0] ?? "none";
  const id = nextId(), width = history.length * PITCH - 1;
  let bars = `<defs>${tick(id, base)}</defs><rect width="${width}" height="16" fill="url(#${id})"/>`;
  history.forEach((mark, i) => {
    if (mark.level !== base) bars += `<rect x="${i * PITCH}" width="3" height="16" rx="1" class="${mark.level}"/>`;
  });
  bars += `<rect class="cur" width="3" height="16" rx="1"/>`;
  const problems = history.filter((m) => m.level === "major" || m.level === "minor").length;
  const healthy = history.filter((m) => m.level === "ok").length, known = history.filter((m) => m.level !== "none").length;
  return html`<div class="tlwrap"><div class="tltrack"><svg class="tl" viewBox="0 0 ${width} 16" preserveAspectRatio="none" role="img"
    aria-label="${DAYS}-day history for ${label}: ${problems} day${problems === 1 ? "" : "s"} with problems"
    data-end="${history.at(-1)?.date ?? ""}" data-notes="${JSON.stringify(history.map((m) => m.note))}">${raw(bars)}</svg></div></div>
    <div class="tlfoot"><span><span class="d90">${DAYS} days ago</span><span class="d30">30 days ago</span></span>
      <span>${known ? `${Math.round((healthy / known) * 100)}% of recorded days healthy` : "No data yet"}</span><span>Today</span></div>`;
}

function serviceRow(service: Service) {
  const name = html`${ICON[service.status]}<span>${service.name}</span>`;
  const tone = service.status === "operational" ? "" : service.status === "degraded" ? "t-minor" : service.status === "offline" ? "t-major" : "t-active";
  const panel = nextId();
  const problems = service.history.filter((m) => m.level === "major" || m.level === "minor").reverse().slice(0, 8);
  return html`<div><div class="rowtop">
      ${service.link ? html`<a href="${service.link}" target="_blank" rel="noopener">${name}</a>`
        : service.anchor ? html`<a href="#${service.anchor}">${name}</a>` : html`<span class="name">${name}</span>`}
      <span class="state ${tone}">${service.detail}</span>
      <button class="plus" type="button" aria-expanded="false" aria-controls="${panel}" aria-label="Days with problems for ${service.name}">${ICON.plus}</button></div>
    ${timeline(service.history, service.name)}
    <div class="issues" id="${panel}" hidden>${problems.length
      ? html`<ul>${problems.map((m) => html`<li><i class="mark ${m.level}"></i><span class="eyebrow">${shortDate(m.date)}</span><span>${m.note}</span></li>`)}</ul>`
      : html`<p>No days with problems in the last ${DAYS} days.</p>`}</div></div>`;
}

function groupBlock(group: Group) {
  return html`<details open><summary>${ICON.chevron}<h2>${group.name}</h2>
    <span class="eyebrow">${group.services.length} service${group.services.length === 1 ? "" : "s"} · ${group.source}</span>
    <button class="plus" type="button" data-all aria-expanded="false" aria-label="Days with problems for every ${group.name} service">${ICON.plus}</button></summary>
    <div class="rows">${group.services.map(serviceRow)}</div></details>`;
}

type Series = { label: string; color: string; values: number[] };
type ChartOptions = { format?: (v: number) => string; barColors?: string[]; tips?: string[]; median?: number; height?: number; labelEvery?: number;
  /** Rendered width in CSS pixels, so text stays 11 px: 540 for half-width blocks, 1150 for full width. */ width?: number; decimals?: boolean };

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
      const h = Math.max(1, y0 - y1 - gap), r = k === visible.length - 1 ? Math.min(2, h / 2, bar / 2) : 0;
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
    <details class="table"><summary>Show as table</summary><div class="tbl"><table><tr><th></th>${series.map((s) => html`<th class="n">${s.label}</th>`)}</tr>
    ${labels.map((label, i) => ({ label, i })).reverse().map(({ label, i }) => html`<tr><td>${label}</td>${series.map((s) => html`<td class="n">${format(s.values[i] ?? 0)}</td>`)}</tr>`)}
    </table></div></details>`;
}

/** Outcome of a run or job: a small status bar in the outcome color beside a mono label. */
const badge = (run: { status: string; conclusion: string | null }) => {
  if (run.status !== "completed") {
    return run.status === "in_progress" ? html`<span class="st"><i class="mark running"></i>Running</span>` : html`<span class="st"><i class="mark"></i>Queued</span>`;
  }
  const c = run.conclusion ?? "neutral";
  const label = { success: "Passed", failure: "Failed", cancelled: "Cancelled", skipped: "Skipped", timed_out: "Timed out", action_required: "Needs action", startup_failure: "Failed", stale: "No update" }[c] ?? c;
  const tone = c === "success" ? "success" : ["failure", "timed_out", "startup_failure"].includes(c) ? "failure" : ["cancelled", "skipped"].includes(c) ? "cancelled" : "";
  return html`<span class="st"><i class="mark ${tone}"></i>${label}</span>`;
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

/** Build progress drawn like the day bars: 90 ticks, filled up to the expected finish, or a sweep when there is no estimate. */
function progress(key: number, fraction: number | undefined) {
  const track = `pt${key}`, done = `pd${key}`;
  const fill = fraction === undefined
    ? `<rect class="sweep" width="108" height="16" fill="url(#${done})"/>`
    : `<rect data-bar width="${Math.round(Math.min(0.99, fraction) * 90) * PITCH}" height="16" fill="url(#${done})"/>`;
  return raw(`<svg class="prog" viewBox="0 0 359 16" preserveAspectRatio="none" aria-hidden="true"><defs>${tick(track, "track")}${tick(done, "done")}</defs>`
    + `<rect width="359" height="16" fill="url(#${track})"/>${fill}</svg>`);
}

// ---------- live builds (also served alone at /live for polling) ----------

export function liveSection(d: Pick<Collected, "runs" | "workflows" | "jobEstimates" | "now">) {
  const running = d.runs.filter((run) => run.status !== "completed");
  if (!running.length) {
    const last = d.runs.find((run) => run.status === "completed");
    return html`<div class="empty">No builds running.${last ? html` Last: <strong>${last.workflow}</strong>
      ${last.conclusion === "success" ? "passed" : last.conclusion ?? "finished"} ${ago(d.now, last.updated_at)} in ${formatDuration(runDuration(last))}.` : ""}
      New builds appear here within seconds.</div>`;
  }
  return html`<div class="live">${running.map((run) => {
    const stats = d.workflows.find((w) => w.workflow === run.workflow);
    const expected = stats?.median;
    const elapsed = d.now - run.started_at;
    const over = expected !== undefined && elapsed > expected;
    const active = run.jobs.filter((job) => job.status !== "completed");
    return html`<div class="liverow${over ? " over" : ""}" data-run="${run.id}" data-start="${run.started_at}" data-expected="${expected ?? ""}">
      <div class="livetop">${badge(run)}<strong>${run.workflow}</strong><span class="chip">${run.branch}</span>
        <span class="eta" data-eta>${expected ? (over ? `${formatDuration(elapsed - expected)} over usual` : `~${formatDuration(expected - elapsed)} left`) : "First build: no estimate yet"}</span></div>
      ${progress(run.id, expected ? elapsed / expected : undefined)}
      <div class="mono livemeta">
        <span>Elapsed <b data-elapsed>${formatDuration(elapsed)}</b></span>
        <span>Usual ${formatDuration(expected)}${stats?.p90 ? ` · slow ${formatDuration(stats.p90)}` : ""}</span>
        <span>Expected done <b data-done>${expected ? new Date((run.started_at + expected) * 1000).toISOString().slice(11, 16) + " UTC" : "—"}</b></span>
        <span>Started by ${run.actor} · ${run.event}</span></div>
      <div class="livetitle"><a href="${run.url}" target="_blank" rel="noopener">${run.title}</a></div>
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
        : { tone: "ok", icon: ICON.check, title: "All systems operational", text: "API, database, builds, deploys and the iPhone app are healthy." };

  const counter = (label: string, value: number, tone: string, href: string) =>
    html`<a class="stat" href="${href}"><span class="eyebrow">${label}</span><span class="num ${tone}">${value}</span></a>`;
  const stat = (label: string, value: H | string, note: H | string = "") =>
    html`<div class="stat"><span class="eyebrow">${label}</span><span class="num">${value}</span>${note ? html`<span class="eyebrow">${note}</span>` : ""}</div>`;
  const box = (title: string, meta: H | string, body: H | string) =>
    html`<div class="chartbox"><div class="sechead"><h3 class="ctitle">${title}</h3>${meta ? html`<span class="eyebrow">${meta}</span>` : ""}</div>${body}</div>`;

  // Builds
  const completed = d.runs.filter((run) => run.status === "completed");
  const days14 = d.days.slice(-14);
  const last14 = days14.map((x) => x.day);
  const buildCharts = d.workflows.map((w) => {
    const recent = completed.filter((run) => run.workflow === w.workflow).slice(0, 30).reverse();
    if (!recent.length) return "";
    const color = (run: Run) => run.conclusion === "success" ? "var(--ok)" : run.conclusion === "cancelled" || run.conclusion === "skipped" ? "var(--interact)" : "var(--outage)";
    return box(w.workflow, `last ${recent.length} runs · minutes`, html`
      <div class="legend"><span><i style="background:var(--ok)"></i>Passed</span><span><i style="background:var(--outage)"></i>Failed</span><span><i style="background:var(--interact)"></i>Cancelled</span>
        ${w.median ? html`<span><i class="dash"></i>Typical ${formatDuration(w.median)}</span>` : ""}</div>
      ${chart(`dur-${w.workflow}`, recent.map((run) => new Date(run.created_at * 1000).toISOString().slice(5, 10)),
        [{ label: "Duration", color: "var(--ok)", values: recent.map((run) => runDuration(run) / 60) }],
        { decimals: true, format: (v) => (v >= 10 ? Math.round(v) : Math.round(v * 10) / 10).toString(), barColors: recent.map(color), median: w.median ? w.median / 60 : undefined,
          tips: recent.map((run) => `${run.title.slice(0, 80)}|${formatDuration(runDuration(run))} · ${run.conclusion} · ${run.branch} · ${when(run.created_at)}`) })}`);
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
    <button class="iconbtn" id="refresh" type="button" aria-label="Refresh now" title="Refresh now">${ICON.refresh}</button>
    <form method="post" action="/logout"><button class="text">Sign out</button></form></div></div></header>

<main class="wrap" id="overview">
  <div class="head"><div><h1 class="page-title">Fridgely system status</h1>
    <p class="lede">Live view of the API, builds, deploys, traffic and app crashes for 1hrl.com.</p></div>
    <span class="eyebrow">Updated <span id="updated">${new Date(d.now * 1000).toISOString().slice(11, 19)} UTC</span></span></div>

  <div class="status ${banner.tone}">${banner.icon}<div><h2>${banner.title}</h2><p>${banner.text}</p></div></div>
  <div class="stats" role="group" aria-label="Service status">
    ${counter("Operational", o.operational, "", "#services")}
    ${counter("Degraded", o.degraded, o.degraded ? "t-minor" : "", "#services")}
    ${counter("Offline", o.offline, o.offline ? "t-major" : "", "#services")}
    ${counter("In progress", o.progress, o.progress ? "t-active" : "", "#live")}
  </div>

  <section class="block" id="live"><div class="sechead"><h2 class="section-title">Live builds</h2>
    <span class="eyebrow">Refreshes every 10 s · estimates use the median of the last 20 successful runs</span></div>
    <div id="live-body" data-running="${running.map((r) => r.id).join(",")}">${liveSection(d)}</div></section>

  <section class="block" id="services"><div class="sechead"><h2 class="section-title">Services</h2>
    <span class="eyebrow">Hover a day for details · + lists the days with problems</span></div>
    <div class="groups">${d.groups.map(groupBlock)}</div></section>

  <section class="block" id="builds"><div class="sechead"><h2 class="section-title">Builds</h2>
    <span class="eyebrow">GitHub Actions · ${REPO} · last ${DAYS} days</span></div>
    ${d.githubConnected ? html`
    <div class="tbl"><table><tr><th>Workflow</th><th class="n">Runs</th><th class="n">Pass rate</th><th class="n">Typical</th><th class="n">Slow (p90)</th>
      <th class="n">Fastest</th><th class="n">Queue</th><th>Last result</th></tr>
      ${d.workflows.map((w) => {
        const decided = w.succeeded + w.failed;
        return html`<tr><td><strong>${w.workflow}</strong>${w.running.length ? html` <span class="st"><i class="mark running"></i>${w.running.length} running</span>` : ""}</td>
          <td class="n">${w.runs}</td><td class="n">${decided ? Math.round((w.succeeded / decided) * 100) + "%" : "—"}</td>
          <td class="n">${formatDuration(w.median)}</td><td class="n">${formatDuration(w.p90)}</td><td class="n">${formatDuration(w.fastest)}</td>
          <td class="n">${formatDuration(w.queue)}</td>
          <td>${w.lastFinished ? html`${badge(w.lastFinished)} <span class="mono">${ago(d.now, w.lastFinished.updated_at)}</span>` : "—"}</td></tr>`;
      })}</table></div>
    <div class="grid2" style="margin-top:40px">${buildCharts}</div>

    <h3 class="subtitle">Recent runs</h3>
    <div class="runs">${d.runs.slice(0, 60).map((run, index) => {
      const typical = d.workflows.find((w) => w.workflow === run.workflow)?.median;
      const duration = run.status === "completed" ? runDuration(run) : d.now - run.started_at;
      const delta = run.status === "completed" && typical && run.conclusion === "success" ? duration - typical : undefined;
      const queued = queueTime(run);
      return html`${index === 12 ? raw(`<details class="older"><summary class="olderhead">Show ${Math.min(60, d.runs.length) - 12} older runs</summary>`) : ""}<details><summary>
        <span>${badge(run)}</span>
        <span style="min-width:0"><div class="title">${run.title}</div>
          <div class="sub">${run.workflow} · <span class="chip">${run.branch}</span> · ${run.event} · ${run.actor} · <span class="mono">${run.sha.slice(0, 7)}</span></div></span>
        <span class="c" title="${when(run.created_at)}">${ago(d.now, run.created_at)}</span>
        <span class="c hide-sm">${queued !== undefined ? `queued ${formatDuration(queued)}` : ""}</span>
        <span class="c hide-sm">${formatDuration(duration)}${delta !== undefined ? html` <span class="${delta > 60 ? "t-minor" : delta < -60 ? "t-ok" : ""}">${delta >= 0 ? "+" : "−"}${formatDuration(Math.abs(delta))}</span>` : ""}</span>
        <span class="c hide-sm"><a href="${run.url}" target="_blank" rel="noopener">#${String(run.id).slice(-6)} ${ICON.ext}</a></span>
      </summary><div class="runbody">
        <div class="mono">Started ${when(run.started_at)} · attempt ${run.attempt} · ${run.jobs.length} job${run.jobs.length === 1 ? "" : "s"}</div>
        ${run.jobs.length ? run.jobs.map((job) => html`<div class="job"><h4>${badge(job)} ${job.name}
          <span class="mono">${job.started_at ? formatDuration((job.completed_at ?? d.now) - job.started_at) : "not started"}${job.runner ? ` · ${job.runner}` : ""}</span></h4>
          ${job.steps.length ? steps(job, d.now) : html`<span class="muted">No step details.</span>`}</div>`)
        : html`<p class="muted">Job details arrive with the next webhook update.</p>`}
      </div></details>`;
    })}${d.runs.length > 12 ? raw("</details>") : ""}</div>

    ${d.commits.length ? html`<h3 class="subtitle">Recent commits</h3><div class="tbl"><table>
      <tr><th>Commit</th><th>Message</th><th>Branch</th><th>Author</th><th>When</th><th>Build</th></tr>
      ${d.commits.map((c) => {
        const run = d.runs.find((r) => r.sha === c.sha);
        return html`<tr><td><a class="mono" href="${c.url}" target="_blank" rel="noopener">${c.sha.slice(0, 7)}</a></td>
          <td>${c.message.split("\n")[0]}</td><td><span class="chip">${c.branch}</span></td><td>${c.author}</td>
          <td class="mono" title="${when(c.at)}">${ago(d.now, c.at)}</td><td>${run ? badge(run) : html`<span class="muted">—</span>`}</td></tr>`;
      })}</table></div>` : ""}
    ` : html`<div class="connect"><h3>Connect GitHub</h3>
      <p>Builds appear once the repository webhook to <code>https://stats.1hrl.com/hooks/github</code> is set up with the
      <code>GITHUB_WEBHOOK_SECRET</code> Worker secret.</p></div>`}
  </section>

  <section class="block" id="deploys"><div class="sechead"><h2 class="section-title">Deploys</h2>
    <span class="eyebrow">Cloudflare Workers · fridgely-api</span></div>
    ${cf ? html`<div class="stats">
      ${stat("Live version", cf.deployments[0]?.number ? `v${cf.deployments[0].number}` : "—", cf.deployments[0] ? ago(d.now, cf.deployments[0].at) : "")}
      ${stat("Deploys, 7 days", String(cf.deployments.filter((x) => d.now - x.at < 7 * 86400).length))}
      ${stat("Database size", cf.d1Size ? `${(cf.d1Size / 1024 / 1024).toFixed(2)}` : "—", html`MB · ${cf.d1Tables ?? "?"} tables`)}
    </div>
    <div class="tbl"><table><tr><th>When</th><th>Version</th><th>Change</th><th>Deployed by</th><th>Message</th></tr>
      ${cf.deployments.map((dep) => {
        const run = deployLink(dep.at);
        const change = { deployment: "Code deploy", secret: "Secret change", version_upload: "Code deploy", rollback: "Rollback" }[dep.trigger] ?? (dep.trigger || "Deploy");
        return html`<tr><td class="mono" title="${when(dep.at)}">${ago(d.now, dep.at)}</td>
          <td class="mono">${dep.number ? `v${dep.number}` : dep.version.slice(0, 8)}</td><td>${change}</td>
          <td>${run ? html`<a href="${run.url}" target="_blank" rel="noopener">GitHub Actions</a>` : html`${dep.source === "wrangler" ? "Wrangler CLI" : dep.source || "—"}`}
            <div class="mono">${dep.author}</div></td>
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
      return html`<div class="stats">
        ${stat("Requests", req.toLocaleString("en"), `${Math.round(req / 24).toLocaleString("en")} / hour`)}
        ${stat("Error rate", req ? `${((err / req) * 100).toFixed(2)}%` : "0%", `${err} errors`)}
        ${stat("CPU time", ms(weighted("cpuP50")), `p99 ${ms(weighted("cpuP99"))}`)}
        ${stat("Response time", ms(weighted("wallP50")), `p99 ${ms(weighted("wallP99"))}`)}
        ${stat("Website visitors", zoneToday ? zoneToday.visitors.toLocaleString("en") : "—", zoneToday ? `${zoneToday.pageViews} page views today` : "")}
      </div>
      <div class="grid2">
        ${box("Requests per hour", "UTC", chart("requests", cf.hourly.map((h) => h.hour.slice(11, 13) + "h"), [
            { label: "Successful", color: "var(--s1)", values: cf.hourly.map((h) => h.requests - h.errors) },
            { label: "Errors", color: "var(--outage)", values: cf.hourly.map((h) => h.errors) }], { labelEvery: 4 }))}
        ${box("Response time per hour", "median · ms", chart("latency", cf.hourly.map((h) => h.hour.slice(11, 13) + "h"), [
            { label: "Median", color: "var(--s1)", values: cf.hourly.map((h) => Math.round(h.wallP50)) }], { labelEvery: 4,
            tips: cf.hourly.map((h) => `${h.hour.slice(11, 16)} UTC|median ${ms(h.wallP50)} · p99 ${ms(h.wallP99)} · CPU ${ms(h.cpuP50)}`) }))}
        ${box("Database queries per day", "14 days", chart("d1", last14.map((x) => x.slice(5)), [
            { label: "Reads", color: "var(--s1)", values: last14.map((x) => cf.d1.find((r) => r.date === x)?.reads ?? 0) },
            { label: "Writes", color: "var(--s2)", values: last14.map((x) => cf.d1.find((r) => r.date === x)?.writes ?? 0) }]))}
        ${box("1hrl.com visitors per day", "14 days", chart("visitors", last14.map((x) => x.slice(5)), [
            { label: "Visitors", color: "var(--s1)", values: last14.map((x) => cf.zone.find((r) => r.date === x)?.visitors ?? 0) }],
            { tips: last14.map((x) => { const r = cf.zone.find((z) => z.date === x);
              return r ? `${x}|${r.visitors} visitors · ${r.pageViews} page views · ${r.requests} requests · ${r.threats} threats blocked` : `${x}|No visitors`; }) }))}
      </div>${cf.problems.length ? html`<p class="eyebrow footnote">Partial data: ${cf.problems.join("; ")}</p>` : ""}`;
    })() : html`<div class="empty">Connect Cloudflare above to see traffic, latency and database load.</div>`}
  </section>

  <section class="block" id="app"><div class="sechead"><h2 class="section-title">iPhone app</h2>
    <span class="eyebrow">Anonymous daily opens · versions</span></div>
    <div class="stats">
      ${stat("Active today", String(d.totals.today))}
      ${stat("Active, 7 days", String(d.totals.week))}
      ${stat("Active, 30 days", String(d.totals.month))}
      ${stat("Signed-in accounts", String(d.totals.accounts))}
    </div>
    <div class="grid2">
      ${box("Active installs per day", "14 days", chart("installs", days14.map((x) => x.day.slice(5)), [{ label: "Installs", color: "var(--s1)", values: days14.map((x) => x.installs) }]))}
      ${box("App versions", "7 days", d.versions.length ? html`<table><tr><th>Version</th><th class="n">Installs</th></tr>
          ${d.versions.map((v) => html`<tr><td class="mono">${v.app_version}</td><td class="n">${v.installs}</td></tr>`)}</table>`
        : html`<p class="muted">No app opens recorded yet. Each install reports once a day when opened.</p>`)}
    </div>
  </section>

  <section class="block" id="crashes"><div class="sechead"><h2 class="section-title">Crashes and hangs</h2>
    <span class="eyebrow">Apple MetricKit · delivered about once a day</span></div>
    <div class="stats">
      ${stat("Crash-free installs", d.totals.week ? `${(Math.max(0, 1 - d.totals.crashed_installs / d.totals.week) * 100).toFixed(1)}%` : "—", "7 days")}
      ${stat("Crashes, 24 h", String(d.totals.crashes_day))}
      ${stat("Hangs, 24 h", String(d.totals.hangs_day))}
    </div>
    ${box("Crashes and hangs per day", "14 days", chart("diagnostics", days14.map((x) => x.day.slice(5)), [
        { label: "Crashes", color: "var(--outage)", values: days14.map((x) => x.crashes) },
        { label: "Hangs", color: "var(--minor)", values: days14.map((x) => x.hangs) }], { width: 1150 }))}
    <h3 class="subtitle">Top problems</h3>
    ${d.signatures.length ? html`<div class="tbl"><table><tr><th>Type</th><th>Where</th><th class="n">Reports</th><th class="n">Installs</th><th>Versions</th><th>Last seen</th></tr>
      ${d.signatures.map((s) => html`<tr><td><span class="st"><i class="mark ${s.kind === "crash" ? "failure" : "minor"}"></i>${s.kind}</span></td>
        <td><span class="mono">${s.signature}</span><details class="table"><summary>Latest report</summary><pre>${s.detail.slice(0, 8000)}</pre></details></td>
        <td class="n">${s.count}</td><td class="n">${s.installs}</td><td class="mono">${s.versions}</td><td class="mono">${ago(d.now, s.last)}</td></tr>`)}</table></div>`
    : html`<div class="empty">No crashes or hangs reported. iOS delivers MetricKit reports about once a day, the next time the app opens.</div>`}
  </section>

  <section class="block" id="errors"><div class="sechead"><h2 class="section-title">Server errors</h2>
    <span class="eyebrow">Unhandled API errors · kept 30 days</span></div>
    ${d.errors.length ? html`<div class="tbl"><table><tr><th>When</th><th>Request</th><th>Message</th></tr>
      ${d.errors.map((e) => html`<tr><td class="mono" title="${when(e.at)}">${ago(d.now, e.at)}</td><td class="mono">${e.method} ${e.path}</td><td>${e.message}</td></tr>`)}</table></div>`
    : html`<div class="empty">No server errors recorded.</div>`}
    <p class="eyebrow footnote">Hourly job: ${d.cron ? `${ago(d.now, d.cron.at)} · ${d.cron.detail}` : "no run recorded yet"} · Database answered in ${d.dbMs} ms</p>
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
  return html`<div class="connect"><h3>Connect Cloudflare</h3>
    <p>Deploy history, traffic, latency and database load need a read-only Cloudflare token.
    ${reason && reason !== "missing" ? html`Last attempt failed: <code>${reason}</code>.` : ""}</p>
    <p>1. <a href="${TOKEN_URL}" target="_blank" rel="noopener">Create the read-only token</a> (prefilled, then <em>Continue to summary</em> → <em>Create token</em>).<br>
    2. In <code>backend/</code> run <code>npx wrangler secret put CF_STATS_TOKEN</code> and paste it.</p></div>`;
}

const CLIENT = `<script>
(()=>{const tip=document.getElementById("tip");
const place=(e,title,body)=>{tip.innerHTML="";const t=document.createElement("b");t.textContent=title;tip.append(t);
 if(body){tip.append(document.createTextNode(body))}tip.style.display="block";
 const x=Math.min(e.clientX+14,innerWidth-tip.offsetWidth-8),y=e.clientY-tip.offsetHeight-12;tip.style.left=x+"px";tip.style.top=(y<8?e.clientY+18:y)+"px"};
const notes=new WeakMap();
const day=(svg,e)=>{let n=notes.get(svg);if(!n){n=JSON.parse(svg.dataset.notes||"[]");notes.set(svg,n)}
 const r=svg.getBoundingClientRect(),i=Math.max(0,Math.min(n.length-1,Math.floor((e.clientX-r.left)/r.width*(n.length*4-1)/4)));
 const d=new Date(Date.parse(svg.dataset.end+"T00:00:00Z")-(n.length-1-i)*864e5);
 return{i,note:n[i],date:d.toLocaleDateString("en",{month:"short",day:"numeric",timeZone:"UTC"})}};
document.addEventListener("mousemove",e=>{const t=e.target.closest?e.target:null;const svg=t&&t.closest("svg.tl");
 if(svg){const h=day(svg,e);svg.querySelector(".cur").setAttribute("x",h.i*4);place(e,h.date,h.note);return}
 const el=t&&t.closest("[data-tip]");if(el){const [a,b]=(el.dataset.tip||"").split("|");place(e,a,b)}else tip.style.display="none"});
const expand=(b,open)=>{b.setAttribute("aria-expanded",open);const p=document.getElementById(b.getAttribute("aria-controls")||"");if(p)p.hidden=!open};
document.addEventListener("click",e=>{const b=e.target.closest&&e.target.closest("button.plus");if(!b)return;e.preventDefault();
 const open=b.getAttribute("aria-expanded")!=="true";expand(b,open);
 if(b.hasAttribute("data-all")){const g=b.closest("details");if(open)g.open=true;g.querySelectorAll(".rows button.plus").forEach(x=>expand(x,open))}});
const fmt=s=>{s=Math.max(0,Math.round(s));if(s<60)return s+"s";const h=Math.floor(s/3600),m=Math.floor(s%3600/60),r=s%60;return h?h+"h "+m+"m":m+"m "+String(r).padStart(2,"0")+"s"};
const tick=()=>{const now=Date.now()/1000;document.querySelectorAll(".liverow").forEach(c=>{const start=+c.dataset.start,exp=+c.dataset.expected||0,el=now-start;
 const e=c.querySelector("[data-elapsed]");if(e)e.textContent=fmt(el);if(!exp)return;
 const over=el>exp;c.classList.toggle("over",over);const eta=c.querySelector("[data-eta]");if(eta)eta.textContent=over?fmt(el-exp)+" over usual":"~"+fmt(exp-el)+" left";
 const bar=c.querySelector("[data-bar]");if(bar)bar.setAttribute("width",Math.round(Math.min(.99,el/exp)*90)*4)})};
setInterval(tick,1000);tick();
const refresh=document.getElementById("refresh"),body=document.getElementById("live-body");
const busy=on=>{if(on)refresh.classList.add("spin");else setTimeout(()=>refresh.classList.remove("spin"),500)};
refresh.addEventListener("click",()=>{busy(true);location.reload()});
const poll=async()=>{busy(true);try{const r=await fetch("/live",{headers:{accept:"application/json"},cache:"no-store"});if(r.status===401||r.redirected){location.reload();return}
 const j=await r.json();if(j.running!==body.dataset.running){location.reload();return}body.innerHTML=j.html;tick();
 document.getElementById("updated").textContent=new Date().toISOString().slice(11,19)+" UTC"}catch{}busy(false)};
setInterval(poll,10000);setTimeout(()=>location.reload(),5*60*1000);
const links=[...document.querySelectorAll("nav.main a")],secs=links.map(a=>document.querySelector(a.getAttribute("href")));
addEventListener("scroll",()=>{let i=0;secs.forEach((s,k)=>{if(s&&s.getBoundingClientRect().top<120)i=k});links.forEach((a,k)=>a.classList.toggle("on",k===i))},{passive:true});
})();
</script>`;
