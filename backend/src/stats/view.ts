import { html, raw } from "hono/html";
import type { HtmlEscapedString } from "hono/utils/html";
import { TOKEN_URL } from "./cloudflare";
import { type Collected, type DayMark, type Group, type Level, type Service, DAYS, ago, formatDuration, overall } from "./data";
import { type Job, type Run, REPO, queueTime, runDuration } from "./github";

type H = HtmlEscapedString | Promise<HtmlEscapedString>;

// Design system copied from the Cloudflare status page ("Kumo" tokens), without its branding:
// - No cards, shadows or rounded containers. A 2px rule opens each group, a 1px hairline separates rows.
// - One typeface: SF Pro Rounded, through the system font stack (Apple's license forbids serving it as a web font):
//   ui-rounded in Safari and every iPhone browser, "SF Pro Rounded" where Apple's fonts are installed, else SF Pro.
//   Tabular figures throughout; SF Mono only for literal code. Metadata is small grey text in the same face.
// - Warm off-white surfaces. Color is reserved for status: the day bars, progress ticks and outcome marks.
// - Slight negative tracking on headings, 0.1 s transitions. Rows sit flush with their section titles, no indent.
// The 90-day bar is one SVG: a repeating pattern paints the most common state, and only the other days get a rect.
const STYLE = raw(`<style>
:root{color-scheme:light dark;
--canvas:#fdfdfc;--base:#fff;--recessed:#f9f7f6;--fill:#f0ebe8;--interact:#d9d2ce;
--line:rgba(38,38,38,.1);--hairline:#f0f0f0;
--text-strong:#171717;--text:#262626;--text-subtle:#707070;--text-placeholder:#a1a1a1;--text-inactive:#d4d4d4;
--brand:#d04400;--brand-hover:#b33a00;--link:#c33d08;
--ok:#009966;--minor:#f0b100;--major:#ff6900;--outage:#fb2c36;--info:#2b7fff;
--ok-tint:#d0fae5;--warn-tint:#fef9c2;--danger-tint:#ffe2e2;--info-tint:#dbeafe;
--success-text:#006045;--warning-text:#894b00;--danger-text:#c10007;--info-text:#193cb8;
--s1:#8c8480;--s2:var(--interact);--header:rgba(255,255,255,.8);
--sans:ui-rounded,"SF Pro Rounded",-apple-system,BlinkMacSystemFont,system-ui,"Segoe UI",Roboto,"Helvetica Neue",Arial,sans-serif;
--mono:var(--sans);--code:ui-monospace,"SF Mono",SFMono-Regular,Menlo,Consolas,monospace}
@media (prefers-color-scheme:dark){:root{
--canvas:#121110;--base:#171615;--recessed:#1d1b1a;--fill:#2b2725;--interact:#46403c;
--line:rgba(245,240,237,.13);--hairline:rgba(245,240,237,.07);
--text-strong:#fafafa;--text:#ededed;--text-subtle:#a1a1a1;--text-placeholder:#737373;--text-inactive:#525252;
--brand:#f05a1a;--brand-hover:#ff7a3d;--link:#ff8a4c;
--ok:#00bc7d;--minor:#fdc700;--major:#ff8904;--outage:#ff6467;--info:#51a2ff;
--ok-tint:rgba(0,153,102,.18);--warn-tint:rgba(240,177,0,.16);--danger-tint:rgba(251,44,54,.18);--info-tint:rgba(43,127,255,.2);
--success-text:#5ee9b5;--warning-text:#ffdf20;--danger-text:#ffa2a2;--info-text:#8ec5ff;
--s1:#8f8782;--s2:#4a4440;--header:rgba(23,22,21,.8)}}
*{box-sizing:border-box}html{scroll-padding-top:4rem}
body{margin:0;background:var(--canvas);color:var(--text);font:400 15px/22px var(--sans);font-variant-numeric:tabular-nums;-webkit-font-smoothing:antialiased}
a{color:var(--link);text-decoration:underline;text-underline-offset:.15em;text-decoration-thickness:.0625em;transition:color .1s}
a:hover{color:var(--brand-hover)}
:focus-visible{outline:2px solid var(--brand);outline-offset:2px}
.wrap{max-width:1200px;margin:0 auto;padding:0 16px}@media(min-width:640px){.wrap{padding:0 24px}}
header.top{position:sticky;top:0;z-index:40;border-bottom:1px solid var(--hairline);background:var(--header);backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px)}
.bar{display:flex;align-items:center;gap:8px;height:52px}
.brand{display:flex;align-items:center;gap:8px;color:var(--text);text-decoration:none;font-weight:600;font-size:15px;letter-spacing:-.2px;margin-right:16px}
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
main{padding:24px 0 40px}main>*,.head>div{min-width:0}
.head{display:flex;flex-direction:column;gap:8px;margin-bottom:20px}@media(min-width:640px){.head{flex-direction:row;align-items:flex-end;justify-content:space-between}}
.page-title{margin:0;font-size:30px;line-height:36px;font-weight:600;letter-spacing:-.6px;color:var(--text);text-wrap:balance}
@media(min-width:640px){.page-title{font-size:36px;line-height:40px;letter-spacing:-.8px}}
.lede{margin:4px 0 0;color:var(--text-subtle);max-width:42rem;overflow-wrap:anywhere}
.eyebrow,.mono{font:400 12px/15px var(--mono);letter-spacing:0;color:var(--text-subtle)}
.mono b,.eyebrow b{font-weight:500;color:var(--text)}
.status{display:flex;align-items:flex-start;gap:10px;padding:14px 0;border-top:2px solid var(--line)}
.status svg{flex:none;width:22px;height:22px;margin-top:1px}
.status h2{margin:0;font-size:20px;line-height:24px;font-weight:600;letter-spacing:-.4px}
.status p{margin:2px 0 0;color:var(--text-subtle)}
.status.ok svg{color:var(--ok)}.status.minor svg{color:var(--minor)}.status.major svg{color:var(--outage)}.status.active svg{color:var(--info)}
.stats{display:flex;flex-wrap:wrap;overflow:hidden;border-top:2px solid var(--line);border-bottom:1px solid var(--hairline);margin-bottom:20px}
.status+.stats{border-top:1px solid var(--hairline);margin-bottom:36px}
.stat{flex:1 1 150px;display:flex;flex-direction:column;gap:4px;min-width:0;padding:10px 14px;margin:-1px 0 0 -1px;border-left:1px solid var(--hairline);border-top:1px solid var(--hairline);color:inherit;text-decoration:none;transition:background-color .1s}
.stat:first-child{padding-left:0}@media(max-width:639px){.stat{flex-basis:50%}.stat:nth-child(odd){padding-left:0}}a.stat:hover{color:inherit}a.stat:hover .eyebrow{color:var(--text)}
.num{font-size:26px;line-height:30px;font-weight:600;letter-spacing:-.5px;font-variant-numeric:tabular-nums;color:var(--text)}
.num small{font-size:16px;color:var(--text-subtle);font-weight:400;letter-spacing:0}
.t-ok{color:var(--success-text)}.t-minor{color:var(--warning-text)}.t-major{color:var(--danger-text)}.t-active{color:var(--info-text)}
section.block{margin:0 0 36px}
.sechead{display:flex;align-items:baseline;justify-content:space-between;gap:2px 16px;margin-bottom:8px;flex-wrap:wrap}
.sechead .eyebrow{overflow-wrap:anywhere}
.section-title{margin:0;font-size:20px;line-height:26px;font-weight:600;letter-spacing:-.4px}
.subtitle,.ctitle{margin:24px 0 8px;font-size:15px;line-height:20px;font-weight:600;letter-spacing:-.2px}.ctitle{margin:0}
.muted{color:var(--text-subtle)}
.groups{display:grid;gap:12px}
.groups>details{border-top:2px solid var(--line)}
.groups summary{display:flex;align-items:center;gap:8px;padding:10px 0;cursor:pointer;list-style:none;border-bottom:1px solid var(--line)}
.groups details:not([open])>summary{border-bottom-color:transparent}
.groups summary::-webkit-details-marker{display:none}.groups summary:hover .chev{color:var(--text)}
.groups summary h2{margin:0;font-size:15px;line-height:20px;font-weight:600;letter-spacing:-.2px}
.groups summary .eyebrow{margin-left:auto;text-align:right}
.chev{width:16px;height:16px;flex:none;color:var(--text-subtle);transition:transform .1s}details[open]>summary .chev{transform:rotate(90deg)}
.svc{display:grid;grid-template-columns:minmax(0,1fr);gap:10px 32px;min-width:0;padding:12px 0;border-bottom:1px solid var(--hairline)}
@media(min-width:900px){.svc{grid-template-columns:minmax(0,330px) minmax(0,1fr)}}
.svchead{display:flex;align-items:center;gap:8px;min-width:0}
.svchead h3{margin:0;min-width:0;font-size:15px;line-height:22px;font-weight:600;letter-spacing:-.2px}
.svchead h3 a{color:var(--text-strong);text-decoration:none}.svchead h3 a:hover{color:var(--link)}
.svcstate{margin-left:auto;font:500 12px/16px var(--mono);letter-spacing:0;white-space:nowrap}
.svcwhat{margin:1px 0 8px;font-size:13px;line-height:18px;color:var(--text-subtle)}
.facts{display:flex;flex-wrap:wrap;gap:6px 24px;margin:0}.facts div{min-width:0}
.facts dt{font:400 12px/15px var(--mono);letter-spacing:0;color:var(--text-subtle)}
.facts dd{margin:1px 0 0;font-size:15px;line-height:20px;font-weight:600;letter-spacing:-.2px;color:var(--text-strong);font-variant-numeric:tabular-nums}
.facts dd.t-minor{color:var(--warning-text)}.facts dd.t-major{color:var(--danger-text)}.facts dd.t-active{color:var(--info-text)}
.svcbar{min-width:0;padding-top:1px}.svcbar .tlfoot{margin-top:4px}
.keyrow{display:flex;flex-wrap:wrap;align-items:center;gap:4px 14px;margin-top:6px;font:400 12px/15px var(--mono);letter-spacing:0;color:var(--text-subtle)}
.keyrow span{display:inline-flex;align-items:center;gap:6px}.keyrow .mark{width:3px;height:12px}.keyrow .mark.none{background:var(--fill)}
.keyrow .plus{width:auto;height:auto;margin:0 0 0 auto;padding:2px 6px;gap:4px;display:inline-flex;font:inherit;color:var(--text)}
.svc .issues{grid-column:1/-1}
.plus{flex:none;display:inline-grid;place-items:center;width:24px;height:24px;margin-right:-4px;padding:0;border:0;border-radius:4px;background:none;color:var(--text-subtle);cursor:pointer;transition:color .1s,background-color .1s}
.plus:hover{background:var(--fill);color:var(--text)}.plus svg{width:14px;height:14px;transition:transform .1s}.plus[aria-expanded=true] svg{transform:rotate(45deg)}
.icon{width:16px;height:16px;flex:none}
.icon.operational{color:var(--ok)}.icon.degraded{color:var(--minor)}.icon.offline{color:var(--outage)}.icon.progress{color:var(--info)}
.tlwrap{overflow:hidden}.tl{display:block;width:100%;height:20px}
.tltrack{width:300%;margin-left:-200%}.d90{display:none}@media(min-width:640px){.tltrack{width:100%;margin-left:0}.d90{display:inline}.d30{display:none}}
.tl .ok{fill:var(--ok)}.tl .minor{fill:var(--minor)}.tl .major{fill:var(--major)}.tl .outage{fill:var(--outage)}.tl .active{fill:var(--info)}.tl .none{fill:var(--fill)}
.tl .cur{fill:var(--text-strong);opacity:0;pointer-events:none}.tl:hover .cur{opacity:.3}
.tlfoot{display:flex;justify-content:space-between;gap:12px;font:400 12px/15px var(--mono);letter-spacing:0;color:var(--text-subtle)}
.issues{padding:2px 0 0;font-size:14px;line-height:20px}.issues ul{margin:0;padding:0;list-style:none;display:grid;gap:6px}
.issues li{display:grid;grid-template-columns:12px 64px minmax(0,1fr);gap:8px;align-items:center}.issues p{margin:0;color:var(--text-subtle)}
.mark{display:inline-block;width:4px;height:14px;border-radius:1px;background:var(--text-placeholder);flex:none}
.mark.ok,.mark.success{background:var(--ok)}.mark.minor{background:var(--minor)}.mark.major{background:var(--major)}.mark.failure,.mark.outage{background:var(--outage)}
.mark.active,.mark.running{background:var(--info)}.mark.none,.mark.cancelled{background:var(--interact)}
.st{display:inline-flex;align-items:center;gap:6px;vertical-align:middle;font:500 12px/16px var(--mono);letter-spacing:0;color:var(--text);white-space:nowrap}
.mark.running{animation:blink 1s ease-in-out infinite}@keyframes blink{50%{opacity:.3}}
.builds{border-top:2px solid var(--line)}
.build{min-width:0;padding:12px 0 4px;border-bottom:1px solid var(--hairline)}
.bkicker{display:block;margin-bottom:2px}
.bhead{display:flex;align-items:flex-start;gap:8px 12px;flex-wrap:wrap}.bhead .si.lg{margin-top:4px}.bhead .ghlink{margin-top:-2px}
.bhead h3{flex:1 1 0;margin:0;min-width:0;font-size:20px;line-height:28px;font-weight:600;letter-spacing:-.4px}
.bhead h3 a{color:var(--text-strong);text-decoration:none}.bhead h3 a:hover{text-decoration:underline}.ghlink{margin-left:auto}
.si{display:inline-block;width:16px;height:16px;flex:none;vertical-align:-3px}.si.lg{width:20px;height:20px}
.si.ok{color:var(--ok)}.si.bad{color:var(--outage)}.si.run{color:var(--info);animation:rot 1s linear infinite}.si.wait{color:var(--text-placeholder)}
@keyframes rot{to{transform:rotate(360deg)}}
.bsum{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px 24px;margin:10px 0 0;padding:10px 0;border-top:1px solid var(--hairline)}
@media(min-width:900px){.bsum{grid-template-columns:minmax(0,2.2fr) repeat(4,minmax(0,1fr))}}
.bsum>div{display:flex;flex-direction:column;gap:2px;min-width:0}.bsum>div:first-child{grid-column:1/-1}@media(min-width:900px){.bsum>div:first-child{grid-column:auto}}
.bsum .v{font-size:18px;line-height:24px;font-weight:600;letter-spacing:-.3px;color:var(--text-strong);font-variant-numeric:tabular-nums}
.bsum .v.small{display:flex;align-items:center;gap:6px;flex-wrap:wrap;font-size:14px;line-height:24px;font-weight:400;letter-spacing:0;color:var(--text)}
.bsum .v.t-minor{color:var(--warning-text)}
.build .prog{margin:2px 0 4px}.build .tlfoot{flex-wrap:wrap}
.bjobs{margin-top:12px;padding-top:10px;border-top:1px solid var(--hairline)}
.jobgraph{list-style:none;margin:6px 0 0;padding:0;display:flex;flex-wrap:wrap;gap:8px 40px}
.jn{position:relative;display:flex;align-items:center;gap:8px;min-width:200px;padding:7px 10px;border:1px solid var(--line);border-radius:6px;background:var(--base);font-size:14px;line-height:20px}
.jn .jname{font-weight:600;color:var(--text-strong)}.jn .mono{margin-left:auto;padding-left:16px;color:var(--text)}
.jn+.jn::before{content:"";position:absolute;right:100%;top:50%;width:40px;border-top:1px solid var(--interact)}
.jn+.jn::after{content:"";position:absolute;left:-4px;top:calc(50% - 3px);width:6px;height:6px;border-radius:50%;background:var(--text-subtle)}
@media(max-width:639px){.jobgraph{flex-direction:column;gap:12px}.jn+.jn::before{right:auto;left:19px;top:auto;bottom:100%;width:0;height:12px;border-top:0;border-left:1px solid var(--interact)}.jn+.jn::after{display:none}}
.bsteps{margin-top:10px;border-top:1px solid var(--hairline)}
.bsteps summary{display:flex;align-items:center;flex-wrap:wrap;gap:2px 8px;padding:8px 0;cursor:pointer;list-style:none;font-size:14px;line-height:20px}
.bsteps summary::-webkit-details-marker{display:none}.bsteps summary strong{font-weight:600}.bsteps .src{margin-left:auto}@media(max-width:639px){.bsteps .src{flex-basis:100%;margin-left:24px;text-align:left}}
.steplist{list-style:none;margin:0;padding:0 0 4px}
.steplist li{display:grid;grid-template-columns:16px 22px minmax(0,1fr) auto;gap:8px;align-items:center;padding:5px 0;border-top:1px solid var(--hairline);font-size:14px;line-height:20px}
.steplist .n{font:400 12px/15px var(--mono);color:var(--text-subtle);text-align:right}
.steplist .mono{text-align:right;white-space:nowrap}
.steplist li.now{background:var(--recessed);margin:0 -8px;padding:5px 8px}.steplist li.now .sname{font-weight:600;color:var(--text-strong)}.steplist li.now .mono{color:var(--text)}
.steplist li.later .sname{color:var(--text-subtle)}
.steplist .note{display:block;font:400 12px/15px var(--mono);color:var(--text-subtle)}
.prog{display:block;width:100%;height:16px;margin:8px 0}
.prog .track{fill:var(--fill)}.prog .done{fill:var(--info)}.over .prog .done{fill:var(--minor)}
.prog .sweep{animation:sweep 1.8s steps(117) infinite}@keyframes sweep{from{transform:translateX(-108px)}to{transform:translateX(360px)}}
.tbl{border-top:2px solid var(--line);overflow-x:auto}
table{width:100%;border-collapse:collapse;font-size:14px;line-height:20px;font-variant-numeric:tabular-nums}
th{text-align:left;font:400 12px/15px var(--mono);letter-spacing:0;color:var(--text-subtle);padding:8px 12px;border-bottom:1px solid var(--line);white-space:nowrap}
td{padding:8px 12px;border-bottom:1px solid var(--hairline);vertical-align:top}
th:first-child,td:first-child{padding-left:0}th:last-child,td:last-child{padding-right:0}
td.n,th.n{text-align:right}td strong{font-weight:600}
.grid2{display:grid;gap:12px 32px;grid-template-columns:minmax(0,1fr)}@media(min-width:900px){.grid2{grid-template-columns:repeat(2,minmax(0,1fr))}}
.chartbox{min-width:0;border-top:2px solid var(--line);padding:10px 0 0}.chartbox>.sechead{margin-bottom:6px}
.chartbox table{margin-top:-4px}
.stats+.grid2,.stats+.chartbox,.stats+.tbl{margin-top:20px}
.runs{border-top:2px solid var(--line)}
.runs details{border-bottom:1px solid var(--hairline)}.runs details.older{border:0}
.runs summary.olderhead{display:block;padding:8px 0;color:var(--link);font-size:14px;line-height:20px}details.older[open]>summary.olderhead{display:none}
.runs summary{display:grid;grid-template-columns:84px minmax(0,1fr) auto;gap:2px 16px;padding:8px 0;cursor:pointer;list-style:none;align-items:start}
.runs summary::-webkit-details-marker{display:none}.runs summary:hover .title{color:var(--link)}
@media(min-width:900px){.runs summary{grid-template-columns:84px minmax(0,1fr) 120px 100px 110px 100px}}
.runs .title{font-size:14px;line-height:20px;font-weight:600;transition:color .1s;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.runs .sub{color:var(--text-subtle);font-size:12px;line-height:16px;margin-top:1px}
.runs .c{font:400 12px/20px var(--mono);color:var(--text-subtle);letter-spacing:0}
.runs .hide-sm{display:none}@media(min-width:900px){.runs .hide-sm{display:block}}
.runbody{padding:0 0 12px 100px;font-size:14px;line-height:20px}@media(max-width:899px){.runbody{padding-left:0}}
.job{margin-top:10px}.job h4{margin:0 0 6px;font-size:14px;line-height:20px;font-weight:600;display:flex;gap:8px 12px;align-items:center;flex-wrap:wrap}
.steps{display:grid;gap:4px}
.step{display:grid;grid-template-columns:minmax(0,1fr) 70px 160px;gap:12px;align-items:center;font-size:12px;line-height:16px}
.step .sn{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:var(--text-subtle)}.step .sd{font:12px var(--mono);letter-spacing:0;text-align:right}
.wf{height:8px;background:var(--fill);border-radius:1px;position:relative}.wf>i{position:absolute;top:0;bottom:0;border-radius:1px;background:var(--s1)}
.wf>i.failure{background:var(--outage)}.wf>i.running{background:var(--info)}
.legend{display:flex;gap:4px 14px;flex-wrap:wrap;font:400 12px/15px var(--mono);letter-spacing:0;color:var(--text-subtle);margin:0 0 6px}
.legend span{display:inline-flex;align-items:center;gap:6px}
.legend i{display:inline-block;width:4px;height:12px;border-radius:1px}
.legend i.dash{height:0;width:14px;border-top:1.5px dashed var(--text-subtle);border-radius:0}
svg.chart{display:block;width:100%;height:auto;overflow:visible}
svg.chart text{fill:var(--text-subtle);font:11px var(--mono)}svg.chart .grid{stroke:var(--hairline)}svg.chart .base{stroke:var(--line)}
svg.chart .med{stroke:var(--text-subtle);stroke-dasharray:3 3}
details.table summary{cursor:pointer;font:400 12px/15px var(--mono);letter-spacing:0;color:var(--text-subtle);margin-top:8px;transition:color .1s}details.table summary:hover{color:var(--text)}
details.table[open]{margin-bottom:8px}
pre{white-space:pre-wrap;word-break:break-all;font:11px/1.45 var(--code);max-height:22rem;overflow:auto;background:var(--recessed);border-left:2px solid var(--line);padding:12px;margin:8px 0 0}
.empty,.connect{border-top:2px solid var(--line);border-bottom:1px solid var(--hairline);padding:10px 0;font-size:14px;line-height:20px;color:var(--text-subtle)}
.empty strong{font-weight:500;color:var(--text)}
.connect h3{margin:0 0 2px;font-size:15px;line-height:22px;font-weight:600;letter-spacing:-.2px;color:var(--text)}.connect p{margin:0 0 4px;max-width:44rem}
code{font:400 12px/16px var(--code);background:var(--fill);color:var(--text);border-radius:4px;padding:1px 5px;white-space:nowrap}
.chip{font:500 12px/16px var(--sans);background:var(--fill);color:var(--text);border-radius:4px;padding:1px 6px;white-space:nowrap}
.footnote{margin:8px 0 0}
.tip{position:fixed;z-index:60;pointer-events:none;background:var(--text-strong);color:var(--canvas);padding:6px 8px;border-radius:4px;font:400 12px/16px var(--mono);letter-spacing:0;max-width:320px;display:none}
.tip b{display:block;font:600 13px/18px var(--sans)}
footer{border-top:1px solid var(--hairline);padding:14px 0}footer .wrap{display:flex;flex-wrap:wrap;gap:8px 24px;font:400 12px/15px var(--mono);letter-spacing:0}
footer a{color:var(--text-subtle);text-decoration:none}footer a:hover{color:var(--text)}
.login{max-width:380px;margin:14vh auto 0;border-top:2px solid var(--line);padding:24px 0}
.login .brand{margin:0 0 24px}.login .section-title{margin:0 0 4px}.login p{margin:0 0 20px;color:var(--text-subtle);font-size:14px;line-height:20px}
.login input{display:block;width:100%;font:400 16px/24px var(--sans);border:1px solid var(--line);border-radius:6px;background:var(--base);color:var(--text);height:40px;padding:0 12px;margin:8px 0 16px;transition:border-color .1s}
.login input:hover{border-color:var(--interact)}.login input:focus{outline:2px solid var(--brand);outline-offset:-1px}
.btn{display:inline-flex;align-items:center;height:36px;padding:0 16px;border:0;border-radius:6px;background:var(--brand);color:#fff;font:500 14px/20px var(--sans);cursor:pointer;transition:background-color .1s}
.btn:hover{background:var(--brand-hover)}
@media(prefers-reduced-motion:reduce){*{transition:none!important}.spin svg,.mark.running,.prog .sweep,.si.run{animation:none}}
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
type TimeFormat = "t" | "ts" | "dt" | "d";
/** A moment the browser rewrites into the viewer's own time zone; the UTC text is only the fallback. */
const at = (epoch: number, format: TimeFormat = "dt") => {
  const iso = new Date(epoch * 1000).toISOString();
  const text = format === "t" ? iso.slice(11, 16) + " UTC" : format === "ts" ? iso.slice(11, 19) + " UTC" : format === "d" ? shortDate(iso.slice(0, 10)) : when(epoch);
  return html`<time datetime="${iso}" data-t="${epoch}" data-f="${format}">${text}</time>`;
};
/** The same inside tooltip text, which the browser fills in when it shows the tooltip. */
const tipAt = (epoch: number, format: TimeFormat = "dt") => `{{${epoch}:${format}}}`;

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
${STYLE}</head><body>${body}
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

function timeline(history: DayMark[], label: string, legend?: Partial<Record<Level, string>>, extra?: H) {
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
  return html`<div class="tlwrap"><div class="tltrack"><svg class="tl" viewBox="0 0 ${width} 16" preserveAspectRatio="none" role="img"
    aria-label="${DAYS}-day history for ${label}: ${problems} day${problems === 1 ? "" : "s"} with problems"
    data-end="${history.at(-1)?.date ?? ""}" data-notes="${JSON.stringify(history.map((m) => m.note))}">${raw(bars)}</svg></div></div>
    <div class="tlfoot"><span><span class="d90">${DAYS} days ago</span><span class="d30">30 days ago</span></span><span>Today</span></div>
    ${legend ? html`<div class="keyrow" aria-label="What the colors mean">${LEVELS.filter((level) => legend[level]).map((level) =>
      html`<span><i class="mark ${level}"></i>${legend[level]}</span>`)}${extra ?? ""}</div>` : ""}`;
}

const LEVELS: Level[] = ["ok", "minor", "major", "active", "none"];
const STATUS_WORD: Record<Service["status"], [string, string]> = {
  operational: ["Operational", "t-ok"], degraded: ["Degraded", "t-minor"], offline: ["Failing", "t-major"], progress: ["Building", "t-active"] };

/** One status track as a band: name, status, what the bar measures and its own numbers, beside its bar and color key. */
function serviceRow(service: Service) {
  const [word, tone] = STATUS_WORD[service.status];
  const panel = nextId();
  const problems = service.history.filter((m) => m.level === "major" || m.level === "minor").reverse();
  const facts = service.facts;
  const title = service.link ? html`<a href="${service.link}" target="_blank" rel="noopener">${service.name}</a>`
    : service.anchor ? html`<a href="#${service.anchor}">${service.name}</a>` : service.name;
  const toggle = problems.length ? html`<button class="plus" type="button" aria-expanded="false" aria-controls="${panel}">${ICON.plus}List ${problems.length} problem day${problems.length === 1 ? "" : "s"}</button>` : undefined;
  return html`<div class="svc">
    <div class="svcinfo"><div class="svchead">${ICON[service.status]}<h3>${title}</h3><span class="svcstate ${tone}">${word}</span></div>
      <p class="svcwhat">${service.measures}</p>
      <dl class="facts">${facts.map((f) => html`<div><dt>${f.label}</dt><dd class="${f.tone ? `t-${f.tone}` : ""}">${f.value}</dd></div>`)}</dl></div>
    <div class="svcbar">${timeline(service.history, service.name, service.legend, toggle)}</div>
    ${problems.length ? html`<div class="issues" id="${panel}" hidden><ul>${problems.slice(0, 8).map((m) =>
      html`<li><i class="mark ${m.level}"></i><span class="eyebrow">${shortDate(m.date)}</span><span>${m.note}</span></li>`)}</ul></div>` : ""}
  </div>`;
}

function groupBlock(group: Group) {
  return html`<details open><summary>${ICON.chevron}<h2>${group.name}</h2>
    <span class="eyebrow">${group.services.length} service${group.services.length === 1 ? "" : "s"} · ${group.source}</span>
    <button class="plus" type="button" data-all aria-expanded="false" aria-label="List problem days for every ${group.name} service">${ICON.plus}</button></summary>
    <div class="rows">${group.services.map(serviceRow)}</div></details>`;
}

type Series = { label: string; color: string; values: number[] };
type ChartOptions = { format?: (v: number) => string; barColors?: string[]; tips?: string[]; median?: number; height?: number; labelEvery?: number;
  /** Rendered width in CSS pixels, so text stays 11 px: 540 for half-width blocks, 1150 for full width. */ width?: number; decimals?: boolean;
  /** Epoch seconds per label: axis labels, tooltips and the table then show the viewer's local time. */ times?: number[]; timeFormat?: "t" | "d" };

function chart(id: string, labels: string[], series: Series[], options: ChartOptions = {}) {
  const format = options.format ?? ((v: number) => v.toLocaleString("en"));
  const timeFormat = options.timeFormat ?? "d", longFormat: TimeFormat = timeFormat === "t" ? "dt" : "d";
  const tipLabel = (label: string, i: number) => (options.times ? tipAt(options.times[i], longFormat) : label);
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
    const tip = options.tips?.[i] ?? `${tipLabel(label, i)}|${series.map((s) => `${s.label}: ${format(s.values[i] ?? 0)}`).join(" · ")}`;
    out += `<rect x="${left + i * slot}" y="${top}" width="${slot}" height="${plot}" fill="transparent" data-tip="${esc(tip)}"/>`;
    const local = options.times ? ` data-t="${options.times[i]}" data-f="${timeFormat === "t" ? "h" : "d"}"` : "";
    if ((labels.length - 1 - i) % every === 0) out += `<text x="${x + bar / 2}" y="${H - 6}" text-anchor="middle"${local}>${esc(label)}</text>`;
  });
  if (options.median) {
    out += `<line class="med" x1="${left}" x2="${W}" y1="${y(options.median)}" y2="${y(options.median)}"/>`;
  }
  const legend = series.length > 1 ? html`<div class="legend">${series.map((s) => html`<span><i style="background:${s.color}"></i>${s.label}</span>`)}</div>` : "";
  return html`${legend}<svg class="chart" id="${id}" viewBox="0 0 ${W} ${H}" role="img" aria-label="${series.map((s) => s.label).join(", ")} chart">${raw(out)}</svg>
    <details class="table"><summary>Show as table</summary><div class="tbl"><table><tr><th></th>${series.map((s) => html`<th class="n">${s.label}</th>`)}</tr>
    ${labels.map((label, i) => ({ label, i })).reverse().map(({ label, i }) => html`<tr><td>${options.times ? at(options.times[i], longFormat) : label}</td>${series.map((s) => html`<td class="n">${format(s.values[i] ?? 0)}</td>`)}</tr>`)}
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
    return html`<div class="step"><span class="sn" title="${step.name}">${step.name.replace(/@[0-9a-f]{40}$/, "")}</span>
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

type RunState = "success" | "failure" | "running" | "queued" | "skipped";
/** Status icons for builds, jobs and steps, shared with the browser script. */
const STATE_ICON: Record<RunState | "pending", string> = {
  success: `<svg class="si ok" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7.25" fill="currentColor"/><path d="M4.9 8.2l2 2 4.2-4.4" fill="none" stroke="var(--canvas)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  failure: `<svg class="si bad" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7.25" fill="currentColor"/><path d="M5.6 5.6l4.8 4.8M10.4 5.6l-4.8 4.8" stroke="var(--canvas)" stroke-width="1.6" stroke-linecap="round"/></svg>`,
  running: `<svg class="si run" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6" fill="none" stroke="currentColor" stroke-opacity=".25" stroke-width="2"/><path d="M8 2a6 6 0 0 1 6 6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>`,
  queued: `<svg class="si wait" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6.25" fill="none" stroke="currentColor" stroke-width="1.5" stroke-dasharray="2.4 2.2"/></svg>`,
  pending: `<svg class="si wait" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6.25" fill="none" stroke="currentColor" stroke-width="1.5"/></svg>`,
  skipped: `<svg class="si wait" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6.25" fill="none" stroke="currentColor" stroke-width="1.5"/><path d="M4.2 11.8l7.6-7.6" stroke="currentColor" stroke-width="1.5"/></svg>`,
};
const stateOf = (x: { status: string; conclusion: string | null }): RunState =>
  x.status !== "completed" ? (x.status === "in_progress" ? "running" : "queued")
    : x.conclusion === "success" ? "success" : ["cancelled", "skipped", "stale", "neutral"].includes(x.conclusion ?? "") ? "skipped" : "failure";
const stateText = (x: { status: string; conclusion: string | null }) => {
  const state = stateOf(x);
  return state === "running" ? "Running" : state === "queued" ? "Queued" : state === "success" ? "Success" : state === "failure" ? "Failed"
    : { cancelled: "Cancelled", skipped: "Skipped", stale: "No update" }[x.conclusion ?? ""] ?? "Finished";
};

type LiveData = Pick<Collected, "runs" | "workflows" | "jobEstimates" | "stepPlans" | "now">;

export function liveSection(d: LiveData) {
  const running = d.runs.filter((run) => run.status !== "completed");
  const last = d.runs.find((run) => run.status === "completed");
  const shown = running.length ? running : last ? [last] : [];
  return shown.length ? html`<div class="builds">${shown.map((run) => buildBlock(run, d))}</div>`
    : html`<div class="empty">No builds yet. New builds appear here within seconds.</div>`;
}

/** One build laid out like GitHub's run summary: title, labelled facts, the job graph, then each job's steps. */
function buildBlock(run: Run, d: LiveData) {
  const live = run.status !== "completed";
  const state = stateOf(run);
  const stats = d.workflows.find((w) => w.workflow === run.workflow);
  const expected = stats?.median;
  const elapsed = (live ? d.now : run.updated_at) - run.started_at;
  const over = live && expected !== undefined && elapsed > expected;
  const done = expected ? run.started_at + expected : undefined;
  const fact = (label: H | string, value: H | string, extra = "") => html`<div><span class="eyebrow">${label}</span><span class="v${extra}">${value}</span></div>`;
  const shownJobs = run.jobs.filter((job) => stateOf(job) !== "skipped");
  return html`<article class="build${over ? " over" : ""}"${live ? raw(` data-live data-run="${run.id}" data-start="${run.started_at}" data-expected="${expected ?? ""}"`) : ""}>
    <div class="eyebrow bkicker">${live ? (state === "queued" ? "Waiting to start" : "Running now") : html`Latest build · finished ${ago(d.now, run.updated_at)}`}</div>
    <header class="bhead">${raw(STATE_ICON[state].replace('class="si', 'class="si lg'))}
      <h3><a href="${run.url}" target="_blank" rel="noopener">${run.title}</a></h3>
      <a class="navlink ghlink" href="${run.url}" target="_blank" rel="noopener">View on GitHub ${ICON.ext}</a></header>
    <div class="bsum">
      ${fact(html`Triggered via ${run.event} <span data-tt="${run.created_at}">${ago(d.now, run.created_at)}</span>`,
        html`${run.actor} · <a class="mono" href="https://github.com/${REPO}/commit/${run.sha}" target="_blank" rel="noopener">${run.sha.slice(0, 7)}</a> <span class="chip">${run.branch}</span>`, " small")}
      ${fact("Status", stateText(run))}
      ${live ? html`${fact("Elapsed", html`<span data-elapsed>${formatDuration(elapsed)}</span>`)}
        <div><span class="eyebrow" data-left-label>${over ? "Over usual by" : "Time left"}</span><span class="v${over ? " t-minor" : ""}" data-left>${expected ? (over ? formatDuration(elapsed - expected) : `~${formatDuration(expected - elapsed)}`) : "—"}</span></div>
        ${fact("Usually done by", done ? at(done, "t") : "—")}`
      : html`${fact("Total duration", formatDuration(elapsed))}${fact("Finished", at(run.updated_at, "t"))}${fact("Usual time", formatDuration(expected))}`}
    </div>
    ${live ? html`${progress(run.id, expected ? elapsed / expected : undefined)}
      <div class="tlfoot"><span>Started ${at(run.started_at, "t")}</span>
        <span data-pct>${expected ? (over ? `${formatDuration(elapsed - expected)} over usual` : `${Math.round((elapsed / expected) * 100)}% of usual time`) : "First build of this workflow"}</span>
        <span>${expected ? `Usually takes ${formatDuration(expected)}` : "No estimate yet"}</span></div>` : ""}
    <div class="bjobs"><span class="eyebrow">${run.workflow} workflow · ${run.jobs.length} job${run.jobs.length === 1 ? "" : "s"}${expected ? ` · usually ${formatDuration(expected)} in total` : ""}</span>
      ${run.jobs.length ? html`<ol class="jobgraph">${run.jobs.map((job) => jobNode(job, d.now))}</ol>` : html`<p class="muted">Waiting for job details from GitHub.</p>`}</div>
    ${shownJobs.map((job) => stepsBlock(run, job, d))}
  </article>`;
}

function jobNode(job: Job, now: number) {
  const state = stateOf(job);
  const time = job.started_at
    ? job.completed_at ? formatDuration(job.completed_at - job.started_at) : raw(`<span data-since="${job.started_at}">${formatDuration(now - job.started_at)}</span>`)
    : state === "skipped" ? "skipped" : "waiting";
  return html`<li class="jn">${raw(STATE_ICON[state])}<span class="jname">${job.name}</span><span class="mono">${time}</span></li>`;
}

/** Steps fill in from the browser: GitHub's live answer while a job runs, the stored steps once it ends, else an estimate. */
function stepsBlock(run: Run, job: Job, d: LiveData) {
  const state = stateOf(job);
  const open = state === "running" || state === "queued";
  const typical = d.jobEstimates.get(`${run.workflow}/${job.name}`);
  return html`<details class="bsteps" data-key="${run.id}/${job.name}"${open ? raw(" open") : ""}><summary>${ICON.chevron}<span>Steps of <strong>${job.name}</strong><span class="muted" data-stepat></span></span>
      ${typical ? html`<span class="eyebrow">usually ${formatDuration(typical)}</span>` : ""}<span class="eyebrow src" data-src></span></summary>
    <ol class="steplist" data-run="${run.id}" data-job="${job.name}" data-state="${state}" data-job-start="${job.started_at ?? ""}"
      data-plan="${JSON.stringify(d.stepPlans.get(`${run.workflow}/${job.name}`) ?? [])}"
      data-steps="${JSON.stringify(job.status === "completed" ? job.steps : [])}"></ol></details>`;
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
          times: recent.map((run) => run.created_at),
          tips: recent.map((run) => `${run.title.slice(0, 80)}|${formatDuration(runDuration(run))} · ${run.conclusion} · ${run.branch} · ${tipAt(run.created_at)}`) })}`);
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
    <span class="eyebrow" title="Every time on this page is in your browser's time zone">Updated <time id="updated" data-t="${d.now}" data-f="ts">${new Date(d.now * 1000).toISOString().slice(11, 19)} UTC</time><span id="zone"></span></span></div>

  <div class="status ${banner.tone}">${banner.icon}<div><h2>${banner.title}</h2><p>${banner.text}</p></div></div>
  <div class="stats" role="group" aria-label="Service status">
    ${counter("Services operational", o.operational, "", "#services")}
    ${counter("Services degraded", o.degraded, o.degraded ? "t-minor" : "", "#services")}
    ${counter("Services failing", o.offline, o.offline ? "t-major" : "", "#services")}
    ${counter("Builds running", o.progress, o.progress ? "t-active" : "", "#live")}
  </div>

  <section class="block" id="live"><div class="sechead"><h2 class="section-title">Live builds</h2>
    <span class="eyebrow">Refreshes every 10 s · estimates use the median of the last 20 successful runs</span></div>
    <div id="live-body" data-running="${running.map((r) => r.id).join(",")}">${liveSection(d)}</div></section>

  <section class="block" id="services"><div class="sechead"><h2 class="section-title">Services</h2>
    <span class="eyebrow">Hover a day for its numbers<span data-daystart></span></span></div>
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
        <span class="c" data-tt="${run.created_at}" title="${when(run.created_at)}">${ago(d.now, run.created_at)}</span>
        <span class="c hide-sm">${queued !== undefined ? `queued ${formatDuration(queued)}` : ""}</span>
        <span class="c hide-sm">${formatDuration(duration)}${delta !== undefined ? html` <span class="${delta > 60 ? "t-minor" : delta < -60 ? "t-ok" : ""}">${delta >= 0 ? "+" : "−"}${formatDuration(Math.abs(delta))}</span>` : ""}</span>
        <span class="c hide-sm"><a href="${run.url}" target="_blank" rel="noopener">#${String(run.id).slice(-6)} ${ICON.ext}</a></span>
      </summary><div class="runbody">
        <div class="mono">Started ${at(run.started_at)} · attempt ${run.attempt} · ${run.jobs.length} job${run.jobs.length === 1 ? "" : "s"}</div>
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
          <td class="mono" data-tt="${c.at}" title="${when(c.at)}">${ago(d.now, c.at)}</td><td>${run ? badge(run) : html`<span class="muted">—</span>`}</td></tr>`;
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
        return html`<tr><td class="mono" data-tt="${dep.at}" title="${when(dep.at)}">${ago(d.now, dep.at)}</td>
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
      const hours = cf.hourly.map((h) => Math.floor(Date.parse(h.hour) / 1000));
      return html`<div class="stats">
        ${stat("Requests", req.toLocaleString("en"), `${Math.round(req / 24).toLocaleString("en")} / hour`)}
        ${stat("Error rate", req ? `${((err / req) * 100).toFixed(2)}%` : "0%", `${err} errors`)}
        ${stat("CPU time", ms(weighted("cpuP50")), `p99 ${ms(weighted("cpuP99"))}`)}
        ${stat("Response time", ms(weighted("wallP50")), `p99 ${ms(weighted("wallP99"))}`)}
        ${stat("Website visitors", zoneToday ? zoneToday.visitors.toLocaleString("en") : "—", zoneToday ? `${zoneToday.pageViews} page views today` : "")}
      </div>
      <div class="grid2">
        ${box("Requests per hour", "last 24 hours", chart("requests", cf.hourly.map((h) => h.hour.slice(11, 13) + "h"), [
            { label: "Successful", color: "var(--s1)", values: cf.hourly.map((h) => h.requests - h.errors) },
            { label: "Errors", color: "var(--outage)", values: cf.hourly.map((h) => h.errors) }], { labelEvery: 4, times: hours, timeFormat: "t" }))}
        ${box("Response time per hour", "median · ms", chart("latency", cf.hourly.map((h) => h.hour.slice(11, 13) + "h"), [
            { label: "Median", color: "var(--s1)", values: cf.hourly.map((h) => Math.round(h.wallP50)) }], { labelEvery: 4, times: hours, timeFormat: "t",
            tips: cf.hourly.map((h, i) => `${tipAt(hours[i])}|median ${ms(h.wallP50)} · p99 ${ms(h.wallP99)} · CPU ${ms(h.cpuP50)}`) }))}
        ${box("Database queries per day", "14 days", chart("d1", last14.map(shortDate), [
            { label: "Reads", color: "var(--s1)", values: last14.map((x) => cf.d1.find((r) => r.date === x)?.reads ?? 0) },
            { label: "Writes", color: "var(--s2)", values: last14.map((x) => cf.d1.find((r) => r.date === x)?.writes ?? 0) }]))}
        ${box("1hrl.com visitors per day", "14 days", chart("visitors", last14.map(shortDate), [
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
      ${box("Active installs per day", "14 days", chart("installs", days14.map((x) => shortDate(x.day)), [{ label: "Installs", color: "var(--s1)", values: days14.map((x) => x.installs) }]))}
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
    ${box("Crashes and hangs per day", "14 days", chart("diagnostics", days14.map((x) => shortDate(x.day)), [
        { label: "Crashes", color: "var(--outage)", values: days14.map((x) => x.crashes) },
        { label: "Hangs", color: "var(--minor)", values: days14.map((x) => x.hangs) }], { width: 1150 }))}
    <h3 class="subtitle">Top problems</h3>
    ${d.signatures.length ? html`<div class="tbl"><table><tr><th>Type</th><th>Where</th><th class="n">Reports</th><th class="n">Installs</th><th>Versions</th><th>Last seen</th></tr>
      ${d.signatures.map((s) => html`<tr><td><span class="st"><i class="mark ${s.kind === "crash" ? "failure" : "minor"}"></i>${s.kind}</span></td>
        <td><span class="mono">${s.signature}</span><details class="table"><summary>Latest report</summary><pre>${s.detail.slice(0, 8000)}</pre></details></td>
        <td class="n">${s.count}</td><td class="n">${s.installs}</td><td class="mono">${s.versions}</td><td class="mono" data-tt="${s.last}">${ago(d.now, s.last)}</td></tr>`)}</table></div>`
    : html`<div class="empty">No crashes or hangs reported. iOS delivers MetricKit reports about once a day, the next time the app opens.</div>`}
  </section>

  <section class="block" id="errors"><div class="sechead"><h2 class="section-title">Server errors</h2>
    <span class="eyebrow">Unhandled API errors · kept 30 days</span></div>
    ${d.errors.length ? html`<div class="tbl"><table><tr><th>When</th><th>Request</th><th>Message</th></tr>
      ${d.errors.map((e) => html`<tr><td class="mono" data-tt="${e.at}" title="${when(e.at)}">${ago(d.now, e.at)}</td><td class="mono">${e.method} ${e.path}</td><td>${e.message}</td></tr>`)}</table></div>`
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
const zone=Intl.DateTimeFormat().resolvedOptions().timeZone;
const F={h:{hour:"numeric"},t:{hour:"numeric",minute:"2-digit"},ts:{hour:"numeric",minute:"2-digit",second:"2-digit"},
 dt:{month:"short",day:"numeric",hour:"numeric",minute:"2-digit"},d:{month:"short",day:"numeric"},
 full:{weekday:"short",month:"short",day:"numeric",year:"numeric",hour:"numeric",minute:"2-digit",second:"2-digit",timeZoneName:"short"}};
const dayKey=d=>d.toLocaleDateString("en-CA");
const local=(sec,f)=>{const d=new Date(sec*1000);if((f==="t"||f==="ts")&&dayKey(d)!==dayKey(new Date()))f="dt";return d.toLocaleString(undefined,F[f]||F.dt)};
const localize=root=>{root.querySelectorAll("[data-t]").forEach(el=>{el.textContent=local(+el.dataset.t,el.dataset.f);if(el.tagName==="TIME")el.title=local(+el.dataset.t,"full")});
 root.querySelectorAll("[data-tt]").forEach(el=>el.title=local(+el.dataset.tt,"full"))};
const tipText=s=>s.replace(/\\{\\{(\\d+):(\\w+)\\}\\}/g,(_,t,f)=>local(+t,f));
const z=document.getElementById("zone");if(z)z.textContent=" · "+(new Date().toLocaleTimeString(undefined,{timeZoneName:"short"}).split(" ").pop())+" ("+zone+")";
localize(document);
const ds=document.querySelector("[data-daystart]"),mid=new Date();mid.setUTCHours(0,0,0,0);
if(ds&&mid.getTimezoneOffset())ds.textContent=" · each day starts at "+mid.toLocaleTimeString(undefined,F.t)+" your time";
const place=(e,title,body)=>{tip.innerHTML="";const t=document.createElement("b");t.textContent=tipText(title);tip.append(t);
 if(body){tip.append(document.createTextNode(tipText(body)))}tip.style.display="block";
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
${"const ICONS="+JSON.stringify(STATE_ICON)+";"}
const ghJobs=new Map();let ghBlockedUntil=0;
const loadJobs=async run=>{const c=ghJobs.get(run);if(c&&(c.busy||Date.now()-c.at<20000)||Date.now()<ghBlockedUntil)return;
 ghJobs.set(run,{...(c||{}),busy:true,at:c?c.at:0});
 try{const r=await fetch("https://api.github.com/repos/${REPO}/actions/runs/"+run+"/jobs?filter=latest&per_page=50",{headers:{accept:"application/vnd.github+json"}});
  const left=r.headers.get("x-ratelimit-remaining");if(r.status===403||r.status===429||(left!==null&&+left<3))ghBlockedUntil=(+r.headers.get("x-ratelimit-reset")||Date.now()/1000+900)*1000;
  if(r.ok){const j=await r.json();ghJobs.set(run,{at:Date.now(),jobs:j.jobs||[]});fillSteps();return}}catch{}
 ghJobs.set(run,{...(ghJobs.get(run)||{}),busy:false,at:Date.now()})};
const stepState=s=>s.status!=="completed"?(s.status==="in_progress"?"running":"pending"):s.conclusion==="success"?"success":s.conclusion==="skipped"?"skipped":"failure";
const secs=v=>v==null?null:typeof v==="number"?v:Date.parse(v)/1000;
const fillSteps=()=>{const now=Date.now()/1000;document.querySelectorAll(".steplist").forEach(ol=>{
 const plan=JSON.parse(ol.dataset.plan||"[]"),stored=JSON.parse(ol.dataset.steps||"[]"),usual=n=>{const p=plan.find(x=>x.name===n);return p?p.seconds:null};
 const box=ol.closest("details"),src=box&&box.querySelector("[data-src]");let rows=[],label="";
 const live=ol.dataset.state==="running"||ol.dataset.state==="queued";
 if(live)loadJobs(ol.dataset.run);
 const gj=live&&ghJobs.get(ol.dataset.run),job=gj&&gj.jobs&&gj.jobs.find(j=>j.name===ol.dataset.job);
 const real=job&&job.steps&&job.steps.length?job.steps:stored.length?stored:null;
 if(real){label=job?"Live from GitHub · updated "+local(gj.at/1000,"ts"):"";
  rows=real.map(s=>{const st=stepState(s),a=secs(s.started_at),b=secs(s.completed_at),u=usual(s.name);
   return{name:s.name,state:st,time:st==="skipped"?"skipped":st==="running"&&a?{since:a}:a&&b?fmt(b-a):u!=null?"usually "+fmt(u):"",
    note:st==="running"&&u!=null?"usually "+fmt(u):""}});
  if(live&&plan.length>rows.length)plan.slice(rows.length).forEach(p=>{if(!rows.some(r=>r.name===p.name))rows.push({name:p.name,state:"pending",time:"usually "+fmt(p.seconds),note:""})});
 }else if(plan.length&&ol.dataset.jobStart){label="Estimated from usual step times";const el=now-+ol.dataset.jobStart;let acc=0,cur=-1;
  rows=plan.map((p,i)=>{const from=acc;acc+=p.seconds;let st="pending";if(el>=acc&&i<plan.length-1)st="success";else if(cur<0){cur=i;st="running"}
   return{name:p.name,state:st,time:st==="success"?"~"+fmt(p.seconds):st==="running"?{since:+ol.dataset.jobStart+from}:"usually "+fmt(p.seconds),note:st==="running"?"usually "+fmt(p.seconds):""}});
 }else if(plan.length){label="Usual steps";rows=plan.map(p=>({name:p.name,state:"pending",time:"usually "+fmt(p.seconds),note:""}))}
 if(src)src.textContent=label;
 const total=rows.length,at=rows.findIndex(r=>r.state==="running");
 const sa=box&&box.querySelector("[data-stepat]");if(sa)sa.textContent=live&&at>=0?" · step "+(at+1)+" of "+total:"";
 ol.replaceChildren(...rows.map((r,i)=>{const li=document.createElement("li");li.className=r.state==="running"?"now":r.state==="pending"?"later":"";
  li.innerHTML=ICONS[r.state]||ICONS.pending;const n=document.createElement("span");n.className="n";n.textContent=i+1;
  const name=document.createElement("span");name.className="sname";name.textContent=r.name.replace(/@[0-9a-f]{40}$/,"");if(r.note){const k=document.createElement("span");k.className="note";k.textContent=r.note;name.append(k)}
  const t=document.createElement("span");t.className="mono";if(r.time&&r.time.since){t.dataset.since=r.time.since;t.textContent=fmt(now-r.time.since)}else t.textContent=r.time||"";
  li.append(n,name,t);return li}));
 if(!rows.length)ol.innerHTML="<li class=later><span></span><span></span><span class=sname>"+(ol.dataset.state==="queued"?"Waiting for the jobs before it to finish":"No step details yet")+"</span><span></span></li>"})};
const tick=()=>{const now=Date.now()/1000;
 document.querySelectorAll("[data-since]").forEach(e=>e.textContent=fmt(now-+e.dataset.since));
 document.querySelectorAll(".build[data-live]").forEach(c=>{const start=+c.dataset.start,exp=+c.dataset.expected||0,el=now-start;
 const e=c.querySelector("[data-elapsed]");if(e)e.textContent=fmt(el);if(!exp)return;
 const over=el>exp;c.classList.toggle("over",over);
 const l=c.querySelector("[data-left]"),ll=c.querySelector("[data-left-label]");if(l){l.textContent=over?fmt(el-exp):"~"+fmt(exp-el);l.classList.toggle("t-minor",over)}
 if(ll)ll.textContent=over?"Over usual by":"Time left";
 const pct=c.querySelector("[data-pct]");if(pct)pct.textContent=over?fmt(el-exp)+" over usual":Math.round(el/exp*100)+"% of usual time";
 const bar=c.querySelector("[data-bar]");if(bar)bar.setAttribute("width",Math.round(Math.min(.99,el/exp)*90)*4)})};
setInterval(tick,1000);setInterval(fillSteps,5000);fillSteps();tick();
const refresh=document.getElementById("refresh"),body=document.getElementById("live-body"),updated=document.getElementById("updated");
const busy=on=>{if(on)refresh.classList.add("spin");else setTimeout(()=>refresh.classList.remove("spin"),500)};
refresh.addEventListener("click",()=>{busy(true);location.reload()});
const poll=async()=>{busy(true);try{const r=await fetch("/live",{headers:{accept:"application/json"},cache:"no-store"});if(r.status===401||r.redirected){location.reload();return}
 const j=await r.json();if(j.running!==body.dataset.running){location.reload();return}
 const closed=new Set([...body.querySelectorAll("details.bsteps:not([open])")].map(d=>d.dataset.key));
 body.innerHTML=j.html;body.querySelectorAll("details.bsteps").forEach(d=>{if(closed.has(d.dataset.key))d.open=false});
 localize(body);fillSteps();tick();updated.dataset.t=Math.floor(Date.now()/1000);localize(updated.parentElement)}catch{}busy(false)};
setInterval(poll,10000);setTimeout(()=>location.reload(),5*60*1000);
const links=[...document.querySelectorAll("nav.main a")],secs2=links.map(a=>document.querySelector(a.getAttribute("href")));
addEventListener("scroll",()=>{let i=0;secs2.forEach((s,k)=>{if(s&&s.getBoundingClientRect().top<120)i=k});links.forEach((a,k)=>a.classList.toggle("on",k===i))},{passive:true});
})();
</script>`;
