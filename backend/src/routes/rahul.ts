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
.stamp{display:block;position:relative;width:min(100%,430px);margin:auto;transform:rotate(4deg);transition:transform .22s cubic-bezier(.19,1,.22,1);filter:drop-shadow(2px 5px 2px #23382f1a)}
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
 main:has(#motion:checked) .arm{transform-origin:157px 190px;animation:swing 3s -.7s ease-in-out infinite}
}
main:has(#motion:not(:checked)) *{transition:none!important}
footer{border-top:1px solid var(--rule);padding:21px 0 28px;color:#536154}
footer svg{width:72px;height:22px}
@media(max-width:700px){main{width:88%}header{padding:14px 0}.scene{grid-template-columns:1fr;gap:36px;padding:38px 0 30px}.intro{margin-bottom:6px}.stamp{width:min(82%,320px)}.caption{margin-top:16px}footer{padding:16px 0}}
@media(prefers-reduced-motion:reduce){*,*:after{animation:none!important;transition:none!important}.motion,.motion-input{display:none}.stamp:hover,.stamp:active{transform:rotate(4deg)}}
</style></head><body><main>
<header><div class="brand"><b aria-hidden="true">r</b>rahul.1hrl.com</div>
<div><input class="motion-input" type="checkbox" id="motion" checked><label class="motion" for="motion"><i aria-hidden="true"></i>Motion</label></div></header>
<section class="scene" aria-label="Welcome postcard"><div><p class="intro">Welcome,</p><h1>Rahul<em>.</em></h1></div>
<div class="stamp-area"><input id="flag" type="checkbox" aria-label="Raise the mailbox flag"><label class="stamp" for="flag">
<svg viewBox="0 0 420 352" xmlns="http://www.w3.org/2000/svg" role="img" aria-labelledby="art-title">
<title id="art-title">Pip, a little red mailbox in walking boots, on a mint postage stamp</title>
<defs><pattern id="holes-x" width="16" height="352" patternUnits="userSpaceOnUse"><circle cx="8" r="4.6"/><circle cx="8" cy="352" r="4.6"/></pattern>
<pattern id="holes-y" width="420" height="16" patternUnits="userSpaceOnUse"><circle cy="8" r="4.6"/><circle cx="420" cy="8" r="4.6"/></pattern>
<mask id="perforation"><rect width="420" height="352" fill="white"/><rect width="420" height="352" fill="url(#holes-x)"/><rect width="420" height="352" fill="url(#holes-y)"/></mask>
</defs>
<g mask="url(#perforation)"><rect width="420" height="352" fill="#fffbee"/><rect x="14" y="14" width="392" height="324" fill="#c8d9ae"/>
<path d="M14 270Q91 237 171 255T406 237V338H14Z" fill="#b5c999"/>
<g fill="#304931" font-family="Georgia,serif"><text x="32" y="63" font-size="35" font-style="italic">Post</text><text x="388" y="62" text-anchor="end" font-size="32">1<tspan dy="-10" font-size="17">r</tspan></text></g>
<ellipse cx="211" cy="279" rx="90" ry="7" fill="#92aa81"/>
<g class="carrier">
<g fill="none" stroke="#323c31" stroke-width="12" stroke-linecap="round"><path d="M187 220q6 23-18 37l-13 10"/><path d="M227 219q-2 25 17 40l12 9"/></g>
<g fill="#593b30"><path d="M159 252q10 1 15 13l-22 14q-14 7-20-1-4-7 5-14z"/><path d="M246 256q8-4 13 1l17 10q12 10 0 13l-35-4q-6-7 5-20z"/></g>
<g class="arm"><path d="M159 187q-24 13-42-9" fill="none" stroke="#343b30" stroke-width="10" stroke-linecap="round"/><path d="M120 184q-12 5-20-9-7-13 0-15 5-2 10 8-3-15 4-14 5 0 6 14 8-5 10 1 2 4-10 15z" fill="#fff2ce"/></g>
<path d="M151 145q0-47 44-50l56-4q45-2 48 46l3 73q0 9-11 11l-125 14z" fill="#ab412c"/>
<path d="M140 152q-2-49 40-54 39-4 43 46l5 83-84 9z" fill="#e86c49"/>
<path d="m147 195 74-7 3 35-76 8z" fill="#d8593d"/>
<g class="letter"><path d="m154 147 11-38 44 9-11 36z" fill="#fff7d8"/><path d="m165 110 16 22 27-14" fill="none" stroke="#aa8d65" stroke-width="2.5"/></g>
<path d="m152 151 53-5" stroke="#723727" stroke-width="7" stroke-linecap="round"/>
<g fill="#322f25"><ellipse cx="161" cy="172" rx="3.7" ry="5.5"/><ellipse cx="194" cy="169" rx="3.7" ry="5.5"/></g>
<path d="M170 178q7 8 14-1" fill="none" stroke="#322f25" stroke-width="3.4" stroke-linecap="round"/>
<g class="flag"><path d="m278 176 41-1" stroke="#493f30" stroke-width="6" stroke-linecap="round"/><path d="m309 174-1-20 23-1 1 20z" fill="#f6cb65"/></g>
<circle cx="278" cy="176" r="6" fill="#f2ae76"/>
</g>
<path d="M32 299H388" stroke="#74896a"/><text x="32" y="323" font-family="monospace" font-weight="bold" font-size="13" letter-spacing="2" fill="#304931">PIP THE POSTBOX</text>
<path d="M359 317q5-6 11-2t16-2m-27 9q5-6 11-2t16-2" fill="none" stroke="#526b4e" stroke-width="1.5"/></g></svg></label>
<p class="caption"><span>Tap the stamp to raise Pip’s flag.</span><span>Mail’s up! Tap to lower the flag.</span></p></div></section>
<footer><span>Rahul’s post office</span><svg aria-hidden="true" viewBox="0 0 72 22" fill="none" stroke="currentColor"><path d="M1 6q9-7 18-2t18 0 18 0 16-1M1 12q9-7 18-2t18 0 18 0 16-1M1 18q9-7 18-2t18 0 18 0 16-1"/></svg></footer>
</main></body></html>`));
rahul.notFound((c) => c.redirect("/", 302));
