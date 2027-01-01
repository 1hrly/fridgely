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
:root{color-scheme:light;--paper:#fffdf8;--ink:#24392e;--red:#b84129;--rule:#b9bcae}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font-family:"Helvetica Neue",Arial,sans-serif;-webkit-font-smoothing:antialiased}
main{width:min(1180px,90%);min-height:100svh;margin:auto;display:flex;flex-direction:column}
header,.caption{font:600 12px/1.5 ui-monospace,Menlo,monospace;letter-spacing:.06em}
header{display:flex;align-items:center;justify-content:space-between;gap:20px}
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
.scene{flex:1;display:grid;grid-template-columns:.84fr 1.16fr;gap:2%;align-items:center;padding:clamp(45px,7vw,108px) 2%}
.intro{margin:0 0 16px;font:italic clamp(34px,4.2vw,62px)/1.15 Georgia,serif;letter-spacing:-.05em}
h1{margin:0;font-size:clamp(86px,11vw,154px);font-weight:550;line-height:.94;letter-spacing:-.085em}
h1 em{font-style:normal;color:var(--red)}
.playground{position:relative}
.crew{display:block;cursor:pointer;transition:transform .22s cubic-bezier(.19,1,.22,1)}
.crew svg{display:block;width:100%;height:auto;overflow:visible}
.limbs,.shoes,.shine,.smile{fill:none;stroke-linecap:round;stroke-linejoin:round}
.limbs{stroke:#29283d;stroke-width:9}.shoes{stroke-width:13}.shine{stroke-width:7}.smile{stroke:#29283d;stroke-width:4.5}
.crescent,.arch,.diamond{transform-box:fill-box;transform-origin:50% 90%}
.pose{display:block;transform-box:fill-box;transform-origin:50% 90%;transition:transform .22s cubic-bezier(.19,1,.22,1)}
#play:checked + .crew .pose-blue{transform:rotate(-9deg) translateY(-6px)}
#play:checked + .crew .pose-pink{transform:rotate(6deg) scale(1.04,.97)}
#play:checked + .crew .pose-lime{transform:translateY(-12px) rotate(9deg)}
.caption{text-align:center;font-weight:500;letter-spacing:.01em;color:#48594d;margin:10px 0 0}
.caption span:last-child,#play:checked ~ .caption span:first-child{display:none}
#play:checked ~ .caption span:last-child{display:inline}
@keyframes breathe{50%{transform:translateY(-3px) rotate(1.4deg)}}
@keyframes arrive{from{opacity:0;transform:translateY(10px)}to{opacity:1;transform:none}}
@media(prefers-reduced-motion:no-preference){
 main:has(#motion:checked) .playground{animation:arrive 1.3s cubic-bezier(.16,1,.6,1) both}
 main:has(#motion:checked) .crescent{animation:breathe 3s -.8s ease-in-out infinite}
 main:has(#motion:checked) .arch{animation:breathe 3.3s -2s ease-in-out infinite}
 main:has(#motion:checked) .diamond{animation:breathe 3.6s -.3s ease-in-out infinite}
 .crew:active{transform:scale(.99);transition-duration:.08s}
}
main:has(#motion:not(:checked)) *{transition:none!important}
@media(max-width:700px){main{width:88%}header{padding:14px 0}.scene{grid-template-columns:1fr;align-content:center;gap:34px;padding:38px 0}.intro{margin-bottom:6px}.caption{margin-top:16px}}
@media(prefers-reduced-motion:reduce){*,*:after{animation:none!important;transition:none!important}.motion,.motion-input{display:none}}
</style></head><body><main>
<header><div class="brand"><b aria-hidden="true">r</b>rahul.1hrl.com</div>
<div><input class="motion-input" type="checkbox" id="motion" checked><label class="motion" for="motion"><i aria-hidden="true"></i>Motion</label></div></header>
<section class="scene" aria-label="Welcome"><div><p class="intro">Welcome,</p><h1>Rahul<em>.</em></h1></div>
<div class="playground"><input id="play" type="checkbox" aria-label="Pose the shape mascots"><label class="crew" for="play">
<svg viewBox="0 0 580 370" role="img" aria-labelledby="shape-title" xmlns="http://www.w3.org/2000/svg">
<title id="shape-title">A blue crescent leans toward a raspberry arch while a lime diamond skips above them.</title>
<!-- Offset feet and crank the crescent back slightly, like a dancer turning. -->
<g transform="translate(39 117) rotate(-12 100 110)"><g class="pose pose-blue"><g class="crescent">
<path d="M83 161q-8 26-32 29m67-24q9 21 6 40" class="limbs"/>
<path d="m54 187-16 3m85 15 16 1" class="shoes" stroke="#ff713a"/>
<path d="M54 120q-20 8-32-4m126 0q21-6 26-24" class="limbs"/>
<path d="M114 15c7-7 17-2 14 7-12 36 0 71 39 80 13 3 16 13 7 28-23 38-69 51-105 28C20 127 30 66 72 36c14-10 29-15 42-21Z" fill="#188bff"/>
<path d="M119 31c-10 42 9 72 48 79-13 8-36 5-49-6-20-16-21-48 1-73Z" fill="#0070ed"/>
<path d="M54 83q8-25 34-40" class="shine" stroke="#a8e9ff"/><circle cx="98" cy="38" r="3.5" fill="#e6fbff"/>
<g fill="#212556"><ellipse cx="62" cy="110" rx="5" ry="7"/><ellipse cx="96" cy="115" rx="5" ry="7"/></g>
<path d="M71 122q7 11 17 2" class="smile"/><ellipse cx="52" cy="121" rx="7" ry="4.5" fill="#6ac8ff"/>
</g></g></g>
<!-- The arch has a through-hole, a wide stance and a single lifted hand. -->
<g transform="translate(226 138) rotate(7 100 110)"><g class="pose pose-pink"><g class="arch">
<path d="m51 141-6 32m99-30q-3 17 16 26" class="limbs"/>
<path d="m44 173-18 3m133-8 16-7" class="shoes" stroke="#6432ec"/>
<path d="M37 93q-22 8-33-15m153 20q23 4 35-13" class="limbs"/>
<path d="M21 137V91C21 42 52 12 97 12c47 0 77 34 77 80v45q0 15-16 15h-24q-15 0-15-16V97c0-19-9-28-22-28-14 0-23 11-23 29v39q0 15-15 15H37q-16 0-16-15Z" fill="#ff4381"/>
<path d="M74 119V98c0-19 9-29 23-29 13 0 22 9 22 28v37q4 7 11 7V96c0-24-13-38-32-38-22 0-34 16-34 40v30q0 8 10 11Z" fill="#e91c65"/>
<path d="M38 66q8-27 37-37" class="shine" stroke="#ffb6d2"/><circle cx="86" cy="27" r="3.4" fill="#fff2f7"/>
<path d="M70 47q5-8 11 0m29-1q6-9 12 0m-34 4q7 11 15-1" class="smile"/>
</g></g></g>
<!-- Soft diamond, tucked knees, and a face that looks down at the others. -->
<g transform="translate(382 16) rotate(12 69 70)"><g class="pose pose-lime"><g class="diamond">
<path d="m48 99-6 19 13 8m31-24 17 10 9-8M28 66q-14 1-19-11m99 9q15 0 22-14" class="limbs"/>
<path d="m54 127 9-4m48-18 5-8" class="shoes" stroke="#007fba"/>
<path d="M57 7Q68-3 79 7l42 40q14 13 3 27L83 117q-12 12-25 1L14 79Q0 67 12 52Z" fill="#a9e72d"/>
<path d="M17 79l42 33q12 10 23-2l42-42q-1 7-6 12l-35 37q-13 12-25 1Z" fill="#77cc26"/>
<path d="m23 56 30-31" class="shine" stroke="#efffb9"/><circle cx="62" cy="18" r="3" fill="#f9ffe9"/>
<g fill="#274230"><ellipse cx="42" cy="67" rx="4.5" ry="6"/><ellipse cx="73" cy="68" rx="4.5" ry="6"/></g>
<path d="M51 78q6 6 13 0" class="smile"/>
</g></g></g>
<g class="sparks" fill="#ffae22"><path d="m249 75 4 10 10 4-10 4-4 10-4-10-10-4 10-4z"/><circle cx="272" cy="68" r="4"/><path d="m488 202 3 8 8 3-8 3-3 8-3-8-8-3 8-3z"/></g>
</svg>
</label><p class="caption"><span>Tap the shapes to play.</span><span>Tap again to reset.</span></p></div></section>
</main></body></html>`));
rahul.notFound((c) => c.redirect("/", 302));
