import * as Sentry from "@sentry/cloudflare";
import { Hono } from "hono";
import { html } from "hono/html";
import type { AppEnv } from "../types";
import { ICON_LINKS, icons } from "./icons";

// rahul.1hrl.com: a public, illustrated welcome postcard.
export const rahul = new Hono<AppEnv>();
rahul.use(Sentry.honoMiddleware(rahul));
rahul.route("/", icons);
rahul.get("/", (c) => c.html(html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>Welcome RAHUL</title>${ICON_LINKS}
<style>
:root{color-scheme:light;--paper:#f5f2e7;--ink:#24392e;--red:#b84129;--rule:#b9bcae}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font-family:"Helvetica Neue",Arial,sans-serif;-webkit-font-smoothing:antialiased}
main{width:min(1180px,90%);min-height:100svh;margin:auto;display:flex;flex-direction:column}
header,footer,.caption{font:600 12px/1.5 ui-monospace,Menlo,monospace;letter-spacing:.06em}
header,footer{display:flex;align-items:center;justify-content:space-between;gap:20px}
header{padding:26px 0;border-bottom:1px solid var(--rule)}
.brand{display:flex;align-items:center;gap:12px;font-family:"Helvetica Neue",Arial,sans-serif;letter-spacing:-.04em;font-size:21px}
.brand b{display:grid;place-items:center;width:36px;height:36px;background:var(--ink);color:var(--paper);border-radius:50%;font:italic bold 29px/1 Georgia,serif}
input{position:absolute;width:1px;height:1px;clip-path:inset(50%);overflow:hidden}
label{cursor:pointer;touch-action:manipulation}
input:focus-visible + label{outline:3px solid var(--red);outline-offset:6px}
.motion{display:flex;align-items:center;gap:8px;min-height:44px;text-transform:uppercase}
.motion i{height:16px;width:27px;background:var(--ink);border-radius:10px;display:flex;align-items:center;padding:3px}
.motion i:after{content:"";width:10px;height:10px;border-radius:50%;background:var(--paper);transition:transform .15s ease}
#motion:checked + label i:after{transform:translateX(11px)}
.scene{flex:1;display:grid;grid-template-columns:1fr 1fr;gap:5%;align-items:center;padding:clamp(45px,7vw,108px) 2%}
.intro{margin:0 0 16px;font:italic clamp(34px,4.2vw,62px)/1.15 Georgia,serif;letter-spacing:-.05em}
h1{margin:0;font-size:clamp(86px,11vw,154px);font-weight:550;line-height:.94;letter-spacing:-.085em}
h1 em{font-style:normal;color:var(--red)}
.stamp-area{text-align:center}
.stamp{display:block;position:relative;width:min(100%,510px);margin:auto;transform:rotate(4deg);transition:transform .22s cubic-bezier(.19,1,.22,1);filter:drop-shadow(2px 5px 2px #23382f1a)}
.stamp svg{display:block;width:100%;height:auto}
@media(hover:hover){.stamp:hover{transform:translateY(-3px) rotate(3deg)}}
.stamp:active{transform:translateY(1px) rotate(3deg) scale(.985);transition-duration:.08s}
.caption{margin:24px 0 0;font-weight:500;letter-spacing:.015em}
.caption span:last-child,#flag:checked ~ .caption span:first-child{display:none}
#flag:checked ~ .caption span:last-child{display:inline}
.flag{transform-origin:278px 176px;transition:transform .22s cubic-bezier(.19,1,.22,1)}
#flag:checked + .stamp .flag{transform:rotate(-77deg)}
.letter{opacity:0;transform:translateY(13px);transition:opacity .15s ease,transform .2s ease}
#flag:checked + .stamp .letter{opacity:1;transform:translateY(0);transition-delay:.10s}
@keyframes settle{from{opacity:.4;transform:translateY(12px)}to{opacity:1;transform:none}}
@keyframes sway{50%{transform:translateY(-3px) rotate(-1.3deg)}}
@keyframes swing{50%{transform:rotate(1.5deg)}}
@media(prefers-reduced-motion:no-preference){
 main:has(#motion:checked) .stamp-area{animation:settle 1.3s cubic-bezier(.16,1,.6,1) both}
 main:has(#motion:checked) .carrier{transform-origin:210px 255px;animation:sway 3s cubic-bezier(.455,.03,.515,.955) infinite}
 main:has(#motion:checked) .airmail{transform-origin:30px 26px;animation:sway 3.6s -.9s ease-in-out infinite}
 main:has(#motion:checked) .reel{transform-origin:0 34px;animation:swing 3.2s -.4s ease-in-out infinite}
 main:has(#motion:checked) .arm{transform-origin:157px 190px;animation:swing 3s -.7s ease-in-out infinite}
}
main:has(#motion:not(:checked)) *{transition:none!important}
footer{border-top:1px solid var(--rule);padding:21px 0 28px;color:#536154}
footer svg{width:72px;height:22px}
@media(max-width:700px){main{width:88%}header{padding:14px 0}.scene{grid-template-columns:1fr;gap:36px;padding:38px 0 30px}.intro{margin-bottom:6px}.stamp{width:min(94%,360px)}.caption{margin-top:16px}footer{padding:16px 0}}
@media(prefers-reduced-motion:reduce){*,*:after{animation:none!important;transition:none!important}.motion,.motion-input{display:none}.stamp:hover,.stamp:active{transform:rotate(4deg)}}
</style></head><body><main>
<header><div class="brand"><b aria-hidden="true">r</b>rahul.1hrl.com</div>
<div><input class="motion-input" type="checkbox" id="motion" checked><label class="motion" for="motion"><i aria-hidden="true"></i>Motion</label></div></header>
<section class="scene" aria-label="Welcome postcard"><div><p class="intro">Welcome,</p><h1>Rahul<em>.</em></h1></div>
<div class="stamp-area"><input id="flag" type="checkbox" aria-label="Raise the mailbox flag"><label class="stamp" for="flag">
<svg viewBox="0 0 420 352" xmlns="http://www.w3.org/2000/svg" role="img" aria-labelledby="art-title">
<title id="art-title">Pip the bright red mailbox, a flying turquoise envelope and a violet tape roll on skates</title>
<defs><pattern id="holes-x" width="16" height="352" patternUnits="userSpaceOnUse"><circle cx="8" r="4.6"/><circle cx="8" cy="352" r="4.6"/></pattern>
<pattern id="holes-y" width="420" height="16" patternUnits="userSpaceOnUse"><circle cy="8" r="4.6"/><circle cx="420" cy="8" r="4.6"/></pattern>
<mask id="perforation"><rect width="420" height="352" fill="white"/><rect width="420" height="352" fill="url(#holes-x)"/><rect width="420" height="352" fill="url(#holes-y)"/></mask>
</defs>
<g mask="url(#perforation)"><rect width="420" height="352" fill="#fffbee"/><rect x="14" y="14" width="392" height="324" fill="#d4f3ff"/>
<path d="M14 270Q91 237 171 255T406 237V338H14Z" fill="#bde7ff"/>
<g fill="#214d62" font-family="Georgia,serif"><text x="32" y="63" font-size="35" font-style="italic">Post</text><text x="388" y="62" text-anchor="end" font-size="32">1<tspan dy="-10" font-size="17">r</tspan></text></g>
<!-- Airmail companion, banked left with folded paper wings. -->
<g transform="translate(59 91) rotate(-17)"><g class="airmail">
<path d="M4 18Q-15-6-22 0q-4 6 9 20-13-6-15-1-2 7 19 15l17-5z" fill="#fff"/>
<path d="M53 10Q67-8 74-3q5 4-4 15 12-4 13 1 2 6-19 15z" fill="#fff"/>
<rect x="-2" y="6" width="69" height="51" rx="12" fill="#00af9c"/>
<rect x="-3" y="2" width="69" height="49" rx="11" fill="#00d9ad"/>
<path d="M1 7l23 17q7 5 14 0L62 6" fill="#75f7cf" stroke="#00bfa1" stroke-width="3" stroke-linejoin="round"/>
<path d="M4 10q0-4 6-4h11" fill="none" stroke="#d5fff1" stroke-width="3.5" stroke-linecap="round"/>
<g fill="#222d38"><ellipse cx="19" cy="34" rx="3" ry="4"/><ellipse cx="44" cy="34" rx="3" ry="4"/></g>
<path d="M27 39q4 5 9 0" fill="none" stroke="#222d38" stroke-width="3" stroke-linecap="round"/></g></g>
<!-- Cancellation marks and a glint follow the envelope's flight. -->
<path d="m27 152 11-4m-4 12 13-5" fill="none" stroke="#68bdd0" stroke-width="3" stroke-linecap="round"/>
<g fill="#ffbf24"><path d="m116 57 3 8 8 3-8 3-3 8-3-8-8-3 8-3z"/><path d="m363 128 3 7 7 3-7 3-3 7-3-7-7-3 7-3z"/></g>
<ellipse cx="211" cy="279" rx="90" ry="7" fill="#8ccbdc"/>
<g class="carrier">
<g fill="none" stroke="#323c31" stroke-width="12" stroke-linecap="round"><path d="M187 220q6 23-18 37l-13 10"/><path d="M227 219q-2 25 17 40l12 9"/></g>
<g fill="#222e65"><path d="M159 252q10 1 15 13l-22 14q-14 7-20-1-4-7 5-14z"/><path d="M246 256q8-4 13 1l17 10q12 10 0 13l-35-4q-6-7 5-20z"/></g>
<g class="arm"><path d="M159 187q-24 13-42-9" fill="none" stroke="#343b30" stroke-width="10" stroke-linecap="round"/><path d="M120 184q-12 5-20-9-7-13 0-15 5-2 10 8-3-15 4-14 5 0 6 14 8-5 10 1 2 4-10 15z" fill="#ffd54a"/></g>
<path d="M151 145q0-47 44-50l56-4q45-2 48 46l3 73q0 9-11 11l-125 14z" fill="#e23830"/>
<path d="M140 152q-2-49 40-54 39-4 43 46l5 83-84 9z" fill="#ff6133"/>
<path d="m147 195 74-7 3 35-76 8z" fill="#ff492c"/>
<path d="M149 137q5-24 25-28" fill="none" stroke="#ffbf86" stroke-width="7" stroke-linecap="round"/>
<path d="M185 106l5 1" fill="none" stroke="#ffe6a6" stroke-width="5" stroke-linecap="round"/>
<path d="m220 104 32-3q18-1 25 10" fill="none" stroke="#ff7a55" stroke-width="4" stroke-linecap="round"/>
<g class="letter"><path d="m154 147 11-38 44 9-11 36z" fill="#fff7d8"/><path d="m165 110 16 22 27-14" fill="none" stroke="#aa8d65" stroke-width="2.5"/></g>
<path d="m152 151 53-5" stroke="#723727" stroke-width="7" stroke-linecap="round"/>
<g fill="#322f25"><ellipse cx="161" cy="172" rx="4.4" ry="6.2"/><ellipse cx="194" cy="169" rx="4.4" ry="6.2"/></g>
<path d="M169 178q9 14 18-1" fill="none" stroke="#322f25" stroke-width="3.4" stroke-linecap="round"/>
<g fill="#ffae78"><ellipse cx="151" cy="181" rx="5" ry="3.6"/><ellipse cx="205" cy="177" rx="5" ry="3.6"/></g>
<g class="flag"><path d="m278 176 41-1" stroke="#493f30" stroke-width="6" stroke-linecap="round"/><path d="m309 174-1-20 23-1 1 20z" fill="#ffd92d"/></g>
<circle cx="278" cy="176" r="6" fill="#f2ae76"/>
</g>
<!-- Tape reel on two mismatched skates. -->
<g transform="translate(331 245) rotate(12)"><g class="reel">
<path d="m-9 17-3 13m25-16 5 12" stroke="#293346" stroke-width="5" stroke-linecap="round"/>
<path d="m-18 31 13 1m17-5 13-2" stroke="#ffab00" stroke-width="7" stroke-linecap="round"/>
<g fill="#293346"><circle cx="-16" cy="36" r="2.5"/><circle cx="-6" cy="37" r="2.5"/><circle cx="14" cy="31" r="2.5"/><circle cx="24" cy="30" r="2.5"/></g>
<path d="M12-18q12 3 20-9l10 6Q32-2 14-2z" fill="#a890ff"/>
<circle r="24" fill="#653be5"/><circle cx="-3" cy="-3" r="23" fill="#966bff"/>
<circle cx="-6" cy="-10" r="7.5" fill="#6746ce"/><circle cx="-5" cy="-11" r="4.5" fill="#d4f3ff"/>
<path d="M-19-12q3-7 10-9" fill="none" stroke="#ecdbff" stroke-width="3.5" stroke-linecap="round"/>
<path d="M-12 2q3-4 5 0m12-1q3-4 5 0m-12 5q4 5 8-1" fill="none" stroke="#29273a" stroke-width="2.7" stroke-linecap="round"/></g></g>
<path d="M32 299H388" stroke="#87bbcb"/><text x="32" y="323" font-family="monospace" font-weight="bold" font-size="13" letter-spacing="2" fill="#214d62">PIP &amp; THE POST CREW</text>
<path d="M359 317q5-6 11-2t16-2m-27 9q5-6 11-2t16-2" fill="none" stroke="#508397" stroke-width="1.5"/></g></svg></label>
<p class="caption"><span>Tap the stamp to raise Pip’s flag.</span><span>Mail’s up! Tap to lower the flag.</span></p></div></section>
<footer><span>Rahul’s post office</span><svg aria-hidden="true" viewBox="0 0 72 22" fill="none" stroke="currentColor"><path d="M1 6q9-7 18-2t18 0 18 0 16-1M1 12q9-7 18-2t18 0 18 0 16-1M1 18q9-7 18-2t18 0 18 0 16-1"/></svg></footer>
</main></body></html>`));
rahul.notFound((c) => c.redirect("/", 302));
