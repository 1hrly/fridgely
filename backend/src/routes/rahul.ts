import * as Sentry from "@sentry/cloudflare";
import { Hono } from "hono";
import { html } from "hono/html";
import type { AppEnv } from "../types";
import { ICON_LINKS, icons } from "./icons";

// rahul.1hrl.com: a public welcome with three original shape mascots.
export const rahul = new Hono<AppEnv>();
rahul.use(Sentry.honoMiddleware(rahul));
rahul.route("/", icons);
rahul.get("/", (c) => c.html(html`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>Welcome RAHUL</title>${ICON_LINKS}
<style>
:root{color-scheme:light;--paper:#fff;--ink:#111}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font-family:"Helvetica Neue",Arial,sans-serif;-webkit-font-smoothing:antialiased}
main{display:flex;flex-direction:column;min-height:100svh}
input{position:absolute;width:1px;height:1px;clip-path:inset(50%);overflow:hidden}
.scene{flex:1;position:relative;display:grid;place-items:center;isolation:isolate;min-height:440px}
.greeting{text-align:center;max-width:48%;z-index:1}
h1{margin:0;font-size:clamp(48px,6.1vw,88px);font-weight:500;line-height:1.04;letter-spacing:-.066em;text-wrap:balance}
h1 span{display:block}
.crew{position:absolute;inset:0;overflow:hidden;overflow:clip;pointer-events:none}
.wing{position:absolute;width:min(37vw,550px);top:50%;display:block;cursor:pointer;pointer-events:auto;touch-action:manipulation;transform:translateY(-50%)}
.wing-left{left:-2%;--edge:-115%}
.wing-right{right:-2%;--edge:115%}
.wing svg{display:block;width:100%;height:auto;overflow:visible}
@keyframes enter-side{from{opacity:0;transform:translate3d(var(--edge),0,0)}to{opacity:1;transform:none}}
@keyframes replay-side{from{opacity:0;transform:translate3d(var(--edge),0,0)}to{opacity:1;transform:none}}
@media(prefers-reduced-motion:no-preference){
 .wing svg{animation:enter-side 1.05s cubic-bezier(.22,.73,.19,1) both}
 .wing-right svg{animation-delay:80ms}
 #play:checked ~ .crew svg{animation-name:replay-side}
}
#play:focus-visible ~ .crew .wing{outline:3px solid #222;outline-offset:-3px;border-radius:32px}
.limbs,.shoes,.shine,.smile{fill:none;stroke-linecap:round;stroke-linejoin:round}
.limbs{stroke:#29283d;stroke-width:9}.shoes{stroke-width:13}.shine{stroke-width:7}.smile{stroke:#29283d;stroke-width:4.5}
.crescent,.arch,.diamond{transform-box:fill-box;transform-origin:50% 90%}
.pose{display:block;transform-box:fill-box;transform-origin:50% 90%;transition:transform .22s cubic-bezier(.19,1,.22,1)}
#play:checked ~ .crew .pose-blue{transform:rotate(-9deg) translateY(-6px)}
#play:checked ~ .crew .pose-pink{transform:rotate(6deg) scale(1.04,.97)}
#play:checked ~ .crew .pose-lime{transform:translateY(-12px) rotate(9deg)}
@keyframes breathe{50%{transform:translateY(-3px) rotate(1.4deg)}}
/* Enter from near the group, briefly overshoot, then hold the resting pose. */
@keyframes appear{
 0%{opacity:0;transform:translate(var(--from-x),var(--from-y)) scale(.68) rotate(-7deg)}
 68%{opacity:1;transform:translate(0,-2px) scale(1.025) rotate(1deg)}
 100%{opacity:1;transform:none}
}
@keyframes polish{0%,100%{stroke-dashoffset:68;opacity:0}20%{opacity:.96}80%{opacity:.88}99%{stroke-dashoffset:-68;opacity:0}}
@keyframes flash{from{stroke-dashoffset:68;opacity:0}25%{opacity:.95}to{stroke-dashoffset:-68;opacity:0}}
@keyframes scatter-in{from{opacity:0;transform:translate(var(--from-x),var(--from-y)) scale(.2)}72%{opacity:1;transform:scale(1.08)}to{opacity:1;transform:none}}
@keyframes scatter-again{from{opacity:0;transform:translate(var(--from-x),var(--from-y)) scale(.2) rotate(14deg)}72%{opacity:1;transform:scale(1.08)}to{opacity:1;transform:none}}
.spawn,.confetti{transform-box:fill-box;transform-origin:center}
.spawn-blue{--from-x:22px;--from-y:17px;--delay:50ms}
.spawn-pink{--from-x:-8px;--from-y:22px;--delay:160ms}
.spawn-lime{--from-x:-20px;--from-y:30px;--delay:280ms}
.sat-shine{fill:none;stroke:#fff;stroke-opacity:.75;stroke-width:2;stroke-linecap:round}
.glint{fill:none;stroke:white;stroke-width:4;stroke-linecap:round;stroke-dasharray:16 120;opacity:0;pointer-events:none}
@media(prefers-reduced-motion:no-preference){
 .spawn{animation:appear .9s var(--delay) cubic-bezier(.16,1,.6,1) both}
 .glint{animation:polish .72s calc(var(--delay) + .38s) ease-in-out both}
 #play:checked ~ .crew .glint{animation-name:flash;animation-delay:var(--delay)}
 .confetti{animation:scatter-in .72s var(--delay) cubic-bezier(.16,1,.6,1) both}
 #play:checked ~ .crew .confetti{animation-name:scatter-again}
 .crescent{animation:breathe 3s .4s ease-in-out 1}
 .arch{animation:breathe 3.3s .1s ease-in-out 1}
 .diamond{animation:breathe 3.6s .65s ease-in-out 1}

}
@media(max-width:700px){
 .scene{min-height:max(440px,100svh)}
 .greeting{max-width:88%}
 h1{font-size:clamp(48px,11vw,68px)}
 .wing{width:min(66vw,34svh,340px)}
 .wing-left{top:calc(50% - 65px);transform:translateY(-100%);left:-4%}
 .wing-right{top:calc(50% + 66px);transform:none;right:-4%}
}
@media(prefers-reduced-motion:reduce){*,*:after{animation:none!important;transition:none!important}}
</style></head><body><main>
<section class="scene" aria-label="Welcome">
<input id="play" type="checkbox" aria-label="Pose the shape mascots">
<div class="greeting"><h1>Welcome, <span>Rahul.</span></h1></div>
<div class="crew"><label class="wing wing-left" for="play" aria-label="Play with the crescent">
<svg viewBox="0 0 240 300" role="img" aria-label="A blue crescent in orange shoes">
<!-- A violet loop and a folded amber tile balance the crescent. -->
<g aria-hidden="true">
<ellipse cx="44" cy="146" rx="98" ry="110" fill="#eef5ff"/>
<ellipse cx="140" cy="300" rx="62" ry="41" fill="#fff3dc"/>
<g transform="translate(102 3) rotate(-19)">
<rect x="-25" y="-20" width="50" height="40" rx="12" fill="#ffb525"/>
<path d="M-24-9q0-11 12-11h6l28 26q-1 12-10 13z" fill="#ffdb81"/>
</g>
<path d="M-4 76q19-8 21-28t23-23" fill="none" stroke="#00c99b" stroke-width="8" stroke-linecap="round"/>
<g transform="translate(211 114) rotate(23)"><rect x="-17" y="-21" width="34" height="42" rx="14" fill="none" stroke="#b194ff" stroke-width="10"/></g>
<g fill="#ffd055"><circle cx="138" cy="74" r="5"/><circle cx="151" cy="62" r="3"/><circle cx="148" cy="82" r="2.5"/></g>
<g transform="translate(51 285) rotate(15)"><path d="M-16 12V-6m12 18v-27M8 12v-20" fill="none" stroke="#ff7151" stroke-width="7" stroke-linecap="round"/></g>
<path d="M112 282q17-22 34-1t33-1" fill="none" stroke="#7297ff" stroke-width="6" stroke-linecap="round"/>
<path d="m212 207 3 6 7 2-6 4-1 7-5-6-7 1 4-6-2-7z" fill="#ffc25c"/>
<circle cx="13" cy="222" r="8" fill="#fff"/><circle cx="213" cy="40" r="4" fill="#ffa451"/>
</g>
<!-- Offset feet and crank the crescent back slightly, like a dancer turning. -->
<g transform="translate(12 58) rotate(-12 100 110)"><g class="spawn spawn-blue"><g class="pose pose-blue"><g class="crescent">
<path d="M83 161q-8 26-32 29m67-24q9 21 6 40" class="limbs"/>
<path d="m54 187-16 3m85 15 16 1" class="shoes" stroke="#ff713a"/>
<path d="M54 120q-20 8-32-4m126 0q21-6 26-24" class="limbs"/>
<path d="M114 15c7-7 17-2 14 7-12 36 0 71 39 80 13 3 16 13 7 28-23 38-69 51-105 28C20 127 30 66 72 36c14-10 29-15 42-21Z" fill="#188bff"/>
<path d="M119 31c-10 42 9 72 48 79-13 8-36 5-49-6-20-16-21-48 1-73Z" fill="#0070ed"/>
<path d="M54 83q8-25 34-40" class="shine" stroke="#a8e9ff"/><circle cx="98" cy="38" r="3.5" fill="#e6fbff"/>
<g fill="#212556"><ellipse cx="62" cy="110" rx="5" ry="7"/><ellipse cx="96" cy="115" rx="5" ry="7"/></g>
<path d="M71 122q7 11 17 2" class="smile"/><ellipse cx="52" cy="121" rx="7" ry="4.5" fill="#6ac8ff"/>
<path class="glint" d="M54 83q8-25 34-40"/></g></g></g></g>
<g transform="translate(38 48) rotate(-26)"><g class="confetti" style="--from-x:32px;--from-y:23px;--delay:100ms"><rect x="-10" y="-5" width="21" height="10" rx="5" fill="#ff8c4d"/><path d="M-5-2h7" class="sat-shine"/></g></g>
<g transform="translate(193 244)"><g class="confetti" style="--from-x:4px;--from-y:-20px;--delay:300ms"><circle r="7" fill="#1dd1c0"/><circle cx="-2" cy="-2" r="2" fill="#cffff2"/></g></g>
<path fill="#ffa728" d="m180 45 4 11 11 4-11 4-4 11-4-11-11-4 11-4z"/>
</svg></label>
<label class="wing wing-right" for="play" aria-label="Play with the arch and diamond">
<svg viewBox="0 0 260 350" role="img" aria-label="A raspberry arch beside a skipping lime diamond">
<!-- Offset warm and cool cut-paper fields behind the right pair. -->
<g aria-hidden="true">
<path d="M258 25c-57-31-112 7-100 58 11 46 71 57 107 46z" fill="#f2f7e4"/>
<ellipse cx="199" cy="239" rx="91" ry="106" fill="#fff0f4"/>
<g transform="translate(44 28) rotate(22)"><path d="M-22 10a23 23 0 0 1 46 0" fill="none" stroke="#ffae30" stroke-width="11"/><path d="M-20 9q0-10 8-16" fill="none" stroke="#ffe19b" stroke-width="3" stroke-linecap="round"/></g>
<path d="m23 131 14-10 14 9 16-12" fill="none" stroke="#00c69e" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="102" cy="98" r="11" fill="#71c9ff"/><circle cx="99" cy="95" r="2.5" fill="#c7edff"/>
<g transform="translate(227 137) rotate(-22)"><rect x="-14" y="-5" width="28" height="10" rx="5" fill="#ff824a"/></g>
<path d="M5 199q8 0 11-11 4 11 12 11-10 3-12 12-3-10-11-12z" fill="#c3a9ff"/>
<g transform="translate(44 322) rotate(-24)"><rect x="-19" y="-14" width="38" height="28" rx="7" fill="#8164f5"/><path d="M-12-6h14" fill="none" stroke="#c5b6ff" stroke-width="4" stroke-linecap="round"/></g>
<path d="M139 339q6-16 19-12t22-9" fill="none" stroke="#1ac5a1" stroke-width="6" stroke-linecap="round"/>
<g fill="#ffb53e"><circle cx="211" cy="314" r="4"/><circle cx="223" cy="319" r="3"/><circle cx="220" cy="306" r="2"/></g>
</g>
<!-- The arch has a through-hole, a wide stance and a single lifted hand. -->
<g transform="translate(40 149) rotate(7 100 110)"><g class="spawn spawn-pink"><g class="pose pose-pink"><g class="arch">
<path d="m51 141-6 32m99-30q-3 17 16 26" class="limbs"/>
<path d="m44 173-18 3m133-8 16-7" class="shoes" stroke="#6432ec"/>
<path d="M37 93q-22 8-33-15m153 20q23 4 35-13" class="limbs"/>
<path d="M21 137V91C21 42 52 12 97 12c47 0 77 34 77 80v45q0 15-16 15h-24q-15 0-15-16V97c0-19-9-28-22-28-14 0-23 11-23 29v39q0 15-15 15H37q-16 0-16-15Z" fill="#ff4381"/>
<path d="M74 119V98c0-19 9-29 23-29 13 0 22 9 22 28v37q4 7 11 7V96c0-24-13-38-32-38-22 0-34 16-34 40v30q0 8 10 11Z" fill="#e91c65"/>
<path d="M38 66q8-27 37-37" class="shine" stroke="#ffb6d2"/><circle cx="86" cy="27" r="3.4" fill="#fff2f7"/>
<path d="M70 47q5-8 11 0m29-1q6-9 12 0m-34 4q7 11 15-1" class="smile"/>
<path class="glint" d="M38 66q8-27 37-37"/></g></g></g></g>
<!-- Soft diamond, tucked knees, and a face that looks down at the others. -->
<g transform="translate(137 12) scale(.78) rotate(12 69 70)"><g class="spawn spawn-lime"><g class="pose pose-lime"><g class="diamond">
<path d="m48 99-6 19 13 8m31-24 17 10 9-8M28 66q-14 1-19-11m99 9q15 0 22-14" class="limbs"/>
<path d="m54 127 9-4m48-18 5-8" class="shoes" stroke="#007fba"/>
<path d="M57 7Q68-3 79 7l42 40q14 13 3 27L83 117q-12 12-25 1L14 79Q0 67 12 52Z" fill="#a9e72d"/>
<path d="M17 79l42 33q12 10 23-2l42-42q-1 7-6 12l-35 37q-13 12-25 1Z" fill="#77cc26"/>
<path d="m23 56 30-31" class="shine" stroke="#efffb9"/><circle cx="62" cy="18" r="3" fill="#f9ffe9"/>
<g fill="#274230"><ellipse cx="42" cy="67" rx="4.5" ry="6"/><ellipse cx="73" cy="68" rx="4.5" ry="6"/></g>
<path d="M51 78q6 6 13 0" class="smile"/>
<path class="glint" d="m23 56 30-31"/></g></g></g></g>
<g transform="translate(63 69) rotate(19)"><g class="confetti" style="--from-x:-10px;--from-y:23px;--delay:210ms"><rect x="-9" y="-9" width="18" height="18" rx="5" fill="#b890ff"/><path d="M-5-2v-2q0-1 2-1h4" class="sat-shine"/></g></g>
<g transform="translate(242 165) rotate(-19)"><g class="confetti" style="--from-x:-30px;--from-y:-12px;--delay:140ms"><path d="M-4-9q4-6 8 0l8 14q2 5-3 5H-9q-5 0-3-5z" fill="#ffb91e"/><path d="m-5 3 4-7" class="sat-shine"/></g></g>
<circle cx="21" cy="245" r="5" fill="#ffae22"/>
</svg></label></div></section>
</main></body></html>`));
rahul.notFound((c) => c.redirect("/", 302));
