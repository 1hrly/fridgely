import { html, raw } from "hono/html";
import type { HtmlEscapedString } from "hono/utils/html";
import { STATS_ICON_LINKS } from "../routes/icons";
import { PLAYER, type Pose, mascot } from "./art";
import { TOKEN_URL } from "./cloudflare";
import { type Collected, type DayMark, type Group, type Service, DAYS, ago, formatDuration, overall } from "./data";
import { type Job, type Run, REPO, jobRunning, runDuration, timeLeft } from "./github";

type H = HtmlEscapedString | Promise<HtmlEscapedString>;

// Design system copied from the Cloudflare status page ("Kumo" tokens), without its branding:
// - No cards, shadows or rounded containers. A 2px rule under each section title, 1px hairlines between rows.
// - One typeface: SF Pro Rounded, through the system font stack (Apple's license forbids serving it as a web font).
//   No letter-spacing anywhere; tabular figures only where numbers line up (tables, values, durations).
// - Four text sizes: 13 px meta, 15 px body, 17 px section titles, 24 px for the headline and big numbers.
// - Warm off-white surfaces. Color is reserved for status marks and for Sprig, the app's mascot.
// - Words only where they add something: no explanations of how a number is measured, no repeated keys.
const STYLE = raw(`<style>
:root{color-scheme:light dark;
--canvas:#fdfdfc;--base:#fff;--recessed:#f9f7f6;--fill:#f0ebe8;--interact:#d9d2ce;
--line:rgba(38,38,38,.1);--hairline:#f0f0f0;
--text-strong:#171717;--text:#262626;--text-subtle:#707070;--text-placeholder:#a1a1a1;
--brand:#d04400;--brand-hover:#b33a00;--link:#c33d08;
--ok:#009966;--minor:#f0b100;--major:#ff6900;--outage:#fb2c36;--info:#2b7fff;
--success-text:#006045;--warning-text:#894b00;--danger-text:#c10007;--info-text:#193cb8;
--s1:#8c8480;--s2:var(--interact);--header:rgba(253,253,252,.85);
--sans:ui-rounded,"SF Pro Rounded",-apple-system,BlinkMacSystemFont,system-ui,"Segoe UI",Roboto,"Helvetica Neue",Arial,sans-serif;
--code:ui-monospace,"SF Mono",SFMono-Regular,Menlo,Consolas,monospace}
@media (prefers-color-scheme:dark){:root{
--canvas:#121110;--base:#171615;--recessed:#1d1b1a;--fill:#2b2725;--interact:#46403c;
--line:rgba(245,240,237,.13);--hairline:rgba(245,240,237,.07);
--text-strong:#fafafa;--text:#ededed;--text-subtle:#a1a1a1;--text-placeholder:#737373;
--brand:#f05a1a;--brand-hover:#ff7a3d;--link:#ff8a4c;
--ok:#00bc7d;--minor:#fdc700;--major:#ff8904;--outage:#ff6467;--info:#51a2ff;
--success-text:#5ee9b5;--warning-text:#ffdf20;--danger-text:#ffa2a2;--info-text:#8ec5ff;
--s1:#8f8782;--s2:#4a4440;--header:rgba(18,17,16,.85)}}
*{box-sizing:border-box}html{scroll-padding-top:64px}@media(max-width:999px){html{scroll-padding-top:100px}}
html{-webkit-text-size-adjust:100%;text-size-adjust:100%}
body{margin:0;background:var(--canvas);color:var(--text);font:400 15px/22px var(--sans);-webkit-font-smoothing:antialiased;-webkit-tap-highlight-color:transparent}
a{color:var(--link);text-decoration:none}a:hover{text-decoration:underline;text-underline-offset:.15em}
:focus-visible{outline:2px solid var(--brand);outline-offset:2px}
.wrap{--pad:20px;max-width:1120px;margin:0 auto;padding:0 max(var(--pad),env(safe-area-inset-right)) 0 max(var(--pad),env(safe-area-inset-left))}
@media(min-width:640px){.wrap{--pad:32px}}
.meta{font-size:13px;line-height:18px;color:var(--text-subtle)}
.sr{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
.t-ok{color:var(--success-text)}.t-minor{color:var(--warning-text)}.t-major{color:var(--danger-text)}.t-active{color:var(--info-text)}
header.top{position:sticky;top:0;z-index:40;border-bottom:1px solid var(--hairline);background:var(--header);backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px)}
.bar{display:flex;align-items:center;gap:2px;height:52px}
.brand{display:flex;align-items:center;gap:8px;margin-right:16px;color:var(--text-strong);font-weight:600}
.brand:hover{text-decoration:none}
.appicon{display:block;width:28px;height:28px}
nav.main{display:flex;gap:2px;flex:1}
@media(max-width:999px){.bar{flex-wrap:wrap;height:auto}.bar>.brand,.bar>.right{height:52px}
 nav.main{order:3;flex:0 0 calc(100% + 2 * var(--pad));margin:0 calc(-1 * var(--pad));padding:0 var(--pad) 8px;overflow-x:auto;scrollbar-width:none;overscroll-behavior-x:contain}
 nav.main::-webkit-scrollbar{display:none}}
nav.main a,.navlink,button.text{display:inline-flex;align-items:center;gap:4px;padding:5px 10px;border:0;border-radius:6px;background:none;font:400 14px/20px var(--sans);color:var(--text-subtle);white-space:nowrap;cursor:pointer;transition:color .1s,background-color .1s}
nav.main a:hover,.navlink:hover,button.text:hover{color:var(--text);background:var(--recessed);text-decoration:none}
nav.main a.on{color:var(--text);background:var(--fill)}
.right{margin-left:auto;display:flex;align-items:center;gap:2px}.right form{margin:0}@media(max-width:639px){.navlink.ext{display:none}}
.iconbtn{display:inline-grid;place-items:center;width:32px;height:32px;padding:0;border:0;border-radius:6px;background:none;color:var(--text-subtle);cursor:pointer}
.iconbtn:hover{background:var(--recessed);color:var(--text)}.iconbtn svg{width:16px;height:16px}
.spin svg{animation:spin .5s ease-in-out infinite}@keyframes spin{to{transform:rotate(360deg)}}
main{padding:24px 0 64px}
.hero{display:flex;align-items:center;gap:16px;margin:0 0 36px}
.hero .sprig{flex:none;width:88px;height:88px}
.hero h1{margin:0;font-size:24px;line-height:30px;font-weight:600;color:var(--text-strong);text-wrap:balance}
.hero p{margin:4px 0 0}
section.block{margin:0 0 52px}
.sechead{display:flex;align-items:baseline;justify-content:space-between;gap:4px 16px;flex-wrap:wrap;padding-bottom:8px;border-bottom:2px solid var(--line)}
.sechead h2{margin:0;font-size:17px;line-height:24px;font-weight:600;color:var(--text-strong)}
h3.sub{margin:32px 0 0;padding-bottom:8px;font-size:15px;line-height:22px;font-weight:600;color:var(--text-strong);border-bottom:1px solid var(--line)}
.keys{display:flex;flex-wrap:wrap;align-items:center;gap:4px 14px}.keys>span{display:inline-flex;align-items:center;gap:6px}
.mark{display:inline-block;width:3px;height:12px;border-radius:1px;background:var(--text-placeholder);flex:none}
.mark.ok,.mark.success{background:var(--ok)}.mark.minor{background:var(--minor)}.mark.major{background:var(--major)}.mark.failure,.mark.outage{background:var(--outage)}
.mark.active{background:var(--info)}.mark.none{background:var(--fill)}
.st{display:inline-flex;align-items:center;gap:6px;white-space:nowrap}
details.group>summary{display:flex;align-items:center;gap:4px;padding:20px 0 6px;cursor:pointer;list-style:none;font-size:13px;line-height:18px;font-weight:600;color:var(--text-subtle);border-bottom:1px solid var(--hairline)}
details.group>summary::-webkit-details-marker{display:none}details.group>summary:hover{color:var(--text)}
.chev{width:14px;height:14px;flex:none;transition:transform .1s}details[open]>summary .chev{transform:rotate(90deg)}
.svc{display:grid;grid-template-columns:minmax(0,1fr);gap:10px 40px;padding:14px 0;border-bottom:1px solid var(--hairline)}
@media(min-width:860px){.svc{grid-template-columns:minmax(0,300px) minmax(0,1fr);align-items:center}}
.svchead{display:flex;align-items:center;gap:8px;min-width:0}
.svchead h3{margin:0;min-width:0;font-size:15px;line-height:22px;font-weight:600;color:var(--text-strong)}
.svchead h3 a{color:inherit}
.svcstate{margin-left:auto;font-size:13px;line-height:18px;font-weight:500;white-space:nowrap}
.facts{display:flex;flex-wrap:wrap;gap:6px 24px;margin:6px 0 0 24px}.facts div{min-width:0}
.facts dt{font-size:13px;line-height:18px;color:var(--text-subtle)}
.facts dd{margin:0;font-size:15px;line-height:22px;font-weight:600;color:var(--text-strong);font-variant-numeric:tabular-nums}
.icon{width:16px;height:16px;flex:none}
.icon.operational{color:var(--ok)}.icon.degraded{color:var(--minor)}.icon.offline{color:var(--outage)}.icon.progress{color:var(--info)}
.svcbar{min-width:0}
.tlwrap{overflow:hidden}.tl{display:block;width:100%;height:24px}
.tltrack{width:300%;margin-left:-200%}.d90{display:none}@media(min-width:640px){.tltrack{width:100%;margin-left:0}.d90{display:inline}.d30{display:none}}
.tl .ok{fill:var(--ok)}.tl .minor{fill:var(--minor)}.tl .major{fill:var(--major)}.tl .outage{fill:var(--outage)}.tl .active{fill:var(--info)}.tl .none{fill:var(--fill)}
.tl .cur{fill:var(--text-strong);opacity:0;pointer-events:none}.tl:hover .cur{opacity:.3}
.plus{display:flex;align-items:center;gap:2px;margin:6px 0 0 auto;padding:2px 0;border:0;background:none;font:400 13px/18px var(--sans);color:var(--text-subtle);cursor:pointer}
.plus:hover{color:var(--text)}.plus svg{width:12px;height:12px}.plus[aria-expanded=true] svg{transform:rotate(90deg)}
.svc .issues{grid-column:1/-1}
.issues ul{margin:0;padding:0;list-style:none;display:grid;gap:6px;font-size:14px;line-height:20px}
.issues li{display:grid;grid-template-columns:3px 56px minmax(0,1fr);gap:10px;align-items:center}
.si{display:inline-block;width:16px;height:16px;flex:none;vertical-align:-3px}.si.lg{width:20px;height:20px}
.si.ok{color:var(--ok)}.si.bad{color:var(--outage)}.si.run{color:var(--info);animation:rot 1s linear infinite}.si.wait{color:var(--text-placeholder)}
@keyframes rot{to{transform:rotate(360deg)}}
.lastbuild{display:grid;grid-template-columns:20px minmax(0,1fr) auto;gap:2px 10px;align-items:start;padding:14px 0;border-bottom:1px solid var(--hairline)}
.lastbuild .si{margin-top:3px}.lastbuild .title{font-weight:600;color:var(--text-strong)}.lastbuild .meta.r{text-align:right;font-variant-numeric:tabular-nums}
.build{padding:16px 0;border-bottom:1px solid var(--hairline)}
.bhead{display:grid;grid-template-columns:20px minmax(0,1fr) auto;gap:2px 10px;align-items:start}
.bhead .si{margin-top:2px}.bhead h3{margin:0;font-size:17px;line-height:24px;font-weight:600}.bhead h3 a{color:var(--text-strong)}
.bbody{margin-left:30px}.bbody .facts{margin:12px 0 0}
.prog{display:block;width:100%;height:16px;margin:14px 0 6px}
.prog .track{fill:var(--fill)}.prog .done{fill:var(--info)}.over .prog .done{fill:var(--minor)}
.prog .sweep{animation:sweep 1.8s steps(117) infinite}@keyframes sweep{from{transform:translateX(-108px)}to{transform:translateX(360px)}}
.progfoot{display:flex;justify-content:space-between;gap:12px;font-variant-numeric:tabular-nums}
.jobgraph{list-style:none;margin:16px 0 0;padding:0;display:flex;flex-wrap:wrap;gap:8px 36px}
.jn{position:relative;display:flex;align-items:center;gap:8px;min-width:180px;padding:6px 10px;border:1px solid var(--line);border-radius:6px;background:var(--base);font-size:14px;line-height:20px}
.jn .jname{font-weight:600;color:var(--text-strong)}.jn .meta{margin-left:auto;padding-left:16px;font-variant-numeric:tabular-nums}
.jn+.jn::before{content:"";position:absolute;right:100%;top:50%;width:36px;border-top:1px solid var(--interact)}
@media(max-width:639px){.jobgraph{flex-direction:column;gap:12px}.jn+.jn::before{right:auto;left:18px;top:auto;bottom:100%;width:0;height:12px;border-top:0;border-left:1px solid var(--interact)}}
.bsteps{margin-top:12px}
.bsteps summary{display:flex;align-items:center;gap:6px;padding:6px 0;cursor:pointer;list-style:none;font-size:14px;line-height:20px;font-weight:600}
.bsteps summary::-webkit-details-marker{display:none}.bsteps summary .meta{font-weight:400}
.steplist{list-style:none;margin:0;padding:0}
.steplist li{display:grid;grid-template-columns:16px 20px minmax(0,1fr) auto;gap:8px;align-items:center;padding:5px 0;border-top:1px solid var(--hairline);font-size:14px;line-height:20px}
.steplist .n{font-size:13px;color:var(--text-subtle);text-align:right;font-variant-numeric:tabular-nums}
.steplist .meta{text-align:right;white-space:nowrap;font-variant-numeric:tabular-nums}
.steplist li.now{background:var(--recessed);margin:0 -8px;padding:5px 8px}.steplist li.now .sname{font-weight:600;color:var(--text-strong)}
.steplist li.later .sname{color:var(--text-subtle)}
.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:0 16px;border-bottom:1px solid var(--hairline)}
.stat{display:flex;flex-direction:column;gap:2px;min-width:0;padding:14px 0}
.num{font-size:24px;line-height:30px;font-weight:600;color:var(--text-strong);font-variant-numeric:tabular-nums}
.tbl{overflow-x:auto}
table{width:100%;border-collapse:collapse;font-size:14px;line-height:20px;font-variant-numeric:tabular-nums}
th{text-align:left;font-size:13px;line-height:18px;font-weight:400;color:var(--text-subtle);padding:10px 12px 8px;border-bottom:1px solid var(--line);white-space:nowrap}
td{padding:9px 12px;border-bottom:1px solid var(--hairline);vertical-align:top}
th:first-child,td:first-child{padding-left:0}th:last-child,td:last-child{padding-right:0}
td.n,th.n{text-align:right;white-space:nowrap}td strong{font-weight:600;color:var(--text-strong)}.code{overflow-wrap:anywhere}
@media(max-width:639px){.w{display:none}th,td{padding-left:8px;padding-right:8px}
 table.stack,table.stack tbody{display:block}table.stack tr:first-child{display:none}
 table.stack tr{display:grid;grid-template-columns:minmax(0,1fr) auto;gap:2px 12px;padding:10px 0;border-bottom:1px solid var(--hairline)}
 table.stack td{padding:0;border:0}table.stack td.lead{grid-column:1/-1;order:-1;color:var(--text-strong)}table.stack td.sub{font-size:13px;line-height:18px;color:var(--text-subtle)}
 table.stack td.end{order:2;text-align:right;white-space:nowrap}}
.grid2{display:grid;gap:8px 40px;grid-template-columns:minmax(0,1fr)}@media(min-width:860px){.grid2{grid-template-columns:repeat(2,minmax(0,1fr))}}
.chartbox{min-width:0;padding-top:20px}
.charthead{display:flex;align-items:baseline;justify-content:space-between;gap:12px;margin-bottom:8px}
.charthead h3{margin:0;font-size:15px;line-height:22px;font-weight:600;color:var(--text-strong)}
.chart{display:grid;grid-template-columns:32px minmax(0,1fr);grid-template-rows:auto 20px}
.chart .plot{display:block;width:100%;overflow:visible}
.chart .yl,.chart .xl{position:relative;font-size:11px;line-height:14px;color:var(--text-subtle);font-variant-numeric:tabular-nums}
.chart .yl span{position:absolute;right:8px;transform:translateY(-50%);white-space:nowrap}
.chart .xl{grid-column:2}.chart .xl span{position:absolute;top:5px;transform:translateX(-50%);white-space:nowrap}@media(max-width:479px){.chart .xl .alt{display:none}}
.plot line{vector-effect:non-scaling-stroke}.plot .grid{stroke:var(--hairline)}.plot .base{stroke:var(--line)}.plot .med{stroke:var(--text-subtle);stroke-dasharray:3 3}
.keys i.dash{width:14px;height:0;border-top:1.5px dashed var(--text-subtle);border-radius:0;background:none}
.runs details{border-bottom:1px solid var(--hairline)}.runs details.older{border:0}
.runs summary.olderhead{display:block;padding:10px 0;color:var(--link);font-size:14px;line-height:20px;cursor:pointer;list-style:none}details.older[open]>summary.olderhead{display:none}
.runs summary{display:grid;grid-template-columns:20px minmax(0,1fr) auto;gap:2px 16px;padding:10px 0;cursor:pointer;list-style:none;align-items:start}
@media(min-width:860px){.runs summary{grid-template-columns:20px minmax(0,1fr) 120px 80px}}
.runs summary::-webkit-details-marker{display:none}.runs summary:hover .title{color:var(--link)}
.runs summary .si{margin-top:3px}
.runs .title{display:block;font-size:15px;line-height:22px;font-weight:600;color:var(--text-strong);overflow:hidden;text-overflow:ellipsis;white-space:nowrap;transition:color .1s}
.runs .c{font-size:13px;line-height:22px;color:var(--text-subtle);text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
.runs .dur{display:none}@media(min-width:860px){.runs .dur{display:block}}
@media(max-width:639px){.runs .title{white-space:normal;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical}}
.runbody{padding:0 0 14px 36px;font-size:14px;line-height:20px}
.job{margin-top:12px}.job h4{display:flex;align-items:center;gap:8px;margin:0 0 6px;font-size:14px;line-height:20px;font-weight:600}
.steps{display:grid;gap:4px}
.step{display:grid;grid-template-columns:minmax(0,1fr) 64px 160px;gap:12px;align-items:center;font-size:13px;line-height:18px}
@media(max-width:639px){.step{grid-template-columns:minmax(0,1fr) 52px 72px;gap:8px}}
.step .sn{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:var(--text-subtle)}.step .sd{text-align:right;font-variant-numeric:tabular-nums}
.wf{height:8px;background:var(--fill);border-radius:1px;position:relative}.wf>i{position:absolute;top:0;bottom:0;border-radius:1px;background:var(--s1)}
.wf>i.failure{background:var(--outage)}.wf>i.running{background:var(--info)}
details.report summary{cursor:pointer;font-size:13px;line-height:18px;color:var(--text-subtle);margin-top:4px}details.report summary:hover{color:var(--text)}
pre{white-space:pre-wrap;word-break:break-all;font:11px/1.45 var(--code);max-height:22rem;overflow:auto;background:var(--recessed);border-left:2px solid var(--line);padding:12px;margin:8px 0 0}
code,.code{font:12px/16px var(--code)}code{background:var(--fill);color:var(--text);border-radius:4px;padding:1px 5px;white-space:nowrap}
.empty{padding:14px 0;border-bottom:1px solid var(--hairline);color:var(--text-subtle)}
.empty p{margin:0 0 4px;max-width:44rem}
.tip{position:fixed;z-index:60;pointer-events:none;background:var(--text-strong);color:var(--canvas);padding:6px 8px;border-radius:4px;font:400 13px/18px var(--sans);max-width:min(320px,calc(100vw - 16px));display:none}
.tip b{display:block;font-weight:600}
.login{max-width:320px;margin:10vh auto 0;display:flex;flex-direction:column;align-items:center;text-align:center}
.login .sprig{width:168px;height:168px}
.login h1{margin:8px 0 24px;font-size:24px;line-height:30px;font-weight:600;color:var(--text-strong)}
.login p{margin:0 0 16px;color:var(--text-subtle)}
.login input{display:block;width:100%;height:44px;padding:0 14px;border:1px solid var(--line);border-radius:8px;background:var(--base);color:var(--text);font:400 16px/24px var(--sans);transition:border-color .1s}
.login input:hover{border-color:var(--interact)}.login input:focus{outline:2px solid var(--brand);outline-offset:-1px}
.login .err{margin:10px 0 0;color:var(--danger-text)}
.pw{position:relative;width:100%}.pw input{padding-right:72px}
.show{position:absolute;top:4px;right:4px;height:36px;padding:0 12px;border:0;border-radius:6px;background:none;color:var(--text-subtle);font:500 13px/18px var(--sans);cursor:pointer}
.show:hover,.show:active{color:var(--text);background:var(--recessed)}
.btn{display:flex;align-items:center;justify-content:center;width:100%;height:44px;margin-top:12px;border:0;border-radius:8px;background:var(--brand);color:#fff;font:600 15px/20px var(--sans);cursor:pointer;transition:background-color .1s}
.btn:hover{background:var(--brand-hover)}
@media(max-width:639px){.hero .sprig{width:72px;height:72px}.hero h1{font-size:21px;line-height:27px}.runbody{padding-left:0}.bbody{margin-left:0}}
@media(max-width:639px){code{white-space:normal;overflow-wrap:anywhere}}
@media(pointer:coarse){.iconbtn{width:44px;height:44px}button.text,.navlink{min-height:44px}nav.main a{padding:8px 12px}
 .plus{margin-top:0;padding:12px 0 8px 16px}.runs summary{padding:12px 0}details.group>summary{padding-top:24px;padding-bottom:10px}
 .iconbtn:active,button.text:active,nav.main a:active{background:var(--fill)}.runs summary:active .title,.plus:active{color:var(--text)}}
@media(prefers-reduced-motion:reduce){*{transition:none!important}.spin svg,.prog .sweep,.si.run{animation:none}}
</style>`);

const ICON = {
  operational: raw(`<svg class="icon operational" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><path d="M4.8 8.2l2.1 2.1 4.3-4.5" fill="none" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  degraded: raw(`<svg class="icon degraded" viewBox="0 0 16 16" aria-hidden="true"><path d="M8 1.5l7 12.5H1z" fill="currentColor"/><path d="M8 6v3.6" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round"/><circle cx="8" cy="11.7" r=".9" fill="var(--base)"/></svg>`),
  offline: raw(`<svg class="icon offline" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><path d="M5.5 5.5l5 5M10.5 5.5l-5 5" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round"/></svg>`),
  progress: raw(`<svg class="icon progress" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7" fill="currentColor"/><path d="M8 4.5V8l2.4 1.6" fill="none" stroke="var(--base)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  chevron: raw(`<svg class="chev" viewBox="0 0 16 16" aria-hidden="true"><path d="M6 3.5L10.5 8 6 12.5" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`),
  refresh: raw(`<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M13.25 8A5.25 5.25 0 1 1 11.7 4.3"/><path d="M13.25 2.25V5.5H10"/></svg>`),
  ext: raw(`<svg viewBox="0 0 12 12" width="10" height="10" aria-hidden="true"><path d="M4.5 2.5h5v5M9.5 2.5L3 9" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"/></svg>`),
};
const APP_ICON = raw(`<img class="appicon" src="/icon-64.png" width="28" height="28" alt="">`);

/** Escapes text placed inside raw SVG strings. */
const esc = (value: string) => value.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);
const shortDate = (iso: string) => new Date(iso + "T00:00:00Z").toLocaleDateString("en", { month: "short", day: "numeric", timeZone: "UTC" });
type TimeFormat = "t" | "ts" | "dt" | "d";
/** A moment the browser rewrites into the viewer's own time zone; the UTC text is only the fallback. */
const at = (epoch: number, format: TimeFormat = "dt") => {
  const iso = new Date(epoch * 1000).toISOString();
  const text = format === "t" ? iso.slice(11, 16) + " UTC" : format === "ts" ? iso.slice(11, 19) + " UTC" : format === "d" ? shortDate(iso.slice(0, 10))
    : iso.slice(0, 16).replace("T", " ") + " UTC";
  return html`<time datetime="${iso}" data-t="${epoch}" data-f="${format}">${text}</time>`;
};
/** "3h ago" whose hover title the browser fills with the full local time. */
const since = (now: number, epoch: number) => html`<span data-tt="${epoch}">${ago(now, epoch)}</span>`;
/** The same inside tooltip text, which the browser fills in when it shows the tooltip. */
const tipAt = (epoch: number, format: TimeFormat = "dt") => `{{${epoch}:${format}}}`;
const plural = (n: number, word: string) => `${n} ${word}${n === 1 ? "" : "s"}`;
const list = (names: string[]) => names.length < 2 ? names.join("") : `${names.slice(0, -1).join(", ")} and ${names.at(-1)}`;

// Pattern ids only need to be unique within one page.
let uid = 0;
const nextId = () => `p${(++uid).toString(36)}`;
/** One day per 4 user units: a 3-wide bar and a 1-wide gap, so 90 days span 359. */
const PITCH = 4;
const tick = (id: string, cls: string) =>
  `<pattern id="${id}" width="${PITCH}" height="16" patternUnits="userSpaceOnUse"><rect width="3" height="16" rx="1" class="${cls}"/></pattern>`;

export const shell = (title: string, body: H, script = "") => html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<meta name="robots" content="noindex"><title>${title}</title>
<meta name="theme-color" content="#fdfdfc" media="(prefers-color-scheme: light)"><meta name="theme-color" content="#121110" media="(prefers-color-scheme: dark)">
<meta name="apple-mobile-web-app-title" content="Fridgely"><meta name="apple-mobile-web-app-capable" content="yes"><meta name="mobile-web-app-capable" content="yes">
${STATS_ICON_LINKS}
${STYLE}</head><body>${body}
<div class="tip" id="tip" role="tooltip"></div>${raw(script)}</body></html>`;

/** The public face of the panel: only an enter-password prompt and a password box. */
const gate = (title: string, body: H, script = "") => html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<meta name="robots" content="noindex"><title>${title}</title>
<meta name="theme-color" content="#fdfdfc" media="(prefers-color-scheme: light)"><meta name="theme-color" content="#121110" media="(prefers-color-scheme: dark)">
${STATS_ICON_LINKS}
${STYLE}</head><body>${body}${raw(script)}</body></html>`;

export const setupPage = () => gate("Enter password", html`<main class="wrap"><form class="login" method="post" action="/login">
  <h1>Enter password</h1>
  <label class="sr" for="password">Password</label>
  <input id="password" type="password" name="password" required autofocus autocomplete="current-password"
    autocapitalize="none" autocorrect="off" spellcheck="false">
  <button class="btn" type="submit">Enter</button></form></main>`);

/** Why the last sign-in didn't work, in words the owner can act on from a phone. */
export type SignInProblem = "wrong" | "busy" | "blocked" | "nocookie";
const SIGN_IN_PROBLEM: Record<SignInProblem, string> = {
  wrong: "Wrong password",
  busy: "Too many tries. Wait a minute.",
  blocked: "Sign-in was blocked. Try again.",
  nocookie: "Your browser didn't keep the sign-in. Allow cookies for this site and try again.",
};
// A Show button, because a phone keyboard hides what was typed; typing is never capitalized or corrected.
const SHOW_PASSWORD = `<script>document.querySelector(".show").addEventListener("click",e=>{const i=document.getElementById("password"),b=e.currentTarget,on=i.type==="password";
i.type=on?"text":"password";b.textContent=on?"Hide":"Show";b.setAttribute("aria-pressed",String(on));i.focus()})</script>`;

export const loginPage = (problem?: SignInProblem) => gate("Enter password", html`<main class="wrap"><form class="login" method="post" action="/login">
  <h1>Enter password</h1>
  <label class="sr" for="password">Password</label>
  <div class="pw"><input id="password" type="password" name="password" required autofocus autocomplete="current-password"
    autocapitalize="none" autocorrect="off" spellcheck="false"><button class="show" type="button" aria-pressed="false" aria-controls="password">Show</button></div>
  ${problem ? html`<p class="err" role="alert">${SIGN_IN_PROBLEM[problem]}</p>` : ""}
  <button class="btn" type="submit">Enter</button></form></main>`, SHOW_PASSWORD);

// ---------- services ----------

function timeline(history: DayMark[], label: string) {
  // Paint the most common state with a repeating pattern, then draw a rect only for the days that differ.
  const counts = new Map<string, number>();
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
    aria-label="${DAYS}-day history for ${label}: ${plural(problems, "day")} with problems"
    data-end="${history.at(-1)?.date ?? ""}" data-notes="${JSON.stringify(history.map((m) => m.note))}">${raw(bars)}</svg></div></div>`;
}

const STATUS_WORD: Record<Service["status"], [string, string]> = {
  operational: ["Operational", "t-ok"], degraded: ["Degraded", "t-minor"], offline: ["Failing", "t-major"], progress: ["Building", "t-active"] };

/** One status track as a band: name and status, its own numbers, then its bar. */
function serviceRow(service: Service) {
  const [word, tone] = STATUS_WORD[service.status];
  const panel = nextId();
  const problems = service.history.filter((m) => m.level === "major" || m.level === "minor").reverse();
  const title = service.link ? html`<a href="${service.link}" target="_blank" rel="noopener">${service.name}</a>`
    : service.anchor ? html`<a href="#${service.anchor}">${service.name}</a>` : service.name;
  return html`<div class="svc">
    <div><div class="svchead">${ICON[service.status]}<h3 title="${service.measures}">${title}</h3><span class="svcstate ${tone}">${word}</span></div>
      <dl class="facts">${service.facts.map((f) => html`<div><dt>${f.label}</dt><dd class="${f.tone ? `t-${f.tone}` : ""}">${f.value}</dd></div>`)}</dl></div>
    <div class="svcbar">${timeline(service.history, service.name)}
      ${problems.length ? html`<button class="plus" type="button" aria-expanded="false" aria-controls="${panel}">${plural(problems.length, "problem day")}${ICON.chevron}</button>` : ""}</div>
    ${problems.length ? html`<div class="issues" id="${panel}" hidden><ul>${problems.slice(0, 8).map((m) =>
      html`<li><i class="mark ${m.level}"></i><span class="meta">${shortDate(m.date)}</span><span>${m.note}</span></li>`)}</ul></div>` : ""}
  </div>`;
}

const groupBlock = (group: Group) => html`<details class="group" open><summary>${ICON.chevron}${group.name}</summary>
  ${group.services.map(serviceRow)}</details>`;

// ---------- charts ----------

type Series = { label: string; color: string; values: number[] };
type ChartOptions = { format?: (v: number) => string; barColors?: string[]; tips?: string[]; median?: number; height?: number; labelEvery?: number;
  /** The width the chart usually gets on a computer, in CSS pixels, which caps how fat a bar grows: 520 for half-width blocks, 1056 for full width. */
  width?: number; decimals?: boolean;
  /** Epoch seconds per label: axis labels and tooltips then show the viewer's local time. */ times?: number[]; timeFormat?: "t" | "d";
  /** Label only where the text changes, for bars that share dates. */ dedupe?: boolean };

/**
 * A bar chart that fits any screen: the bars sit in an SVG stretched to the column's width at a fixed height in pixels,
 * and the axis labels are HTML beside and under it, so their text stays 11 px on a phone and on a wide screen alike.
 */
function chart(id: string, labels: string[], series: Series[], options: ChartOptions = {}) {
  const format = options.format ?? ((v: number) => v.toLocaleString("en"));
  const timeFormat = options.timeFormat ?? "d", longFormat: TimeFormat = timeFormat === "t" ? "dt" : "d";
  const tipLabel = (label: string, i: number) => (options.times ? tipAt(options.times[i], longFormat) : label);
  // 1000 units across whatever width the column has; vertically one unit is one pixel.
  const W = 1000, H = options.height ?? 140, top = 7, plot = H - top - 1;
  const totals = labels.map((_, i) => series.reduce((s, x) => s + (x.values[i] ?? 0), 0));
  const rawMax = Math.max(options.decimals ? 1 : 4, ...totals, options.median ?? 0);
  const magnitude = Math.pow(10, Math.floor(Math.log10(rawMax)));
  // Counts get steps whose half is a whole number too, so the middle gridline never reads "2.5 crashes".
  const steps = options.decimals ? [1, 2, 2.5, 5, 10] : [1, 2, 4, 6, 8, 10];
  const ceiling = steps.map((m) => m * magnitude).find((v) => v >= rawMax) ?? rawMax;
  const slot = W / Math.max(1, labels.length), bar = Math.min(slot * 0.7, (24 * W) / (options.width ?? 520));
  const y = (v: number) => top + plot * (1 - v / ceiling);
  let bars = "", yAxis = "";
  const xLabels: string[] = [];
  for (const v of [0, ceiling / 2, ceiling]) {
    bars += `<line class="${v ? "grid" : "base"}" x1="0" x2="${W}" y1="${y(v)}" y2="${y(v)}"/>`;
    yAxis += `<span style="top:${y(v)}px">${esc(format(v))}</span>`;
  }
  const every = options.labelEvery ?? Math.max(1, Math.ceil(labels.length / 7));
  let lastLabel = "", lastAt = -every;
  labels.forEach((label, i) => {
    const x = i * slot + (slot - bar) / 2;
    let base = 0;
    const visible = series.map((s) => ({ s, v: s.values[i] ?? 0 })).filter((p) => p.v > 0);
    visible.forEach((p, k) => {
      const gap = k > 0 ? 2 : 0, y0 = y(base) - gap, y1 = y(base + p.v);
      bars += `<rect x="${x}" y="${y1}" width="${bar}" height="${Math.max(1, y0 - y1)}" fill="${options.barColors?.[i] ?? p.s.color}"/>`;
      base += p.v;
    });
    const tip = options.tips?.[i] ?? `${tipLabel(label, i)}|${series.map((s) => `${s.label}: ${format(s.values[i] ?? 0)}`).join(" · ")}`;
    bars += `<rect x="${i * slot}" y="0" width="${slot}" height="${H}" fill="transparent" data-tip="${esc(tip)}"/>`;
    const local = options.times ? ` data-t="${options.times[i]}" data-f="${timeFormat === "t" ? "h" : "d"}"` : "";
    // Label a bar when its text changes and the last label is far enough away; several runs a day share one date.
    const due = options.dedupe ? label !== lastLabel && i - lastAt >= every : (labels.length - 1 - i) % every === 0;
    if (due) { xLabels.push(`style="left:${(((i + 0.5) / labels.length) * 100).toFixed(2)}%"${local}>${esc(label)}</span>`); lastLabel = label; lastAt = i; }
  });
  // On narrow phones every other label steps aside (class alt), keeping the newest, so dates never touch.
  const xAxis = xLabels.map((rest, k) => `<span ${xLabels.length > 4 && (xLabels.length - 1 - k) % 2 ? 'class="alt" ' : ""}${rest}`).join("");
  if (options.median) bars += `<line class="med" x1="0" x2="${W}" y1="${y(options.median)}" y2="${y(options.median)}"/>`;
  return raw(`<div class="chart" id="${esc(id)}" role="img" aria-label="${esc(series.map((s) => s.label).join(", "))} chart">`
    + `<div class="yl" aria-hidden="true">${yAxis}</div>`
    + `<svg class="plot" viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" style="height:${H}px" aria-hidden="true">${bars}</svg>`
    + `<div class="xl" aria-hidden="true">${xAxis}</div></div>`);
}

const keys = (items: [string, string][]) =>
  html`<span class="keys meta">${items.map(([color, label]) => html`<span><i class="mark" style="background:${color}"></i>${label}</span>`)}</span>`;

const box = (title: string, meta: H | string, body: H | string) =>
  html`<div class="chartbox"><div class="charthead"><h3>${title}</h3>${meta}</div>${body}</div>`;

// ---------- builds ----------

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
  return state === "running" ? "Running" : state === "queued" ? "Queued" : state === "success" ? "Passed" : state === "failure" ? "Failed"
    : { cancelled: "Cancelled", skipped: "Skipped", stale: "No update" }[x.conclusion ?? ""] ?? "Finished";
};
/** The outcome icon, named for screen readers and on hover. */
const stateIcon = (x: { status: string; conclusion: string | null }, large = false) => {
  const text = stateText(x);
  return raw(`<span role="img" aria-label="${text}" title="${text}">${large ? STATE_ICON[stateOf(x)].replace('class="si', 'class="si lg') : STATE_ICON[stateOf(x)]}</span>`);
};
const runMeta = (run: Run) => `${run.workflow} · ${run.branch} · ${run.sha.slice(0, 7)}`;

function steps(job: Job, now: number) {
  const start = job.started_at ?? job.created_at;
  const end = job.completed_at ?? now;
  const span = Math.max(1, end - start);
  return html`<div class="steps">${job.steps.map((step) => {
    const s = step.started_at ?? start, e = step.completed_at ?? (step.status === "in_progress" ? now : s);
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

type LiveData = Pick<Collected, "runs" | "workflows" | "jobPlans" | "stepPlans" | "now">;

/** Running builds in full; with none running, one line for the latest build. Also served alone at /live for polling. */
export function liveSection(d: LiveData) {
  const running = d.runs.filter((run) => run.status !== "completed");
  if (running.length) {
    return html`<div class="sechead"><h2>Building now</h2></div>${running.map((run) => buildBlock(run, d))}`;
  }
  const last = d.runs.find((run) => run.status === "completed");
  return html`<div class="sechead"><h2>Last build</h2></div>${last ? html`<div class="lastbuild">${stateIcon(last)}
      <div><a class="title" href="${last.url}" target="_blank" rel="noopener">${last.title}</a><div class="meta">${runMeta(last)}</div></div>
      <div class="meta r">${formatDuration(runDuration(last))}<br>${since(d.now, last.updated_at)}</div></div>`
    : html`<div class="empty">No builds yet.</div>`}`;
}

/** One running build, laid out like GitHub's run summary: title, a few numbers, progress, the job graph and each job's steps. */
function buildBlock(run: Run, d: LiveData) {
  // Time left comes from each job's usual time and, in the browser, from the running job's live steps and this
  // runner's pace, so it corrects itself as the build goes instead of comparing against one fixed median.
  const plan = d.jobPlans.get(run.workflow);
  const work = plan?.reduce((sum, p) => sum + p.seconds, 0);
  const queue = d.workflows.find((w) => w.workflow === run.workflow)?.queue ?? 0;
  const usual = work === undefined ? undefined : work + queue;
  // Usual jobs GitHub hasn't created yet because they wait for earlier ones; the browser can't see those.
  const pending = plan?.filter((p) => !run.jobs.some((job) => job.name === p.name)).reduce((sum, p) => sum + p.seconds, 0) ?? 0;
  const left = timeLeft(run, plan, d.now);
  const elapsed = d.now - run.started_at;
  const waiting = !run.jobs.some((job) => jobRunning(job) || (job.status === "completed" && job.conclusion !== "skipped"));
  const over = left !== undefined && left < 0;
  const total = elapsed + Math.max(0, left ?? 0);
  // "Slower than usual" judges the build's own work; a long wait for a runner already shows in Elapsed.
  const firstStart = Math.min(...run.jobs.filter((job) => jobRunning(job) || (job.status === "completed" && job.conclusion !== "skipped")).map((job) => job.started_at ?? d.now), d.now);
  const slow = !waiting && work !== undefined && total - (firstStart - run.started_at) > work * 1.2 + 30;
  const foot = usual === undefined ? "First run, no estimate" : waiting ? "Waiting for a runner"
    : `${slow ? "Slower than usual" : `${Math.round((elapsed / total) * 100)}% done`} · usually ${formatDuration(usual)}`;
  const shownJobs = run.jobs.filter((job) => stateOf(job) !== "skipped");
  return html`<article class="build${over || slow ? " over" : ""}" data-live data-run="${run.id}" data-start="${run.started_at}" data-pending="${pending}" data-usual="${usual ?? ""}" data-queue="${queue}">
    <div class="bhead">${stateIcon(run, true)}<div><h3><a href="${run.url}" target="_blank" rel="noopener">${run.title}</a></h3>
      <div class="meta">${runMeta(run)} · ${run.event} by ${run.actor} ${since(d.now, run.created_at)}</div></div>
      <a class="navlink" href="${run.url}" target="_blank" rel="noopener">GitHub ${ICON.ext}</a></div>
    <div class="bbody">
      <dl class="facts"><div><dt>Elapsed</dt><dd data-elapsed>${formatDuration(elapsed)}</dd></div>
        <div><dt data-left-label>${over ? "Over by" : "Time left"}</dt><dd class="${over ? "t-minor" : ""}" data-left>${left === undefined ? "—" : over ? formatDuration(-left) : `~${formatDuration(left)}`}</dd></div>
        <div><dt>Done by</dt><dd data-doneby>${left === undefined ? "—" : at(d.now + Math.max(0, left), "t")}</dd></div></dl>
      ${progress(run.id, left === undefined ? undefined : waiting ? 0 : elapsed / total)}
      <div class="progfoot meta"><span>Started ${at(run.started_at, "t")}</span><span data-pct>${foot}</span></div>
      ${run.jobs.length ? html`<ol class="jobgraph">${run.jobs.map((job) => jobNode(job, d.now))}</ol>` : html`<p class="meta">Waiting for jobs…</p>`}
      ${shownJobs.map((job) => stepsBlock(run, job, d))}
    </div></article>`;
}

function jobNode(job: Job, now: number) {
  const state = stateOf(job);
  const time = job.started_at
    ? job.completed_at ? formatDuration(job.completed_at - job.started_at) : raw(`<span data-since="${job.started_at}">${formatDuration(now - job.started_at)}</span>`)
    : state === "skipped" ? "skipped" : "waiting";
  return html`<li class="jn">${stateIcon(job)}<span class="jname">${job.name}</span><span class="meta">${time}</span></li>`;
}

/** Steps fill in from the browser: GitHub's live answer while a job runs, the stored steps once it ends, else an estimate. */
function stepsBlock(run: Run, job: Job, d: LiveData) {
  const state = stateOf(job);
  const open = state === "running" || state === "queued";
  return html`<details class="bsteps" data-key="${run.id}/${job.name}"${open ? raw(" open") : ""}><summary>${ICON.chevron}${job.name}<span class="meta" data-stepat></span></summary>
    <ol class="steplist" data-run="${run.id}" data-job="${job.name}" data-state="${state}" data-job-start="${jobRunning(job) || job.status === "completed" ? job.started_at ?? "" : ""}"
      data-job-plan="${d.jobPlans.get(run.workflow)?.find((p) => p.name === job.name)?.seconds ?? ""}"
      data-plan="${JSON.stringify(d.stepPlans.get(`${run.workflow}/${job.name}`) ?? [])}"
      data-steps="${JSON.stringify(job.status === "completed" ? job.steps : [])}"></ol></details>`;
}

// ---------- page ----------

const CF_DASH = "https://dash.cloudflare.com/20796cd3a0f5eb63e56d87b9224ad76b/workers/services/view/fridgely-api/production";

export function dashboard(d: Collected) {
  const o = overall(d.groups);
  const running = d.runs.filter((run) => run.status !== "completed");
  const cf = d.cloudflare.connected ? d.cloudflare : undefined;
  const degraded = o.degraded ? `${list(o.degradedNames)} ${o.degraded === 1 ? "is" : "are"} degraded` : "";
  const [pose, headline, note]: [Pose, string, string] = o.offline ? ["repair", `${list(o.worst)} ${o.offline === 1 ? "is" : "are"} failing`, degraded]
    : o.degraded ? ["uncertain", degraded, ""]
    : running.length ? ["thinking", "All systems operational", `Building ${list([...new Set(running.map((run) => run.workflow))])}`]
    : ["allClear", "All systems operational", ""];

  const stat = (label: string, value: H | string, note: H | string = "", tone = "") =>
    html`<div class="stat"><span class="meta">${label}</span><span class="num ${tone}">${value}</span>${note ? html`<span class="meta">${note}</span>` : ""}</div>`;
  const sechead = (title: string, meta: H | string = "") => html`<div class="sechead"><h2>${title}</h2>${meta ? html`<span class="meta">${meta}</span>` : ""}</div>`;
  const minutes = (v: number) => (v >= 10 ? Math.round(v) : Math.round(v * 10) / 10).toString();

  // Builds
  const completed = d.runs.filter((run) => run.status === "completed");
  const days14 = d.days.slice(-14);
  const last14 = days14.map((x) => x.day);
  const buildCharts = d.workflows.map((w) => {
    const recent = completed.filter((run) => run.workflow === w.workflow).slice(0, 30).reverse();
    if (!recent.length) return "";
    const color = (run: Run) => run.conclusion === "success" ? "var(--ok)" : run.conclusion === "cancelled" || run.conclusion === "skipped" ? "var(--interact)" : "var(--outage)";
    return box(w.workflow, html`<span class="meta">minutes per run</span>`, html`
      ${chart(`dur-${w.workflow}`, recent.map((run) => shortDate(new Date(run.created_at * 1000).toISOString().slice(0, 10))),
        [{ label: "Duration", color: "var(--ok)", values: recent.map((run) => runDuration(run) / 60) }],
        { decimals: true, format: minutes, barColors: recent.map(color), median: w.median ? w.median / 60 : undefined, dedupe: true, times: recent.map((run) => run.created_at),
          tips: recent.map((run) => `${run.title.slice(0, 80)}|${formatDuration(runDuration(run))} · ${stateText(run)} · ${run.branch} · ${tipAt(run.created_at)}`) })}`);
  });

  const deployLink = (at: number) => d.runs.find((run) => run.workflow === "Backend" && run.jobs.some((job) =>
    job.name.toLowerCase().includes("deploy") && job.completed_at && Math.abs(job.completed_at - at) < 300));

  return shell("Fridgely status", html`
<header class="top"><div class="wrap bar">
  <a class="brand" href="/">${APP_ICON}Fridgely</a>
  <nav class="main" aria-label="Sections">
    <a href="#overview" class="on">Status</a><a href="#builds">Builds</a><a href="#deploys">Deploys</a>
    ${cf ? html`<a href="#traffic">Traffic</a>` : ""}<a href="#app">App</a><a href="#crashes">Crashes</a><a href="#errors">Errors</a></nav>
  <div class="right">
    <a class="navlink ext" href="https://github.com/${REPO}/actions" target="_blank" rel="noopener">GitHub ${ICON.ext}</a>
    <a class="navlink ext" href="${CF_DASH}" target="_blank" rel="noopener">Cloudflare ${ICON.ext}</a>
    <button class="iconbtn" id="refresh" type="button" aria-label="Refresh" title="Refresh">${ICON.refresh}</button>
    <form method="post" action="/logout"><button class="text">Sign out</button></form></div></div></header>

<main class="wrap" id="overview">
  <div class="hero">${mascot(pose)}<div><h1>${headline}</h1>
    <p class="meta">${note ? `${note} · ` : ""}Updated <time id="updated" data-t="${d.now}" data-f="t">${new Date(d.now * 1000).toISOString().slice(11, 16)} UTC</time></p></div></div>

  <section class="block" id="live"><div id="live-body" data-running="${running.map((r) => r.id).join(",")}">${liveSection(d)}</div></section>

  <section class="block" id="services"><div class="sechead"><h2>Services</h2><span class="keys meta">
      ${[["ok", "Healthy"], ["minor", "Partial"], ["major", "Down"], ["none", "No data"]].map(([level, label]) => html`<span><i class="mark ${level}"></i>${label}</span>`)}
      <span><span class="d90">Last ${DAYS} days</span><span class="d30">Last 30 days</span></span></span></div>
    ${d.groups.map(groupBlock)}</section>

  <section class="block" id="builds">${sechead("Builds", `Last ${DAYS} days`)}
    ${d.githubConnected ? html`
    <div class="tbl"><table><tr><th>Workflow</th><th class="n w">Runs</th><th class="n">Passed</th><th class="n">Typical</th><th class="n">Slow (p90)</th><th class="w">Last</th></tr>
      ${d.workflows.map((w) => {
        const decided = w.succeeded + w.failed;
        return html`<tr><td><strong>${w.workflow}</strong></td><td class="n w">${w.runs}</td>
          <td class="n">${decided ? Math.round((w.succeeded / decided) * 100) + "%" : "—"}</td>
          <td class="n">${formatDuration(w.median)}</td><td class="n">${formatDuration(w.p90)}</td>
          <td class="w">${w.running.length ? html`<span class="st">${stateIcon(w.running[0])}running</span>`
            : w.lastFinished ? html`<span class="st">${stateIcon(w.lastFinished)}${since(d.now, w.lastFinished.updated_at)}</span>` : "—"}</td></tr>`;
      })}</table></div>
    <div class="grid2">${buildCharts}</div>
    <div class="keys meta" style="margin-top:10px"><span><i class="mark ok"></i>Passed</span><span><i class="mark failure"></i>Failed</span><span><i class="mark" style="background:var(--interact)"></i>Cancelled</span><span><i class="mark dash"></i>Typical</span></div>

    <h3 class="sub">Recent runs</h3>
    <div class="runs">${d.runs.slice(0, 60).map((run, index) => {
      const typical = d.workflows.find((w) => w.workflow === run.workflow)?.median;
      const duration = run.status === "completed" ? runDuration(run) : d.now - run.started_at;
      const delta = run.conclusion === "success" && typical ? duration - typical : 0;
      return html`${index === 12 ? raw(`<details class="older"><summary class="olderhead">Show ${Math.min(60, d.runs.length) - 12} older runs</summary>`) : ""}<details><summary>
        ${stateIcon(run)}
        <span style="min-width:0"><span class="title">${run.title}</span><span class="meta">${runMeta(run)}</span></span>
        <span class="c dur">${formatDuration(duration)}${Math.abs(delta) > 60 ? html` <span class="${delta > 0 ? "t-minor" : "t-ok"}">${delta > 0 ? "+" : "−"}${formatDuration(Math.abs(delta))}</span>` : ""}</span>
        <span class="c">${since(d.now, run.created_at)}</span>
      </summary><div class="runbody">
        <div class="meta">Started ${at(run.started_at)} · ${plural(run.jobs.length, "job")}${run.attempt > 1 ? ` · attempt ${run.attempt}` : ""} · <a href="${run.url}" target="_blank" rel="noopener">GitHub ${ICON.ext}</a></div>
        ${run.jobs.length ? run.jobs.map((job) => html`<div class="job"><h4>${stateIcon(job)}${job.name}
          <span class="meta">${job.started_at ? formatDuration((job.completed_at ?? d.now) - job.started_at) : "not started"}</span></h4>
          ${job.steps.length ? steps(job, d.now) : html`<span class="meta">No step details.</span>`}</div>`)
        : html`<p class="meta">No job details yet.</p>`}
      </div></details>`;
    })}${d.runs.length > 12 ? raw("</details>") : ""}</div>
    ` : html`<div class="empty"><p>Builds appear once the GitHub webhook to <code>https://stats.1hrl.com/hooks/github</code> is set up with the
      <code>GITHUB_WEBHOOK_SECRET</code> Worker secret.</p></div>`}
  </section>

  <section class="block" id="deploys">${sechead(cf ? "Deploys" : "Deploys and traffic")}
    ${cf ? html`<div class="stats">
      ${stat("Live version", cf.deployments[0]?.number ? `v${cf.deployments[0].number}` : "—", cf.deployments[0] ? since(d.now, cf.deployments[0].at) : "")}
      ${stat("Deploys (7d)", String(cf.deployments.filter((x) => d.now - x.at < 7 * 86400).length))}
      ${stat("Database", cf.d1Size ? `${(cf.d1Size / 1024 / 1024).toFixed(1)} MB` : "—", cf.d1Tables ? `${cf.d1Tables} tables` : "")}
    </div>
    <div class="tbl"><table><tr><th>When</th><th>Version</th><th class="w">Change</th><th class="w">By</th><th>Message</th></tr>
      ${cf.deployments.map((dep) => {
        const run = deployLink(dep.at);
        const change = { deployment: "Code", secret: "Secret", version_upload: "Code", rollback: "Rollback" }[dep.trigger] ?? (dep.trigger || "Deploy");
        return html`<tr><td>${since(d.now, dep.at)}</td><td>${dep.number ? `v${dep.number}` : dep.version.slice(0, 8)}</td><td class="w">${change}</td>
          <td class="w">${run ? html`<a href="${run.url}" target="_blank" rel="noopener">GitHub Actions</a>` : dep.source === "wrangler" ? "Wrangler" : dep.source || "—"}</td>
          <td>${dep.message || run?.title || "—"}</td></tr>`;
      })}</table></div>` : connectCloudflare(d.cloudflare.connected ? "" : d.cloudflare.reason)}
  </section>

  ${cf ? html`<section class="block" id="traffic">${sechead("Traffic", "Last 24 hours")}
    ${(() => {
      const req = cf.hourly.reduce((s, h) => s + h.requests, 0), err = cf.hourly.reduce((s, h) => s + h.errors, 0);
      const weighted = (key: "cpuP50" | "cpuP99" | "wallP50" | "wallP99") => req ? cf.hourly.reduce((s, h) => s + h[key] * h.requests, 0) / req : 0;
      const ms = (v: number) => (v >= 1000 ? `${(v / 1000).toFixed(1)} s` : `${Math.round(v)} ms`);
      const zoneToday = cf.zone.at(-1);
      const hours = cf.hourly.map((h) => Math.floor(Date.parse(h.hour) / 1000));
      return html`<div class="stats">
        ${stat("Requests", req.toLocaleString("en"), `${Math.round(req / 24).toLocaleString("en")} an hour`)}
        ${stat("Error rate", req ? `${((err / req) * 100).toFixed(2)}%` : "0%", plural(err, "error"), err ? "t-minor" : "")}
        ${stat("Response time", ms(weighted("wallP50")), `p99 ${ms(weighted("wallP99"))}`)}
        ${stat("CPU time", ms(weighted("cpuP50")), `p99 ${ms(weighted("cpuP99"))}`)}
        ${stat("1hrl.com visitors", zoneToday ? zoneToday.visitors.toLocaleString("en") : "—", zoneToday ? `${zoneToday.pageViews} page views today` : "")}
      </div>
      <div class="grid2">
        ${box("Requests per hour", keys([["var(--s1)", "OK"], ["var(--outage)", "Errors"]]), chart("requests", cf.hourly.map((h) => h.hour.slice(11, 13) + "h"), [
            { label: "OK", color: "var(--s1)", values: cf.hourly.map((h) => h.requests - h.errors) },
            { label: "Errors", color: "var(--outage)", values: cf.hourly.map((h) => h.errors) }], { labelEvery: 4, times: hours, timeFormat: "t" }))}
        ${box("Response time", html`<span class="meta">median ms</span>`, chart("latency", cf.hourly.map((h) => h.hour.slice(11, 13) + "h"), [
            { label: "Median", color: "var(--s1)", values: cf.hourly.map((h) => Math.round(h.wallP50)) }], { labelEvery: 4, times: hours, timeFormat: "t",
            tips: cf.hourly.map((h, i) => `${tipAt(hours[i])}|median ${ms(h.wallP50)} · p99 ${ms(h.wallP99)} · CPU ${ms(h.cpuP50)}`) }))}
        ${box("Database queries per day", keys([["var(--s1)", "Reads"], ["var(--s2)", "Writes"]]), chart("d1", last14.map(shortDate), [
            { label: "Reads", color: "var(--s1)", values: last14.map((x) => cf.d1.find((r) => r.date === x)?.reads ?? 0) },
            { label: "Writes", color: "var(--s2)", values: last14.map((x) => cf.d1.find((r) => r.date === x)?.writes ?? 0) }]))}
        ${box("1hrl.com visitors per day", "", chart("visitors", last14.map(shortDate), [
            { label: "Visitors", color: "var(--s1)", values: last14.map((x) => cf.zone.find((r) => r.date === x)?.visitors ?? 0) }],
            { tips: last14.map((x) => { const r = cf.zone.find((z) => z.date === x);
              return r ? `${shortDate(x)}|${r.visitors} visitors · ${r.pageViews} page views · ${r.threats} threats blocked` : `${shortDate(x)}|No visitors`; }) }))}
      </div>${cf.problems.length ? html`<p class="meta">Partial data: ${cf.problems.join("; ")}</p>` : ""}`;
    })()}
  </section>` : ""}

  <section class="block" id="app">${sechead("iPhone app")}
    <div class="stats">
      ${stat("Active today", String(d.totals.today))}
      ${stat("Active (7d)", String(d.totals.week))}
      ${stat("Active (30d)", String(d.totals.month))}
      ${stat("Accounts", String(d.totals.accounts))}
    </div>
    <div class="grid2">
      ${box("Active installs per day", "", chart("installs", days14.map((x) => shortDate(x.day)), [{ label: "Installs", color: "var(--s1)", values: days14.map((x) => x.installs) }]))}
      ${box("Versions", html`<span class="meta">last 7 days</span>`, d.versions.length ? html`<table><tr><th>Version</th><th class="n">Installs</th></tr>
          ${d.versions.map((v) => html`<tr><td>${v.app_version}</td><td class="n">${v.installs}</td></tr>`)}</table>`
        : html`<p class="meta">No opens yet.</p>`)}
    </div>
  </section>

  <section class="block" id="crashes">${sechead("Crashes and hangs")}
    <div class="stats">
      ${stat("Crash-free installs", d.totals.week ? `${(Math.max(0, 1 - d.totals.crashed_installs / d.totals.week) * 100).toFixed(1)}%` : "—", "last 7 days")}
      ${stat("Crashes (24h)", String(d.totals.crashes_day), "", d.totals.crashes_day ? "t-major" : "")}
      ${stat("Hangs (24h)", String(d.totals.hangs_day), "", d.totals.hangs_day ? "t-minor" : "")}
    </div>
    ${box("Per day", keys([["var(--outage)", "Crashes"], ["var(--minor)", "Hangs"]]), chart("diagnostics", days14.map((x) => shortDate(x.day)), [
        { label: "Crashes", color: "var(--outage)", values: days14.map((x) => x.crashes) },
        { label: "Hangs", color: "var(--minor)", values: days14.map((x) => x.hangs) }], { width: 1056, height: 120 }))}
    <h3 class="sub">Top problems</h3>
    ${d.signatures.length ? html`<div class="tbl"><table><tr><th>Type</th><th>Where</th><th class="n">Reports</th><th class="n w">Installs</th><th class="w">Versions</th><th class="w">Last</th></tr>
      ${d.signatures.map((s) => html`<tr><td><span class="st"><i class="mark ${s.kind === "crash" ? "failure" : "minor"}"></i>${s.kind === "crash" ? "Crash" : "Hang"}</span></td>
        <td><span class="code">${s.signature}</span><details class="report"><summary>Latest report</summary><pre>${s.detail.slice(0, 8000)}</pre></details></td>
        <td class="n">${s.count}</td><td class="n w">${s.installs}</td><td class="w">${s.versions}</td><td class="w">${since(d.now, s.last)}</td></tr>`)}</table></div>`
    : html`<div class="empty">No crashes or hangs.</div>`}
  </section>

  <section class="block" id="errors">${sechead("Server errors", "Last 30 days")}
    ${d.errors.length ? html`<div class="tbl"><table class="stack"><tr><th>When</th><th>Request</th><th>Message</th></tr>
      ${d.errors.map((e) => html`<tr><td class="sub end" style="white-space:nowrap">${since(d.now, e.at)}</td><td class="code sub">${e.method} ${e.path}</td><td class="lead">${e.message}</td></tr>`)}</table></div>`
    : html`<div class="empty">No server errors.</div>`}
  </section>
</main>`, PLAYER + CLIENT);
}

function connectCloudflare(reason: string) {
  return html`<div class="empty">
    <p>Deploys, traffic and database load need a read-only Cloudflare token.${reason && reason !== "missing" ? html` Last attempt failed: <code>${reason}</code>.` : ""}</p>
    <p><a href="${TOKEN_URL}" target="_blank" rel="noopener">Create the token</a>, then in <code>backend/</code> run <code>npx wrangler secret put CF_STATS_TOKEN</code>.</p></div>`;
}

/** A job and its steps as GitHub's public jobs API returns them while a build runs. */
export type LiveJob = { name: string; status: string; conclusion?: string | null; started_at?: string | null;
  steps?: { name: string; status: string; started_at?: string | null; completed_at?: string | null }[] };

/**
 * Seconds one job still needs. The browser runs this every second; its source is sent as is, so it uses nothing from
 * outside itself and declares no named inner functions (the bundler would wrap those in a helper the page lacks).
 * Running with live steps: the steps not done yet at their usual times, scaled by this runner's pace (the time its
 * finished steps of 10 s or more took against their usual time, kept between 0.6x and 3x), and a step that runs long
 * raises the pace for the rest. Replayed on 114 past iOS builds this ran past its estimate 13% of the time at halfway
 * and 2% near the end, against 74% for the old fixed median. Without live steps: the job's usual time minus what it ran.
 */
export const jobLeft = (data: { plan?: string; jobPlan?: string; state?: string; jobStart?: string }, job: LiveJob | undefined, now: number) => {
  const plan: { name: string; seconds: number }[] = JSON.parse(data.plan || "[]");
  const status = job ? job.status : data.state === "running" ? "in_progress" : data.state === "queued" ? "queued" : "completed";
  const begun = job ? (job.started_at ? Date.parse(job.started_at) / 1000 : 0) : Number(data.jobStart) || 0;
  if (status === "completed") {
    const ran = job ? job.conclusion !== "skipped" : data.state !== "skipped";
    return { left: 0, started: ran, begun: ran ? begun : 0 };
  }
  if (status !== "in_progress" || !begun) return { left: Number(data.jobPlan) || 0, started: false, begun: 0 };
  const steps = (job?.steps ?? []).filter((step) => step.started_at);
  if (!steps.length) return { left: (Number(data.jobPlan) || 0) - (now - begun), started: true, begun };
  // Each live step's usual time: the plan's step at the same place, or else the plan's step of the same name.
  const usual = steps.map((step, i) => (plan[i]?.name === step.name ? plan[i] : plan.find((p) => p.name === step.name))?.seconds ?? 0);
  let took = 0, expected = 0, left = 0;
  steps.forEach((step, i) => {
    if (step.status === "completed" && step.completed_at && usual[i] >= 10) {
      took += (Date.parse(step.completed_at) - Date.parse(step.started_at!)) / 1000;
      expected += usual[i];
    }
  });
  let pace = expected ? Math.min(3, Math.max(0.6, took / expected)) : 1;
  const current = steps.findIndex((step) => step.status !== "completed");
  if (current >= 0) {
    const ran = now - Date.parse(steps[current].started_at!) / 1000, p = usual[current];
    if (p >= 10 && ran > p * pace) pace = Math.min(3, ran / p);
    left += Math.max(p * pace - ran, 0.1 * p * pace);
  }
  for (const p of plan.slice(steps.length)) left += p.seconds * pace;
  return { left, started: true, begun };
};

const CLIENT = `<script>
(()=>{if(location.search==="?signedin")history.replaceState(null,"",location.pathname+location.hash);const tip=document.getElementById("tip");
const F={h:{hour:"numeric"},t:{hour:"numeric",minute:"2-digit"},ts:{hour:"numeric",minute:"2-digit",second:"2-digit"},
 dt:{month:"short",day:"numeric",hour:"numeric",minute:"2-digit"},d:{month:"short",day:"numeric"},
 full:{weekday:"short",month:"short",day:"numeric",year:"numeric",hour:"numeric",minute:"2-digit",timeZoneName:"short"}};
const dayKey=d=>d.toLocaleDateString("en-CA");
const local=(sec,f)=>{const d=new Date(sec*1000);if((f==="t"||f==="ts")&&dayKey(d)!==dayKey(new Date()))f="dt";return d.toLocaleString(undefined,F[f]||F.dt)};
const localize=root=>{root.querySelectorAll("[data-t]").forEach(el=>{el.textContent=local(+el.dataset.t,el.dataset.f);if(el.tagName==="TIME")el.title=local(+el.dataset.t,"full")});
 root.querySelectorAll("[data-tt]").forEach(el=>el.title=local(+el.dataset.tt,"full"))};
const tipText=s=>s.replace(/\\{\\{(\\d+):(\\w+)\\}\\}/g,(_,t,f)=>local(+t,f));
localize(document);
const place=(e,title,body)=>{tip.innerHTML="";const t=document.createElement("b");t.textContent=tipText(title);tip.append(t);
 if(body){tip.append(document.createTextNode(tipText(body)))}tip.style.display="block";
 const x=Math.max(8,Math.min(e.clientX+14,innerWidth-tip.offsetWidth-8)),y=e.clientY-tip.offsetHeight-12;tip.style.left=x+"px";tip.style.top=(y<8?e.clientY+18:y)+"px"};
const notes=new WeakMap();
const day=(svg,e)=>{let n=notes.get(svg);if(!n){n=JSON.parse(svg.dataset.notes||"[]");notes.set(svg,n)}
 const r=svg.getBoundingClientRect(),i=Math.max(0,Math.min(n.length-1,Math.floor((e.clientX-r.left)/r.width*(n.length*4-1)/4)));
 const d=new Date(Date.parse(svg.dataset.end+"T00:00:00Z")-(n.length-1-i)*864e5);
 return{i,note:n[i],date:d.toLocaleDateString("en",{month:"short",day:"numeric",timeZone:"UTC"})}};
const hover=e=>{const t=e.target.closest?e.target:null;const svg=t&&t.closest("svg.tl");
 if(svg){const h=day(svg,e);svg.querySelector(".cur").setAttribute("x",h.i*4);place(e,h.date,h.note);return}
 const el=t&&t.closest("[data-tip]");if(el){const [a,b]=(el.dataset.tip||"").split("|");place(e,a,b)}else tip.style.display="none"};
document.addEventListener("mousemove",hover);
const expand=(b,open)=>{b.setAttribute("aria-expanded",open);const p=document.getElementById(b.getAttribute("aria-controls")||"");if(p)p.hidden=!open};
document.addEventListener("click",e=>{if(e.target.closest&&e.target.closest("svg.tl,[data-tip]")){hover(e);return}
 const b=e.target.closest&&e.target.closest("button.plus");if(!b){tip.style.display="none";return}e.preventDefault();expand(b,b.getAttribute("aria-expanded")!=="true")});
const fmt=s=>{s=Math.max(0,Math.round(s));if(s<60)return s+"s";const h=Math.floor(s/3600),m=Math.floor(s%3600/60),r=s%60;return h?h+"h "+m+"m":m+"m "+r+"s"};
${"const ICONS="+JSON.stringify(STATE_ICON)+";"}
const ghJobs=new Map();let ghBlockedUntil=0;
const loadJobs=async run=>{const c=ghJobs.get(run);if(c&&(c.busy||Date.now()-c.at<30000)||Date.now()<ghBlockedUntil)return;
 ghJobs.set(run,{...(c||{}),busy:true,at:c?c.at:0});
 try{const r=await fetch("https://api.github.com/repos/${REPO}/actions/runs/"+run+"/jobs?filter=latest&per_page=50",{headers:{accept:"application/vnd.github+json"}});
  const left=r.headers.get("x-ratelimit-remaining");if(r.status===403||r.status===429||(left!==null&&+left<3))ghBlockedUntil=(+r.headers.get("x-ratelimit-reset")||Date.now()/1000+900)*1000;
  if(r.ok){const j=await r.json();ghJobs.set(run,{at:Date.now(),jobs:j.jobs||[]});fillSteps();return}}catch{}
 ghJobs.set(run,{...(ghJobs.get(run)||{}),busy:false,at:Date.now()})};
const stepState=s=>s.status!=="completed"?(s.status==="in_progress"?"running":"pending"):s.conclusion==="success"?"success":s.conclusion==="skipped"?"skipped":"failure";
const secs=v=>v==null?null:typeof v==="number"?v:Date.parse(v)/1000;
const fillSteps=()=>{const now=Date.now()/1000;document.querySelectorAll(".steplist").forEach(ol=>{
 const plan=JSON.parse(ol.dataset.plan||"[]"),stored=JSON.parse(ol.dataset.steps||"[]"),usual=n=>{const p=plan.find(x=>x.name===n);return p?p.seconds:null};
 const box=ol.closest("details");let rows=[];
 const live=ol.dataset.state==="running"||ol.dataset.state==="queued";
 if(live)loadJobs(ol.dataset.run);
 const gj=live&&ghJobs.get(ol.dataset.run),job=gj&&gj.jobs&&gj.jobs.find(j=>j.name===ol.dataset.job);
 const real=job&&job.steps&&job.steps.length?job.steps:stored.length?stored:null;
 if(real){rows=real.map(s=>{const st=stepState(s),a=secs(s.started_at),b=secs(s.completed_at),u=usual(s.name);
   return{name:s.name,state:st,time:st==="skipped"?"skipped":st==="running"&&a?{since:a}:a&&b?fmt(b-a):u!=null?"~"+fmt(u):""}});
  if(live&&plan.length>rows.length)plan.slice(rows.length).forEach(p=>{if(!rows.some(r=>r.name===p.name))rows.push({name:p.name,state:"pending",time:"~"+fmt(p.seconds)})});
 }else if(plan.length&&ol.dataset.jobStart){const el=now-+ol.dataset.jobStart;let acc=0,cur=-1;
  rows=plan.map((p,i)=>{const from=acc;acc+=p.seconds;let st="pending";if(el>=acc&&i<plan.length-1)st="success";else if(cur<0){cur=i;st="running"}
   return{name:p.name,state:st,time:st==="running"?{since:+ol.dataset.jobStart+from}:"~"+fmt(p.seconds)}});
 }else if(plan.length){rows=plan.map(p=>({name:p.name,state:"pending",time:"~"+fmt(p.seconds)}))}
 const total=rows.length,at=rows.findIndex(r=>r.state==="running");
 const sa=box&&box.querySelector("[data-stepat]");if(sa)sa.textContent=live&&at>=0?"step "+(at+1)+" of "+total:"";
 ol.replaceChildren(...rows.map((r,i)=>{const li=document.createElement("li");li.className=r.state==="running"?"now":r.state==="pending"?"later":"";
  li.innerHTML=ICONS[r.state]||ICONS.pending;const n=document.createElement("span");n.className="n";n.textContent=i+1;
  const name=document.createElement("span");name.className="sname";name.textContent=r.name.replace(/@[0-9a-f]{40}$/,"");
  const t=document.createElement("span");t.className="meta";if(r.time&&r.time.since){t.dataset.since=r.time.since;t.textContent=fmt(now-r.time.since)}else t.textContent=r.time||"";
  li.append(n,name,t);return li}));
 if(!rows.length)ol.innerHTML="<li class=later><span></span><span></span><span class=sname>"+(ol.dataset.state==="queued"?"Waiting":"No steps yet")+"</span><span></span></li>"})};
const jobLeft=${jobLeft.toString()};
const tick=()=>{const now=Date.now()/1000;
 document.querySelectorAll("[data-since]").forEach(e=>e.textContent=fmt(now-+e.dataset.since));
 document.querySelectorAll(".build[data-live]").forEach(c=>{const start=+c.dataset.start,el=now-start;
 const e=c.querySelector("[data-elapsed]");if(e)e.textContent=fmt(el);if(c.dataset.usual==="")return;
 const usual=+c.dataset.usual;let left=+c.dataset.pending||0,started=false,first=Infinity;
 c.querySelectorAll(".steplist").forEach(ol=>{const gj=ghJobs.get(ol.dataset.run),j=jobLeft(ol.dataset,gj&&gj.jobs&&gj.jobs.find(x=>x.name===ol.dataset.job),now);left+=j.left;started=started||j.started;if(j.begun)first=Math.min(first,j.begun)});
 const over=left<0,total=el+Math.max(0,left),work=total-(Math.min(first,now)-start),slow=started&&work>(usual-(+c.dataset.queue||0))*1.2+30;
 c.classList.toggle("over",over||slow);
 const l=c.querySelector("[data-left]"),ll=c.querySelector("[data-left-label]");if(l){l.textContent=over?fmt(-left):"~"+fmt(left);l.classList.toggle("t-minor",over)}
 if(ll)ll.textContent=over?"Over by":"Time left";
 const db=c.querySelector("[data-doneby] time");if(db&&!over){const t=Math.round(now+left);if(Math.abs(t-+db.dataset.t)>=30){db.dataset.t=t;db.textContent=local(t,"t")}}
 const pct=c.querySelector("[data-pct]");if(pct)pct.textContent=!started?"Waiting for a runner":(slow?"Slower than usual":Math.round(el/total*100)+"% done")+" · usually "+fmt(usual);
 const bar=c.querySelector("[data-bar]");if(bar)bar.setAttribute("width",started?Math.round(Math.min(.99,el/total)*90)*4:0)})};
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
const links=[...document.querySelectorAll("nav.main a")],targets=links.map(a=>document.querySelector(a.getAttribute("href")));
let current=0;addEventListener("scroll",()=>{let i=0;targets.forEach((s,k)=>{if(s&&s.getBoundingClientRect().top<130)i=k});
 if(innerHeight+scrollY>=document.documentElement.scrollHeight-4)i=targets.length-1;if(i===current)return;current=i;
 links.forEach((a,k)=>a.classList.toggle("on",k===i));const a=links[i],n=a.parentElement;
 if(n.scrollWidth>n.clientWidth&&(a.offsetLeft<n.scrollLeft||a.offsetLeft+a.offsetWidth>n.scrollLeft+n.clientWidth))n.scrollTo({left:a.offsetLeft-24,behavior:"smooth"})},{passive:true});
})();
</script>`;
