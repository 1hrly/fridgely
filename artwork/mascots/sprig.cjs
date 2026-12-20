const {l,p,g,e,b,dot,rot,at,pop,scene,track:k}=require("./ink.cjs");
const ink="#053D38",mint="#95ECC0",edge="#22B384",light="#CEF8CD",pine="#007463",cream="#FFFDF1";
const leaf="#C6F252",green="#5BCD65",red="#FB543E",scarlet="#C73225",sky="#3269EA",navy="#193D9A",blue="#93CAFE",sun="#FFBC34",petal="#FFABAE",lilac="#BB9CFF", plum="#563DAD";
const nod=(base=0,range=4,t=40)=>k([[0,base],[t,base+range],[t+18,base-range*.42],[t+34,base],[168,base]]);
const tilt=(x,y,a,t=0)=>({a:[x,y],r:k([[0,a],[24+t,a-3],[42+t,a+1],[64+t,a],[124,a+1.4],[168,a]])});
const move=(x,y,dx,dy,t=32)=>k([[0,[x,y]],[t,[x+dx,y+dy]],[t+23,[x,y]],[168,[x,y]]]);
const sway=(x,y,a,r,t=38)=>({a:[x,y],r:nod(a,r,t)});
const greenLeaf=(x,y,r=0,scale=100)=>at("Sprout",x,y,r,scale,
    rot("Small leaf",0,0,nod(0,-12,49),p("M1 3C-5 -39 -36 -51 -71 -44C-65 -8 -35 3 1 3Z",green)),
    rot("Large leaf",0,0,nod(0,10,47),p("M-3 2C-3 -51 36 -74 84 -66C76 -16 47 1 -3 2Z",leaf),
        p("M-2 2C9 -12 33 -31 55 -42Q32 -17 24 -2Z",green)));
const blink=t=>k([[0,[100,100]],[t,[100,100]],[t+4,[99,7]],[t+8,[100,100]],[168,[100,100]]]);
function eye(x,y,dx,dy,t,action=0,lashes=false,gaze){
    return pop("Blink",x,y,blink(t),
        lashes?l(`M${x-12} ${y-10}q-13 -6 -16 -18`,ink,6):null,
        e(x,y,22,29,cream),
        g("Glance",{pos:gaze ?? move(0,0,action,action?-3:0,41)},e(x+dx,y+dy,11.4,17,ink)));
}
function face({mood="smile",look=4,up=0,peek=0,lashes=false,gaze,t=92,x=0,y=0}={}){
    const closed=mood==="sleep";
    const happy=mood==="joy"||mood==="laugh";
    const happyEye=(x)=>l(`M${x-14} ${145+(closed?-5:1)}q13 ${closed?20:-23} 28 0`,ink,8);
    return g("Expression",{pos:[x,y]},
        e(136,168,14,8,"#FF9068"),e(239,168,14,8,"#FF9068"),
        (happy||closed)?happyEye(161):eye(161,141,look,up,t,peek,lashes,gaze),
        (happy||closed||mood==="wink")?happyEye(215):eye(215,141,look,up,t,peek,false,gaze),
        ["laugh","grin"].includes(mood)?
        rot("Smile",188,173,-5,p("M170 169Q186 173 207 169C207 202 172 199 170 169Z",ink),p("M178 186Q189 178 201 185Q190 197 178 186Z",red)):
        mood==="oh"?e(187,178,8,10,ink):
        mood==="oops"?l("M179 181Q189 168 201 181",ink,6):
        closed?l("M182 171Q189 178 195 171",ink,5):l("M174 174C179 185 194 186 202 173",ink,6.8));
}
const shell = [
    p("M136 83H253Q302 83 302 133V256Q302 301 253 301H136Z",edge),
    p("M136 211H302V224H181Z",pine),
    p("M99 222H270V256Q270 301 228 301H140Q99 301 99 257Z","#62D7A1"),
    p("M99 227Q99 219 107 219H262Q270 219 270 227V250Q270 291 229 291H140Q99 291 99 250Z",mint),
    p("M99 133Q99 83 148 83H224Q270 83 270 133V206Q270 214 261 214H108Q99 214 99 206Z",mint),
    p("M99 204Q99 210 109 210H261Q270 210 270 202V217Q270 220 265 220H105Q99 220 99 217Z",pine),
    b(112,160,11,36,5.5,pine),b(112,234,11,45,5.5,pine),
];
function torso(options={}) {
    const {r=0,dx=0,dy=0,back=[],front=[],head=[],leaves=greenLeaf(189,85),buttons=[],mask=[]}=options;
    return at("Cabinet",dx,dy,0,100,g("Lean",options.lean ?? tilt(200,263,r),back,leaves,g("Shell",{},shell),buttons,mask.length?mask:face(options),head,front));
}
const sneaker=[
    p("M-16 -8Q-18 -17 -8 -17H9Q17 -17 18 -10L24 -4C45 -3 52 5 52 14H-19Q-22 7 -16 -8Z",leaf),
    p("M-20 9H52Q55 18 46 18H-14Q-23 18 -20 9Z",ink),
    l("M15 0L21 -5",ink,3.6),l("M23 3L28 -2",ink,3.6)];

// Mirror the toe, not the ankle. A swing rotates the whole leg around its hip.
function leg(hip,[x,y,kneeX,kneeY,angle=0,swing=0,direction=hip<200?-1:1]){
    return rot("Leg",hip,272,swing?nod(0,swing,36):0,
        l(`M${hip} 272Q${kneeX} ${kneeY} ${x} ${y}`,ink,18),
        g("Sneaker",{pos:[x,y],r:angle,scale:[direction*100,100]},sneaker));
}
const legs=(left,right)=>g("Stride",{},leg(155,left),leg(235,right));
const still=legs([145,354,153,312],[249,354,239,313]);
const skip=legs([94,331,152,319,16,6],[227,353,232,316]);
const run=legs([96,348,133,319,7],[293,328,244,313,17,-7]);
const sit=legs([93,358,153,354,14],[305,358,237,354,-14]);
// Both shoes support the wide stance. Keep the celebratory motion above the hips.
const wide=legs([97,351,155,327,12],[301,351,241,327,-12]);
const together=legs([157,353,164,319],[232,353,224,319]);
const step=legs([134,354,152,321],[291,337,245,320,-12,-5]);
const fist=(x,y,r=0,s=100)=>at("Grip",x,y,r,s,p("M-20 8C-28 -7 -13 -23 -4 -26C4 -28 8 -22 5 -16C19 -24 31 -3 18 13Q-4 32 -20 8Z",ink));
const hand=(x,y,r,s=100)=>at("Wave",x,y,r,s,p("M-21 13C-35 6 -38 -5 -34 -9Q-29 -15 -18 -6C-28 -29 -26 -38 -19 -39C-12 -41 -8 -31 -5 -18C-7 -45 0 -50 7 -47Q14 -45 11 -19C17 -38 25 -39 29 -34C34 -27 24 -11 24 -2Q23 23 7 26Q-8 29 -21 13Z",ink));
const wave=[l("M292 226Q346 237 336 157",ink,18),
    rot("Hello",336,161,k([[0,7],[14,-15],[28,19],[42,-16],[56,10],[69,4],[168,7]]),hand(336,148,4,88))];
const waveL=g("Left arm",{pos:[400,0],scale:[-100,100]},wave);
const salute=[l("M110 221C44 237 47 192 47 159",ink,18),
    rot("Salute",47,159,k([[0,0],[18,-8],[34,7],[51,-7],[72,0],[168,0]]),hand(47,149,0,71))];
// Split at a common elbow so the shoulder hides behind the cabinet but the
// forearm crosses in front. Both halves follow the same transform as the prop.
function carry(prop,left,right,motion={}) {
    const back=[],front=[prop];
    for (const [side,[x,y,angle]] of [[-1,left],[1,right]]) {
        const shoulder=200+side*69;
        const elbow=side<0?Math.min(67,x-39):Math.max(333,x+39);
        const bend=y<221?-1:1;
        const level=y-bend*22;
        back.push(l(`M${shoulder} 214C${shoulder+side*36} 214 ${elbow} ${level-bend*24} ${elbow} ${level}`,ink,18));
        front.push(l(`M${elbow} ${level}Q${elbow} ${y+bend*6} ${x} ${y}`,ink,18),fist(x,y,angle,94));
    }
    return {back:g("Shoulders",motion,back),front:g("Carry",motion,front)};
}
const hip=[l("M118 216C56 217 52 264 104 265",ink,18),fist(97,265,33,76)];
const hipR=g("Right arm",{pos:[400,0],scale:[-100,100]},hip);
const bow=rot("Silk ribbon",247,82,nod(16,12,41),
    p("M244 79C187 20 168 47 179 99C183 125 221 100 244 86Z",red),
    p("M241 82Q189 69 192 91Q205 105 241 82Z",scarlet),
    p("M246 83C291 14 319 31 311 97C307 129 268 93 246 88Z",red),
    p("M250 83Q296 58 300 87Q292 104 250 83Z",scarlet),
    b(230,64,31,36,13,red));
const cap=rot("Brim",177,80,nod(-10,9,38),
    p("M92 116Q96 38 166 38C220 38 255 58 268 97Z",sky),
    p("M167 38Q221 50 221 102L268 97C255 56 216 36 167 38Z",navy),
    p("M86 103C126 89 210 80 274 94C224 93 137 134 76 121Q44 115 86 103Z",sky),
    p("M63 116Q135 98 222 97C168 111 93 139 63 116Z",navy),
    b(151,32,27,11,5,navy),
    p("M146 80Q144 56 168 56Q168 78 146 80Z",leaf));
const heart=(x,y,r=0,s=100)=>at("Love",x,y,r,s,p("M0 -34C-38 -83 -112 -17 -54 33L0 73L53 33C113 -19 38 -81 0 -34Z",red));
const headphones=[p("M87 167C54 -6 337 8 307 166L293 164C317 28 72 13 105 162Z",plum),
    b(70,125,41,82,20,plum),b(89,121,24,89,12,lilac),b(277,121,29,89,13,plum),b(293,126,37,80,18,lilac)];
function character(name,feet,options,extras=[]){
    scene(name,feet,torso(options),extras);
}
character("Ribbon",skip,{r:4,look:7,up:-1,lashes:true,peek:-5,leaves:greenLeaf(171,89,-12,89),head:bow,back:[wave,hip]});
character("Cap",run,{r:-5,look:-7,mood:"grin",leaves:greenLeaf(220,78,24,86),head:cap,
    back:[l("M109 213Q31 220 69 125",ink,18),l("M297 218Q335 222 352 272",ink,18),fist(352,274,93)],
    front:g("Tip",sway(85,119,0,9,37),fist(76,117,20,94))});
character("Beats",still,{r:-7,mood:"sleep",leaves:greenLeaf(194,85,7,92),head:headphones,
    back:[l("M109 224C48 259 43 199 81 173",ink,18),l("M295 229Q361 253 324 175",ink,18)],
    front:[fist(81,166,0),fist(322,161,38)]},
    [rot("Note",341,75,nod(15,-16),dot(341,76,10,plum),p("M345 77V37Q370 35 373 56Q363 51 352 52V77Z",plum))]);
character("Hug",still,{r:4,mood:"joy",...carry(
    pop("Thump",184,260,k([[0,[100,100]],[25,[108,108]],[38,[100,100]],[49,[104,104]],[63,[100,100]],[168,[100,100]]]),heart(184,259,-6,91)),
    [134,263,28],[238,266,-20])});
const glasses=[l("M128 134L251 134",ink,9),b(133,130,51,38,16,ink),b(193,130,51,38,16,ink),
    l("M143 151L152 141",pine,6),l("M204 151L213 141",pine,6),l("M174 179Q189 188 203 176",ink,6)];
const paper=[p("M83 201L192 227L304 197L288 306L189 329L104 309Z","#A4CBF5"),
    p("M83 201L192 227L189 329L104 309Z","#BDDFFF"),p("M198 234L296 207L282 295L196 315Z","#F1F4D7"),
    dot(242,261,28,red),p("M245 245Q239 217 261 221Q264 239 245 245",pine),
    l("M105 225L169 239",ink,9),l("M111 245L171 258",sky,4),l("M114 259L173 271",sky,4),l("M118 274L156 284",sky,4)];
character("Incognito",sit,{r:3,dy:23,mask:glasses,...carry(paper,[104,266,15],[291,265,-18],sway(194,300,-3,5))});
const bag=rot("Bag",66,254,nod(6,8,50),
    rot("Loaf",87,214,-16,b(71,134,39,127,20,"#F39D35"),l("M71 164L88 156","#FFDE8C",8),l("M74 188L90 181","#FFDE8C",8)),
    p("M116 232C84 188 111 173 125 191C114 148 173 150 151 193C179 164 188 200 144 236Z",pine),
    p("M109 254Q77 169 65 191Q49 205 109 254",red),
    p("M52 218H161L153 307Q152 314 143 314H72Q62 314 62 302Z",sun),
    p("M52 218H74L84 314H69Q62 314 61 302Z","#EF7728"),
    l("M95 237C95 271 133 271 133 237",ink,6));
const board=g("Cruiser",{},dot(118,366,13,ink),dot(271,366,13,ink),
    p("M37 320Q67 337 101 337H303Q336 338 360 316Q352 357 300 357H105Q48 356 37 320Z",red),
    l("M69 337Q84 342 106 342H302Q326 342 342 334",ink,7));
const skating=legs([117,321,157,296,0,0,1],[260,321,258,290]);
scene("Welcome",g("Balance",{},skating,board),g("Kick push",{pos:move(0,0,0,-6,34)},torso({r:3,dy:-4,look:7,mood:"grin",peek:-6,
    back:[wave,l("M119 204C56 190 33 213 34 238",ink,18)],
    front:[at("Market",21,84,0,69,bag),l("M34 238Q35 260 67 259",ink,18),fist(67,259,25)]})));
const click=pop("Shutter",204,236,k([[0,[100,100]],[31,[100,100]],[38,[94,94]],[47,[103,103]],[64,[100,100]],[168,[100,100]]]),
    b(134,185,31,22,5,red),b(117,198,174,96,18,sun),b(132,211,21,13,3,cream),b(262,212,18,9,4,ink),
    p("M175 202L187 183H231L246 202Z",sun),dot(210,249,47,ink),dot(210,249,35,sky),dot(210,249,27,navy),
    dot(197,236,10,cream),dot(224,260,5,blue));
const flash=g("Flash",{a:[308,127],scale:k([[0,[0,0]],[36,[0,0]],[42,[112,112]],[58,[0,0]],[168,[0,0]]])},
    p("M293 161L306 117L333 124L365 73L343 143L317 137Z",sun));
character("Camera",still,{r:-7,mood:"wink",look:6,head:flash,
    ...carry(g("Snapshot",{pos:[0,12]},click),[120,268,63],[287,273,-44],{pos:move(0,0,0,-9,32)})});
const berry=(x,y,r=0,s=100)=>at("Strawberry",x,y,r,s,
    p("M0 26C-15 25 -43 -21 -6 -17C18 -28 34 -13 18 8Q10 26 0 26Z",red),
    p("M-3 -15Q-25 -15 -25 -28Q-13 -31 -5 -22L-9 -35Q0 -37 4 -21Q15 -35 26 -27Q23 -16 6 -14Z",pine),
    l("M-11 -5L-10 -2","#FFDE87",3),l("M0 4L1 8","#FFDE87",3),l("M9 -6L8 -2","#FFDE87",3));
const toque=rot("Toque",145,93,nod(-12,-8,41),
    p("M86 71C34 70 41 7 91 22C102 -7 152 -5 162 20C199 -2 228 48 189 67V101Q141 116 86 103Z","#96BEEF"),
    p("M85 60C42 56 48 11 92 22Q113 -8 139 10C163 34 193 14 193 42Q192 58 166 59V94H85Z","#D5EAFE"));
const scarf=[p("M99 207Q157 222 269 207L270 226Q179 246 99 220Z",red),p("M258 211Q299 220 311 275Q261 270 258 211Z",scarlet),p("M258 215Q244 255 263 285Q295 248 258 215Z",red)];
// Both hands, handles and skillet move together. Only the vegetables
// leave the rim, returning to their starting positions before the next dip.
const skillet=[
    l("M100 272H290",ink,16),e(195,272,81,17,navy),
    [red,leaf,sun,green,red].map((color,i)=>{
        const x=137+i*29, t=32+i*3;
        return g("Sauté",{pos:k([[0,[x,268]],[t,[x,268],[.32,.67,.67,1]],
            [t+17,[x+6,221+i%2*15],[.33,0,.67,.33]],[t+34,[x,268]],[168,[x,268]]]),
            r:nod(i*30,160,t+18)},b(-13,-9,26,18,8,color));
    }),
    p("M114 270Q195 288 276 270Q270 318 195 318Q120 318 114 270Z",ink),
    l("M139 291Q153 302 184 303",edge,6)];
character("Chef",wide,{look:1,up:7,dy:11,leaves:greenLeaf(210,86,10,98),head:toque,
    ...carry(skillet,[99,272,25],[291,272,-25],
        {pos:k([[0,[0,0]],[23,[0,6]],[37,[0,-9]],[68,[0,5]],[88,[0,0]],[168,[0,0]]])})});
const cakes=[b(111,308,181,13,6,sky),b(126,281,152,28,14,"#DE742B"),b(135,261,148,27,13,sun),b(130,243,148,24,12,"#E68A39"),
    p("M131 255Q129 240 152 240H261Q279 240 278 254C277 273 254 251 252 265C252 298 229 293 229 266Q226 254 204 266C187 272 177 271 169 260Q141 272 131 255Z",cream),
    berry(174,227,-12,76),berry(226,231,24,84)];
character("Pancakes",step,{r:4,mood:"laugh",...carry(cakes,[115,298,30],[285,298,-32],{pos:move(0,0,0,-14,31)})});
const pencil=(x,y,r)=>at("Pencil",x,y,r,100,b(-16,-137,32,165,4,sun),b(1,-127,15,158,3,"#FF903D"),b(-16,-146,32,32,8,red),
    b(-16,-124,32,17,1,blue),p("M-16 28L16 28L0 68Z","#FFCE96"),p("M-6 53H6L0 68Z",ink));
const card=rot("Name tag",190,258,-6,b(135,235,110,57,6,cream),b(135,224,110,15,4,sky),dot(159,265,12,red),b(180,256,49,6,3,sky),b(180,270,28,6,3,sky));
character("Pencil",still,{r:6,look:9,up:-5,mood:"oh",peek:-8,back:[hip,l("M299 219Q353 222 308 278",ink,18)],buttons:card,
    front:[rot("Think",307,269,nod(0,-10,35),pencil(306,261,8),fist(310,267,36))]});
const signature=g("Autograph",{a:[177,275],r:nod(-7,6,60)},
    b(100,222,169,98,8,"#CFE6FF"),b(100,218,169,22,5,sky),dot(132,229,5,cream),dot(147,229,5,cream),
    l("M124 288C194 257 150 230 145 277C142 314 186 245 175 277Q170 300 203 272Q206 285 232 271",sky,6));
character("Autograph",together,{r:-7,mood:"joy",
    ...carry([signature,rot("Signed",314,250,nod(0,12),at("Nib",314,250,9,70,pencil(0,0,19)))],[107,281,44],[314,250,44])});
const hat=rot("Party hat",255,91,nod(22,12),p("M210 98L256 6L304 97Q257 120 210 98Z",lilac),
    p("M227 64L274 41L284 60L215 88Z",plum),dot(256,10,13,sun));
const cake=g("Cake",sway(246,302,2,-5),
    b(183,247,122,66,11,sun),b(183,273,122,13,1,petal),b(166,308,158,13,6,sky),
    p("M179 250Q179 239 193 239H296Q311 239 310 252C310 269 292 269 287 258C284 281 257 277 256 257C253 276 232 275 229 258C219 276 203 270 203 258Q181 272 179 250Z",red),
    b(236,213,14,27,2,sky),rot("Candle",243,209,nod(0,-17),p("M243 215C222 213 240 202 244 193Q264 212 243 215Z",sun)));
character("Birthday",wide,{r:3,dy:18,mood:"laugh",leaves:greenLeaf(160,84,-8,78),head:hat,
    back:[waveL,l("M279 205Q339 208 337 253",ink,18)],
    front:[g("Serve",{pos:[8,34],scale:[82,82]},cake),l("M337 253Q334 282 261 277",ink,18),fist(261,277,-18)]});

const mug=[l("M230 241C312 203 310 299 234 283",red,15),
    p("M126 222H252V275Q252 309 189 309Q126 309 126 272Z",red),
    e(189,222,63,12,"#FF8866"),e(189,224,51,8,"#8B392A"),p("M184 280Q158 276 161 252Q185 251 184 275Q193 244 217 249Q217 277 184 280Z",cream)];
const steam=(x,y,t)=>g("Steam",{pos:k([[0,[x,y]],[t,[x,y]],[t+65,[x+7,y-10]],[t+88,[x,y]],[168,[x,y]]]),opacity:k([[0,100],[t+28,90],[t+63,0],[t+90,100],[168,100]])},
    l("M0 0C-15 -10 13 -16 0 -23",cream,6));
character("Morning",sit,{r:-4,dy:24,mood:"sleep",
    ...carry([mug,steam(157,204,9),steam(213,208,26)],[132,271,44],[277,269,-12],{pos:move(0,0,0,-19,50)})});
const lemonade=rot("Fresh squeezed",319,258,nod(7,9),
    l("M289 189V139L319 122",red,10),
    p("M244 174H332L320 296Q320 303 312 303H264Q254 303 254 296Z","#CFEFFF"),
    p("M243 194Q260 204 289 195Q313 188 330 194L320 296Q320 303 312 303H264Q254 303 254 296Z",sun),
    dot(255,189,30,leaf),dot(255,189,23,cream),dot(255,189,19,sun),
    l("M236 189H274",cream,4),l("M245 173L265 205",cream,4),l("M265 173L245 205",cream,4),
    rot("Ice",277,235,25,b(264,222,26,26,7,"#FFE290")),dot(300,264,6,"#FFE290"));
character("Noon",step,{r:-6,mask:glasses,back:[hip,l("M282 214C373 200 378 262 319 258",ink,18)],front:[lemonade,fist(319,258,-18)]});
const noodle=g("Noodles",{},
    l("M156 252Q182 151 231 242",sun,10),l("M163 259Q196 165 220 247",sun,9),
    l("M185 211L350 170",ink,7),l("M190 221L350 196",ink,7),e(189,252,100,17,navy),
    e(189,253,91,14,sun),rot("Egg",230,244,24,e(230,244,26,32,cream),dot(229,246,15,sun)),
    p("M89 252Q189 277 289 252Q285 323 189 323Q95 323 89 252Z",sky),
    l("M119 277Q186 294 257 277",blue,7),b(147,317,84,10,4,navy));
character("Evening",still,{r:4,look:1,up:7,mood:"oh",
    ...carry(noodle,[99,273,13],[323,189,-34],{pos:move(0,0,0,-10,51)})});
const nightcap=[p("M95 110C124 -8 326 4 342 160Q319 113 254 119Z",plum),p("M109 85C162 2 297 11 320 98Q253 67 247 104Z","#735AD4"),
    rot("Bobble",323,129,nod(2,25),dot(343,153,25,sun)),
    rot("Band",180,94,5,b(85,74,212,41,19,lilac)),
    dot(225,55,9,lilac),dot(197,38,5,lilac),dot(268,60,5,lilac)];
const moon=p("M170 186C59 222 130 376 231 322C267 305 271 272 267 246C218 287 147 255 170 186Z",sun);
character("Night",sit,{r:-6,dy:25,leaves:greenLeaf(143,78,-40,61),head:nightcap,mood:"sleep",
    ...carry(moon,[129,261,36],[255,280,-20],sway(190,259,-4,-6))});
const bell=rot("Ring",295,174,k([[0,8],[20,-14],[32,14],[45,-12],[58,9],[72,-6],[84,8],[168,8]]),
    b(281,139,28,71,14,"#C34127"),dot(295,316,23,red),
    p("M214 301C252 273 222 189 294 189C368 189 338 269 379 301Z",sun),
    b(215,292,161,22,11,"#F38B23"),l("M253 249Q254 226 270 217","#FFE89E",10));
character("Bell",still,{r:-7,dx:-23,mood:"grin",look:8,up:5,leaves:greenLeaf(179,87,11,97),back:[hip,l("M289 214Q355 158 291 156",ink,18)],
    front:[pop("Chime",295,174,[87,87],bell),fist(289,160,-33)]});
const cup=g("Trophy",{},l("M133 217C50 182 97 286 147 253",sun,14),l("M250 217C335 182 290 285 243 256",sun,14),b(180,260,27,56,8,"#EB802D"),
    p("M129 201H260Q260 286 195 286Q129 286 129 201Z",sun),b(145,304,100,24,6,sun),
    p("M173 224H198V262H185V236H173Z",cream),b(119,198,150,13,6,"#F89820"));
const celebrate=(x,y,r,c,t)=>g("Paper",{pos:k([[0,[x,y]],[t,[x+8,y-35]],[76,[x-12,y+54]],[110,[x,y+85]],[129,[x,y]],[168,[x,y]]]),r:k([[0,r],[103,r+180],[128,r],[168,r]]),opacity:k([[0,100],[59,100],[100,0],[125,0],[151,100],[168,100]])},b(-5,-14,10,28,2,c));
character("Champion",wide,{r:-5,mood:"laugh",...carry(cup,[104,247,34],[282,248,-32],{pos:move(0,0,6,-14,32)})},
    [celebrate(57,148,-38,red,15),celebrate(336,83,38,sky,10),celebrate(73,69,-22,sun,18),celebrate(366,168,20,green,19)]);
const basket=g("Empty",{},
    p("M98 242H301L282 318Q281 329 270 329H130Q120 329 118 318Z",sky),
    b(94,233,213,22,10,navy),l("M139 240Q195 157 264 240",sun,14),
    dot(139,240,6,cream),dot(264,240,6,cream),[141,171,201,231,261].map(x=>b(x,264,13,46,6,blue)));
character("Basket",step,{r:5,look:3,up:8,peek:-6,...carry(basket,[105,245,44],[293,251,-31],sway(211,277,1,5,44))});
const apple=g("Harvest",{},
    p("M188 226C57 185 131 370 189 330C245 368 323 184 188 226Z",red),
    l("M188 232Q190 214 179 201",ink,7),
    p("M188 223Q193 187 238 194Q234 225 188 223Z",pine),l("M142 258Q144 245 156 242",petal,7));
character("Fresh",skip,{r:5,mood:"joy",...carry(apple,[128,266,36],[257,265,-24],sway(183,266,-4,7))});
const sand=rot("Hourglass",307,289,nod(10,-10),
    p("M213 193H315Q315 243 270 260Q315 282 315 333H213Q213 281 257 260Q213 240 213 193Z","#A3CDFB"),
    p("M220 219H309Q299 239 264 256Q228 239 220 219Z",sun),
    p("M216 331Q232 302 264 296Q293 302 312 331Z",sun),
    g("Sand",{pos:k([[0,[0,0]],[36,[0,17]],[37,[0,0]],[71,[0,17]],[72,[0,0]],[168,[0,0]]])},dot(264,264,4,sun),dot(264,282,4,sun)),
    b(202,185,124,16,6,sky),b(202,321,124,16,6,sky));
character("Soon",still,{r:3,look:8,up:6,mood:"oh",back:[hip,l("M286 220Q367 237 303 293",ink,18)],front:[pop("Timer",276,252,[86,86],sand),fist(303,284,-29)]});
const calendar=g("Calendar",{},b(119,207,160,119,15,"#C9E6FA"),
    p("M119 242V220Q119 207 135 207H263Q279 207 279 223V242Z",red),
    b(150,196,13,29,6,ink),b(235,196,13,29,6,ink),
    dot(201,283,32,red),b(196,259,10,30,5,cream),dot(201,300,5,cream));
character("Calendar",together,{r:6,look:-4,up:5,mood:"oops",head:[l("M139 111L156 103",ink,6),l("M222 103L240 111",ink,6)],
    ...carry(calendar,[125,278,25],[274,264,-28],sway(208,290,-6,7))});
const search=rot("Investigate",110,249,nod(0,6,28),
    l("M143 182L102 275",navy,20),dot(161,141,57,sky),dot(161,141,45,"#BCF6E6"),e(161,139,28,38,cream),
    g("Spot it",{pos:move(0,0,6,-9,31)},e(152,146,18,24,ink)));
character("Scout",run,{r:-4,look:-7,up:3,peek:4,back:[hipR,l("M104 214Q54 262 110 249",ink,18)],
    front:[search,fist(110,249,24)]});
const chat=g("Typing",sway(71,273,-3,6),b(55,214,160,88,31,sky),p("M89 293L74 323Q120 317 127 294",sky),
    [0,1,2].map(i=>g("Dot",{pos:move(0,0,0,-13,19+i*11)},dot(101+i*34,260,9,cream))));
character("Assistant",still,{r:4,mood:"grin",peek:-6,head:[headphones,l("M298 184Q303 217 235 193",ink,7),b(217,183,35,17,8,ink)],
    back:[hipR,l("M117 215C22 197 18 276 71 273",ink,18)],front:[chat,fist(71,273,30)]});

// Inside the app, the props describe the task rather than replaying the tour.
const spark=(x,y,size,t,color=sun)=>pop("Twinkle",x,y,
    k([[0,[65,65]],[t,[128,128]],[t+22,[42,42]],[t+50,[100,100]],[168,[65,65]]]),
    at("Star",x,y,0,size,p("M0 -26Q4 -3 20 0Q3 4 0 26Q-4 4 -20 0Q-3 -4 0 -26Z",color)));
const badgeCheck=(x,y,size,color)=>pop("Check",x,y,
    k([[0,[100,100]],[17,[72,72]],[32,[114,114]],[46,[100,100]],[168,[100,100]]]),
    at("Tick",x,y,0,size,l("M-21 1L-5 16L23 -17",color,12)));
const phone=[b(104,196,187,122,21,navy),b(105,195,178,115,19,sky),b(117,206,154,92,12,cream)];
const tomato=[dot(194,253,32,red),p("M193 230Q169 236 160 218Q174 213 189 221L199 207L202 220Q218 207 229 222Q216 233 201 229L192 241Z",pine),
    l("M175 256Q174 246 182 242",petal,6)];
const viewfinder=g("Focus",{},
    [[131,219,1,1],[257,219,-1,1],[131,284,1,-1],[257,284,-1,-1]].map(([x,y,h,v])=>
        l(`M${x+h*12} ${y}H${x}V${y+v*12}`,plum,5)),
    g("Scan line",{pos:k([[0,[0,0]],[52,[0,63]],[92,[0,0]],[168,[0,0]]])},
        b(125,216,138,5,2.5,sun)));
character("Lens",together,{r:3,up:7,peek:4,look:-3,
    ...carry([phone,tomato,viewfinder],[111,258,26],[284,258,-22],{pos:move(0,0,0,-7,35)})},
    [spark(342,112,87,56,sky)]);

const scanBadge=(color,...marks)=>[b(122,210,141,104,23,cream),dot(192,262,42,color),marks.map(mark=>l(mark,cream,12))];
character("ScanMiss",together,{r:-6,look:-3,up:7,mood:"oops",
    head:[l("M139 111L156 103",ink,6),l("M222 103L240 111",ink,6)],
    ...carry(scanBadge(scarlet,"M176 246L208 278","M208 246L176 278"),[122,269,28],[263,269,-28],sway(192,262,0,-8))});
character("ScanMatch",skip,{r:4,mood:"laugh",
    ...carry(scanBadge(pine,"M170 261L186 277L215 246"),[122,269,28],[263,269,-28],{pos:move(0,0,0,-14,31)})},
    [spark(342,112,87,56,sun),spark(46,161,72,38,sun)]);

const salad=[e(196,268,109,52,navy),e(196,262,109,49,sky),e(196,258,97,39,cream),
    [0,1,2,3,4,5].map(i=>rot("Leaf",194,254,i*60,e(194,230,20,14,i%2?leaf:green))),
    e(193,254,33,27,"#FFE2AF"),e(193,250,33,28,cream),dot(195,249,16,sun),
    dot(141,240,15,red),dot(236,253,16,red),dot(160,276,12,scarlet),
    rot("Fork",283,215,nod(17,-10,31),b(279,194,9,88,4,plum),b(266,191,35,17,8,plum),
        [266,280,294].map(x=>b(x,171,7,29,3,plum)))];
character("Plate",step,{r:-4,look:1,up:6,mood:"grin",
    ...carry(salad,[105,267,28],[287,267,-28],{pos:move(0,0,0,-15,42)})},[spark(58,160,72,28),spark(78,120,45,36,red)]);

const cookbook=[p("M96 207L189 225L292 206V302L191 325L96 300Z",scarlet),
    p("M105 199L190 218V315L105 292Z",red),p("M190 218L282 197V293L190 315Z","#FFE4B9"),
    g("Pages",{a:[190,260],scale:k([[0,[100,100]],[24,[100,100]],[43,[17,100]],[62,[100,100]],[168,[100,100]]])},
        p("M190 218Q218 192 276 195V286Q220 284 190 315Z",cream),
        l("M208 233L255 222",plum,7),l("M208 249L246 241",lilac,6),l("M208 265L250 256",lilac,6)),
    p("M238 194L254 193V222L246 215L238 224Z",sun),
    at("Cover",148,251,12,85,dot(0,-3,31,cream),berry(0,0,0,83)),l("M125 279L166 289",cream,5)];
character("Deck",still,{r:4,look:-5,up:6,peek:10,...carry(cookbook,[106,265,33],[283,265,-34],sway(193,254,-2,5))});

const shield=[p("M194 192Q233 213 269 215C269 285 238 320 194 333C148 318 117 282 117 215Q157 211 194 192Z",plum),
    p("M194 202L194 322Q133 302 127 224Q161 220 194 202Z","#8554E4"),
    g("Latch",{pos:k([[0,[0,0]],[18,[0,-12]],[33,[0,0]],[168,[0,0]]])},
        l("M175 255V240C175 215 213 215 213 240V255",cream,10)),
    b(160,242,68,48,10,sun),dot(194,262,8,ink),b(190,262,8,16,3,ink)];
character("Privacy",still,{r:0,look:0,mood:"smile",...carry(shield,[129,253,33],[259,253,-33],{pos:move(0,0,0,-5,33)})},
    [spark(323,130,75,38),spark(349,99,40,44,plum)]);

const clipped=[b(128,203,136,126,15,navy),b(121,198,136,125,15,sky),b(132,209,114,103,8,cream),
    b(159,192,62,26,8,sun),b(171,201,38,6,3,"#E28122")];
character("Pulse",wide,{r:-4,mood:"joy",
    ...carry([clipped,dot(190,264,38,plum),badgeCheck(190,264,101,cream)],[126,261,27],[256,261,-27],{pos:move(0,5,0,-8,31)})},
    [spark(63,146,85,28,red),spark(323,85,98,42),spark(348,125,61,50,sky)]);
const rows=[0,1,2].map(i=>g("Entry",{pos:move(0,0,5,0,19+i*17)},
    dot(156,235+28*i,10,[red,sun,plum][i]),b(175,231+i*28,52-i*6,8,4,blue)));
character("List",together,{r:6,up:6,look:-4,peek:8,...carry([clipped,rows],[126,261,27],[256,261,-27],sway(195,240,-8,7))});

const label=[p("M108 225H239L298 267L239 311H108Q96 311 96 299V237Q96 225 108 225Z",sun),
    dot(262,267,12,cream),dot(262,267,6,scarlet),
    b(124,245,94,11,5,scarlet),[0,1,2].map(i=>g("Date slot",{pos:move(0,0,0,-7,23+i*11)},b(125+i*33,270,25,13,5,cream)))];
character("Label",step,{r:-5,mood:"oh",look:4,up:6,...carry(label,[103,271,17],[278,276,-18],sway(192,258,-6,8))});

const house=[b(131,242,130,80,10,sky),b(144,249,104,73,5,blue),
    p("M105 249L194 210L282 249Z",scarlet),l("M104 248L194 210L283 248",red,15),
    b(178,272,37,50,5,navy),dot(206,298,4,sun),
    [152,220].map((x,i)=>pop("Light",x+10,266,k([[0,[100,100]],[22+i*22,[65,65]],[35+i*22,[116,116]],[50+i*22,[100,100]],[168,[100,100]]]),b(x,257,20,20,4,sun)))];
character("Household",still,{r:2,mood:"grin",...carry(house,[137,278,23],[255,278,-23],{pos:move(0,0,0,-8,36)})});

const question=[b(49,190,123,105,38,plum),p("M115 284L152 316L150 279Z",plum),
    l("M89 225C87 197 141 196 132 225C129 237 110 233 110 249",cream,11),dot(110,269,7,sun)];
character("Guide",skip,{r:4,mood:"wink",look:6,back:[wave,l("M124 214C25 177 15 256 65 256",ink,18)],
    front:g("Ask",sway(65,256,-4,10),question,fist(65,256,31,93))});

const thoughts=[0,1,2].map(i=>g("Thought",{pos:move(0,0,0,-15,20+i*13)},
    dot(309+i*29,107-i*19,9+i*5,[sky,plum,sun][i])));
character("Thinking",together,{r:-5,look:8,up:-7,peek:-5,mood:"oh",back:[hip,l("M275 227C354 249 335 295 300 290",ink,18)],
    front:[l("M300 290Q255 291 214 205",ink,18),fist(214,205,-42,91)]},thoughts);

const gear=[rot("Turn",189,264,k([[0,0],[44,53],[84,45],[168,0]]),
    Array.from({length:8},(_,i)=>rot("Cog",189,264,45*i,b(177,196,24,32,5,plum))),dot(189,264,52,plum)),
    dot(189,264,33,lilac),dot(189,264,21,cream)];
character("Settings",together,{r:-3,look:0,up:7,...carry(gear,[133,264,30],[245,264,-30])});

// Keep the chosen accessory, but the profile pose presents a swinging ID pass.
const pass=[l("M126 205L183 265L257 204",plum,10),
    rot("Pass",183,246,nod(-7,19,28),b(119,239,129,74,10,navy),b(119,235,129,72,10,cream),
        b(166,229,34,16,5,plum),dot(149,263,11,sky),b(132,276,34,15,7,sky),
        b(181,261,54,8,4,red),b(181,279,38,7,3,sun))];
for (const [name,look] of [
    ["Ribbon",{head:bow,lashes:true,leaves:greenLeaf(171,89,-12,89)}],
    ["Cap",{head:cap,leaves:greenLeaf(220,78,24,86)}],
    ["Beats",{head:headphones}],
    ["Shades",{mask:glasses}],
]) {
    character("Badge"+name,still,{r:-3,mood:"grin",look:-5,peek:5,back:[salute,hipR],front:pass,...look});
}

// Each clock tells a different part of the day. Keep the dial legible at guide size.
function clock(hour,color) {
    return [dot(193,263,63,plum),dot(193,260,61,color),dot(193,260,51,cream),
        [0,90,180,270].map(a=>rot("Tick",193,260,a,dot(193,217,4,color))),
        rot("Hour",193,260,hour*30,l("M193 260V232",ink,10)),
        rot("Minute",193,260,k([[0,0],[55,180],[110,360],[168,360]]),l("M193 260V221",red,6)),
        dot(193,260,7,ink)];
}
const sunrise=at("Sun",305,99,0,85,rot("Rays",0,0,nod(0,28),
    Array.from({length:8},(_,i)=>rot("Ray",0,0,i*45,l("M0 -43V-55",sun,7)))),
    dot(0,0,31,sun),dot(-8,-8,10,"#FFDC6A"));
character("Alarm",still,{r:-4,look:4,up:7,...carry(clock(6,plum),[131,265,26],[255,265,-26],sway(193,260,-5,9))});
character("Rise",step,{r:4,look:8,up:-7,...carry(clock(8,sky),[131,265,26],[255,265,-26],{pos:move(0,0,0,-9,32)})},
    [g("Rise",{pos:move(27,0,6,-23,47)},sunrise)]);
character("Midday",skip,{r:-3,mood:"joy",head:cap,leaves:greenLeaf(220,78,24,86),
    ...carry(clock(12,red),[131,265,26],[255,265,-26],sway(193,260,5,-7))},[spark(334,120,100,33),spark(67,179,60,43,red)]);
character("Dusk",together,{r:3,look:-7,up:3,peek:5,head:scarf,
    ...carry(clock(6,sky),[131,265,26],[255,265,-26],{pos:move(0,0,-6,-10,42)})},
    [g("Setting sun",{pos:move(0,0,0,16,61)},dot(58,134,31,sun),b(17,140,86,10,5,red),b(36,159,51,8,4,scarlet))]);
character("Bedtime",sit,{r:-4,dy:17,mood:"sleep",head:nightcap,leaves:greenLeaf(143,78,-40,61),
    ...carry(clock(10,plum),[131,265,26],[255,265,-26],sway(193,260,-4,7))},
    [spark(56,140,80,50),spark(81,100,50,38,lilac)]);

// Dashboard. The top 70% extends above the bezel, even while the refresh control is visible.
// Keep the food between the face and the front lip so it settles inside the basket.
const catchBeats = [35, 63, 91, 119];
const impact = k([[0,[0,0]], ...catchBeats.flatMap(t=>[
    [t-5,[0,0]], [t+2,[0,13]], [t+9,[0,-4]], [t+18,[0,0]]
]), [168,[0,0]]]);
function falling(name,index,x,angle,...art) {
    const t=catchBeats[index], y=index===3?212:223;
    return g(name,{
        pos:k([[0,[200,-830]],[t-32,[200,-830],[.35,0,.7,.5]],
               [t-20,[200,-555],[.35,.22,.75,.57]],
               [t,[x,y+10]],[t+6,[x,y-5]],[t+13,[x,y]],[137+index*2,[x,y]],[162+index,[x,277]],[168,[x,277]]]),
        r:k([[0,angle-95],[t-32,angle-95],[t,angle+9],[t+9,angle],[168,angle]]),
        scale:k([[0,[0,0]],[t-32,[0,0]],[t-27,[128,128]],[t-7,[118,118]],[t,[85,85]],[t+7,[96,96]],[139+index*2,[96,96]],[163+index,[66,66]],[168,[66,66]]])
    },art);
}
const groceries=[
    falling("Apple",0,148,-16,
        p("M0 -19C-49 -42 -32 36 0 25C32 36 49 -42 0 -19Z",red),
        l("M0 -16L-3 -33",ink,5),p("M0 -22Q0 -45 26 -39Q22 -19 0 -22Z",green),
        l("M-18 -10L-20 -3",cream,5)),
    falling("Carrot",1,243,23,
        l("M0 -20L-13 -42L0 -20L1 -49L0 -20L17 -39",green,10),
        p("M-20 -18Q0 -33 20 -18L5 39Q0 54 -5 39Z","#FF812A"),
        l("M-14 -6L-4 -6",scarlet,4),l("M7 9L12 9",scarlet,4)),
    falling("Steak",2,182,-12,
        p("M-34 8C-33 -16 -4 -38 23 -25C47 -10 31 23 9 21C-12 20 -29 41 -34 8Z",scarlet),
        p("M-34 0C-33 -24 -4 -46 23 -33C47 -18 31 15 9 13C-12 12 -29 33 -34 0Z",petal),
        e(6,-11,21,16,red),dot(12,-12,8,cream),dot(12,-12,4,petal)),
    falling("Milk",3,218,8,
        b(-20,-26,40,62,4,sky),b(-17,-24,34,56,3,cream),
        p("M-20 -24L-10 -42H10L20 -24Z",blue),b(-12,-46,24,8,3,sky),
        b(-18,-11,36,28,2,blue),p("M0 -8C-23 17 23 17 0 -8Z",cream))
];
// Hold the launch axis vertical through the last drop. Ease the hands, body
// and gaze back to Basket's first pose as the groceries settle behind the lip.
const settle=(start,end)=>k([[0,end],[11,start],[133,start],[165,end],[168,end]]);
const catcher=torso({t:145,look:0,gaze:settle([0,-9],[3,8]),
    lean:{a:[200,263],r:settle(0,5)},
    ...carry(g("Shopping",{},groceries,basket),[105,245,44],[293,251,-31],
        {a:[211,277],pos:k(impact.keys.map(([t,[x,y]])=>[t,[211+x,277+y]])),r:settle(0,1)})});
scene("Catch",at("Dashboard",140,280,0,30,step,catcher));

// The same camera stays in Sprig's hands as the phone steadies.
const shutter=[b(127,202,37,20,7,red),b(168,196,57,28,9,plum),
    b(99,214,192,99,20,plum),b(99,225,192,51,7,lilac),
    b(246,232,22,13,4,cream),dot(195,261,54,cream),dot(195,261,45,navy)];
for (const locked of [false,true]) {
    const lensMotion=locked?{}:{pos:k([[0,[-9,0]],[44,[8,-6]],[112,[5,7]],[168,[-9,0]]])};
    const glass=g("Optical focus",lensMotion,dot(195,261,30,locked?pine:sky),
        locked?badgeCheck(195,261,69,cream):[dot(186,249,9,cream),dot(206,269,5,blue)]);
    character(locked?"Steady":"Aim",wide,{look:0,mood:locked?"grin":"smile",
        lean:locked?{r:0}:tilt(200,263,4),peek:locked?0:-6,
        ...carry([shutter,glass],[110,262,22],[282,262,-26],locked?{}:sway(195,260,-4,8))},
        locked?[spark(334,123,95,18),spark(355,88,46,29,sky)]:[]);
}
const bulb=[pop("Glow",193,249,k([[0,[100,100]],[36,[110,110]],[84,[98,98]],[168,[100,100]]]),
    dot(193,249,52,sun),dot(193,249,39,"#FFE98D"),
    l("M184 294L174 246L193 261L213 246L202 294",cream,9)),
    b(165,289,56,31,11,navy),b(165,295,56,7,3,blue),
    [-90,-60,60,90].map(a=>rot("Ray",193,249,a,l("M193 167V182",sun,10)))];
character("Brighten",wide,{r:-3,up:6,look:0,mood:"oh",
    ...carry(bulb,[142,271,24],[244,271,-25],{pos:move(0,0,0,-7,38)})},[spark(62,144,80,34)]);

const sweep=(distance)=>k([[0,[0,0]],[84,[distance,0]],[168,[0,0]]]);
const shelf=[b(99,203,191,107,16,navy),b(109,212,171,87,10,cream),
    berry(143,256,8,78),b(184,236,29,41,6,sky),b(189,228,19,10,3,navy),
    b(184,249,29,17,2,blue),dot(246,257,21,sun),e(252,234,11,5,pine),
    b(121,279,148,6,3,lilac),
    g("Shelf sweep",{pos:sweep(135)},b(122,210,9,90,4,plum),b(124,213,4,84,2,petal))];
character("ShelfScan",still,{up:6,look:-7,gaze:sweep(14),
    ...carry(shelf,[104,263,26],[285,263,-26])});
const tally=[clipped,[0,1,2].map(i=>g("Checked grocery",{pos:move(0,0,4,0,16+15*i)},
    badgeCheck(160,236+i*27,38,pine),b(182,232+i*27,45-i*5,8,4,lilac)))];
character("Tally",still,{r:4,look:-4,peek:7,up:6,
    ...carry(tally,[126,261,27],[256,261,-27],sway(190,264,-6,6))});
const barcode=[b(100,210,187,103,12,plum),b(110,219,167,83,7,cream),
    [7,3,9,4,4,8,3,7,4,8,3].map((w,i)=>b(130+i*12,229,w,62,1,ink)),
    g("Label reader",{pos:k([[0,[0,0]],[84,[0,57]],[168,[0,0]]])},b(119,228,149,7,3,red))];
character("StoreCheck",step,{r:-4,up:7,peek:-8,...carry(barcode,[105,267,28],[287,267,-28],sway(195,260,3,-5))});

const journal=[b(119,198,151,127,15,scarlet),b(119,192,151,125,15,red),
    b(138,202,121,104,9,cream),[220,249,278].map(y=>b(112,y,32,10,5,navy)),
    dot(199,254,40,blue),dot(199,254,32,cream),berry(199,255,8,72),
    rot("Bookmark",238,200,nod(0,-13,25),p("M226 198H250V241L238 230L226 241Z",sun))];
character("Diary",together,{r:4,mood:"wink",up:6,...carry(journal,[124,265,25],[262,265,-25],sway(194,262,-6,10))});
const favorites=[rot("Back recipe",195,299,nod(-14,-9,33),b(123,205,144,110,12,sky)),
    rot("Middle recipe",195,299,nod(14,10,33),b(123,205,144,110,12,sun)),
    b(122,212,146,109,12,plum),b(132,222,126,89,7,cream),
    pop("Favorite",195,266,k([[0,[100,100]],[24,[122,122]],[40,[95,95]],[57,[100,100]],[168,[100,100]]]),heart(195,265,0,49))];
character("Favorites",skip,{r:-3,mood:"joy",...carry(favorites,[126,268,22],[264,268,-22])},[spark(333,133,92,29)]);
const scale=[b(121,248,149,73,16,sky),b(140,259,111,48,12,cream),
    dot(195,293,7,navy),rot("Weight",195,293,k([[0,-33],[32,42],[51,12],[78,24],[168,-33]]),l("M195 293V269",red,7)),
    g("Weigh", {pos:move(0,0,0,9,32)},berry(173,221,-24,81),berry(217,219,21,90),b(106,234,178,15,7,navy))];
character("Portion",wide,{up:7,look:0,peek:6,...carry(scale,[126,279,24],[265,279,-25])});

// Kitchen questions. Lift the whole tray together, then let each bowl settle.
const servings=count=>Array.from({length:count},(_,i)=>at("Rice bowl",196+(i-(count-1)/2)*(count===3?68:99),count===3?282:277,0,count===3?73:100,
    g("Settle",{pos:move(0,0,0,-8,38+i*9)},
        dot(-18,-24,18,cream),dot(0,-31,21,cream),dot(19,-23,17,cream),
        l("M-9 -36L-4 -32",pine,5),l("M9 -29L15 -35",pine,5),
        p("M-44 -24H44Q39 14 0 14Q-39 14 -44 -24Z",[navy,scarlet,plum][i]),
        b(-45,-28,90,11,5,[sky,red,lilac][i]),b(-17,8,34,9,4,[sky,red,lilac][i]))));
for (const [i,name] of ["Solo","Servings","Feast"].entries()) {
character(name,wide,{r:-3,mood:["wink","grin","laugh"][i],up:5,look:0,
    ...carry([servings(i+1),b(76,294,239,15,7,sun),b(95,307,200,6,3,"#E67725")],
        [94,294,23],[299,294,-23],{pos:move(0,0,0,-16,32)})},[spark(335,146,77,32,sun)]);

}

const carrotHug=at("Carrot",199,260,-24,100,
    rot("Greens",78,0,nod(0,14,29),
        [-38,0,38].map((a,i)=>rot("Frond",78,0,a,b(68,-11,75,22,11,i===1?pine:green)))),
    p("M-108 -6Q-113 0 -108 6Q10 48 58 43C106 41 104 -44 58 -43Q10 -48 -108 -6Z","#FF8525"),
    p("M-108 -6Q10 -48 58 -43Q76 -42 82 -32Q55 -32 -108 -6Z",sun),
    l("M41 -36V-18","#DE5021",8),l("M10 31V14","#DE5021",8),l("M-23 -21V-9","#DE5021",7));
character("CarrotHug",together,{r:4,mood:"joy",
    ...carry(carrotHug,[127,287,17],[262,247,-35],sway(197,261,0,7,40))},
    [rot("Heart flutter",64,134,nod(-12,-14),heart(64,134,0,36))]);

const batter=[e(196,260,95,30,plum),e(196,259,84,22,cream),e(196,264,71,15,sun),
    rot("Whisk",284,178,k([[0,39],[25,54],[53,31],[83,53],[109,34],[137,48],[168,39]]),
        b(275,139,18,99,9,red),b(273,222,22,14,6,scarlet),
        l("M284 236C218 308 350 308 284 236V290",ink,7)),
    p("M101 259Q196 293 291 259Q280 326 196 326Q112 326 101 259Z",plum),
    l("M141 288Q164 303 190 303",lilac,10)];
character("Whisk",step,{r:-3,look:5,up:7,mood:"wink",dy:11,head:toque,leaves:greenLeaf(211,87,15,86),
    ...carry(batter,[114,274,26],[284,178,-26],sway(196,275,3,-6,41))},
    [spark(343,103,76,45,sun),spark(365,146,46,56,red)]);

// Keep the hands attached to the produce through each squeeze.
const tomatoHug=[e(196,266,81,58,scarlet),e(186,258,71,54,red),
    l("M142 251Q147 238 161 235",petal,9),
    rot("Tomato top",195,215,nod(-5,12,27),
        p("M195 215Q175 190 148 211L178 221L154 235L195 227L231 237L216 218L245 210Q220 197 195 215Z",pine))];
character("TomatoHug",together,{r:-4,mood:"wink",
    ...carry(tomatoHug,[131,274,27],[258,274,-28],{pos:move(0,0,0,-9,26)})},
    [spark(340,153,80,24,sun)]);
const broccoli=at("Broccoli",191,262,16,100,
    p("M-21 61L-26 0L-61 -21L-55 -39L-8 -17L0 -50L13 -51L16 -16L56 -41L62 -25L23 4L19 61Z",leaf),
    rot("Florets",0,0,nod(0,8,27),dot(-50,-30,34,pine),dot(50,-30,34,pine),dot(0,-48,46,pine),
        dot(-45,-43,24,edge),dot(43,-43,25,edge),dot(0,-60,31,green),dot(-9,-69,8,leaf)));
character("BroccoliHug",still,{r:5,mood:"laugh",
    ...carry(broccoli,[146,287,30],[224,288,-26],sway(192,270,-4,11,30))},
    [rot("Love greens",62,137,nod(-9,12),heart(62,137,0,37))]);

// A shared grip rig keeps the wrists attached to each custom prop.
function present(name,feet,pose,prop,width=76,y=266,motion=sway(195,y,-3,7),extras=[]) {
    character(name,feet,{up:5,...pose,...carry(prop,[195-width,y,24],[195+width,y,-24],motion)},extras);
}
const lift=(height,t=35)=>({pos:move(0,0,0,-height,t)});
const plusSign=(x,y,color)=>[l(`M${x-17} ${y}h34`,color,10),l(`M${x} ${y-17}v34`,color,10)];
const glints=[spark(340,116,87,29),spark(55,151,66,44,sky)];
const spinach=(x,y,r,s)=>at("Spinach",x,y,r,s,
    rot("Rustle",0,0,nod(0,9),p("M0 0C-83 -39 -29 -97 0 -91C34 -99 74 -40 0 0Z",green),
        l("M0 8V-57",pine,7),l("M0 -27L-17 -44",pine,6)));

// Tour and kitchen reactions
present("Berries",skip,{mood:"grin",r:4},[
    berry(146,245,-21,104),berry(199,246,8,92),berry(249,248,24,95),
    b(113,257,164,57,15,sky),b(106,251,178,16,8,navy),
    [144,169,194,219,244].map(x=>b(x,275,10,25,5,blue))],83,274,lift(12),glints);
present("Goal",wide,{mood:"joy"},[dot(195,260,67,scarlet),dot(195,260,50,cream),dot(195,260,33,red),
    dot(195,260,15,cream),g("Bullseye",{pos:move(0,0,22,-22)},l("M195 260L266 189",navy,9),
    p("M241 215V190L268 165V189L291 190L267 214Z",sky))],62);
present("Avoid",together,{r:-5,look:-5},[clipped,tomato,rot("Exclude",194,253,nod(-6,10),l("M154 286L233 220",plum,12))],67);
const pot=[l("M102 260H288",ink,13),b(118,238,154,80,21,red),b(129,249,132,12,6,petal)];
const lid=[b(178,204,34,23,10,ink),b(114,222,162,17,8,scarlet)];
present("Equip",step,{mood:"wink"},[pot,g("Lid",lift(17),lid),badgeCheck(195,286,68,cream)],91,260);
present("Stow",still,{look:-7},[rot("Spatula",162,275,nod(-18,12),b(155,219,14,80,7,ink),b(140,186,44,63,10,sun)),
    rot("Spoon",227,276,nod(19,-14),b(221,210,12,80,6,scarlet),e(227,210,21,30,red)),
    b(132,248,126,76,16,plum),b(125,242,140,20,9,lilac)],63,278,lift(6));
present("Half",step,{r:3},[dot(195,260,65,navy),dot(195,260,53,cream),
    rot("Half portion",195,260,nod(0,-18),p("M195 207A53 53 0 0 1 195 313Z",green))],62);
present("One",skip,{mood:"wink"},[spinach(195,301,0,111),b(155,287,80,21,8,sun)],41,280,lift(8));
present("Finished",wide,{mood:"laugh"},[e(195,263,89,60,sky),e(195,258,83,56,cream),
    e(195,258,62,40,blue),badgeCheck(195,258,87,navy)],85,269,lift(10),glints);
present("Keep",still,{r:-3},[b(117,221,156,99,20,blue),spinach(197,302,-29,83),spinach(193,302,27,85),
    b(108,212,174,22,10,navy),heart(195,266,0,31)],76);
present("Compost",together,{mood:"oops"},[g("Drop",lift(32),spinach(195,271,34,65)),
    p("M122 244H268L254 321H136Z",pine),b(115,232,160,19,9,edge),
    greenLeaf(195,304,0,49)],67,270);

// Inventory, shopping and recipe discovery
present("Repair",together,{mood:"oops"},[b(122,224,146,89,13,red),b(111,216,168,38,12,scarlet),
    l("M162 216V200H228V216",ink,11),rot("Aid",195,263,nod(0,12),plusSign(195,263,cream))],73);
present("Find",still,{look:8,mood:"oh"},[b(103,227,184,72,32,plum),b(114,237,162,52,24,cream),
    g("Search", {pos:sweep(67)},dot(159,256,17,navy),dot(159,256,10,blue),l("M171 268L184 281",navy,9))],90);
const crate=[b(105,230,180,86,13,"#CF6827"),[234,276].map(y=>b(101,y,188,31,7,sun))];
present("FirstItem",step,{mood:"grin"},[crate,dot(195,270,34,pine),plusSign(195,270,cream)],88,268,lift(10));
present("Seedling",together,{look:-6},[greenLeaf(194,259,0,86),p("M135 260H255L241 320H149Z",scarlet),
    b(126,249,138,26,9,red)],61,273,lift(5));
present("NoRush",still,{mood:"sleep"},[b(137,201,116,16,8,plum),b(137,305,116,16,8,plum),
    p("M146 217H244Q244 248 201 261Q244 271 244 305H146Q146 271 189 261Q146 248 146 217Z",blue),
    p("M161 305L195 276L229 305Z",sun),dot(195,262,5,sun)],48,240);
present("AllClear",skip,{mood:"joy"},[rot("Seal",195,261,nod(-5,16),
    Array.from({length:10},(_,i)=>rot("Petal",195,261,i*36,dot(195,210,19,edge)))),
    dot(195,261,53,pine),badgeCheck(195,261,113,cream)],65,265,lift(10),glints);
present("Market",wide,{mood:"grin"},[l("M164 238V221C164 184 226 184 226 221V238",ink,9),
    b(121,224,148,99,9,sun),b(133,224,13,99,5,"#EE9141"),greenLeaf(198,302,0,70)],71);
present("Hungry",together,{mood:"oh"},[e(195,278,96,37,navy),e(195,271,96,36,blue),e(195,269,71,25,cream),
    g("Waiting",lift(14),[167,195,223].map(x=>dot(x,253,8,plum)))],89,275);
present("Remix",step,{mood:"wink"},[b(112,213,166,104,26,plum),
    [0,180].map(angle=>rot("Swap",195,265,angle,g("Slide",{pos:move(0,0,10,0)},
        l("M148 246H230L215 231",cream,10),l("M230 246L215 261",cream,10))))],80);
present("Simmer",still,{mood:"grin"},[pot,g("Rattle",sway(195,230,0,13),lid),
    [158,195,232].map((x,i)=>g("Steam",lift(8,23+12*i),l(`M${x} 224q-10 -10 0 -24`,cream,7)))],90,262,lift(5));

// Photo selection, analysis and review
const snapshot=[b(122,197,146,125,9,navy),b(129,204,132,110,5,cream),b(138,213,114,79,4,blue)];
present("Gallery",skip,{r:4},[rot("Photo stack",195,269,nod(-15,-10),b(119,209,141,107,7,red)),
    snapshot,dot(219,235,13,sun),p("M138 292V274L170 240L206 276L230 255L252 277V292Z",pine)],72);
present("Frame",wide,{look:0},[tomato,rot("Focus",195,265,nod(0,5),
    [0,90,180,270].map(a=>rot("Corner",195,265,a,l("M132 250V202H171",plum,13))))],62,249,lift(2));
present("Retry",together,{mood:"oops"},[shutter,dot(195,261,47,scarlet),
    rot("Retry",195,261,nod(0,-60),l("M218 249A26 26 0 1 0 219 274",cream,9),l("M219 231V251H201",cream,9))],90);
present("Uncertain",still,{mood:"oh",look:-6},[snapshot,l("M174 241C174 210 227 216 214 242Q195 252 195 261",plum,11),dot(195,279,6,plum)],72);
present("Stocked",step,{mood:"grin"},[crate,berry(149,228,-12,75),spinach(230,256,25,76),
    b(102,250,186,58,9,sun),dot(195,273,36,pine),badgeCheck(195,273,81,cream)],88,271,lift(6));
present("EmptyScan",wide,{mood:"joy"},[b(104,207,182,109,11,pine),b(116,217,158,87,8,cream),
    b(120,258,150,8,4,edge),spark(158,237,65,25),spark(222,283,72,49,sky)],88,262,lift(9),glints);
present("Enlarge",step,{look:7},[snapshot,berry(195,255,0,94),g("Zoom",{pos:sweep(28)},
    dot(219,271,33,plum),plusSign(219,271,cream))],72);
present("Gather",skip,{mood:"laugh"},[g("Collect",lift(23),berry(152,247,-17,82),dot(221,243,26,sun)),
    p("M97 250H293L269 320H121Z",plum),b(94,243,202,18,8,lilac),
    [142,168,194,220,246].map(x=>b(x,269,10,35,5,lilac))],90,262);
present("ReadPhoto",still,{gaze:sweep(9),look:-5},[phone,viewfinder,berry(166,254,0,76),dot(226,256,21,sun)],89);

// Chat, guide and assistant access
character("Hello",skip,{r:4,mood:"grin",back:[wave,hip],head:headphones},glints);
present("Example",step,{mood:"wink"},[b(110,210,170,95,34,plum),p("M147 291L138 329L191 302Z",plum),
    [163,195,227].map((x,i)=>g("Egg",lift(8,25+i*12),e(x,259,14,20,cream)))],82);
present("Send",still,{look:6},[rot("Plane",195,261,nod(-4,9),
    p("M100 249L291 201L239 318L181 281L161 314L151 269Z",sky),
    p("M151 269L291 201L181 281L161 314Z",blue))],74,252);
present("Connect",together,{r:-4},[b(119,214,152,94,21,navy),
    [0,180].map(a=>rot("Link",195,261,a,g("Join",{pos:move(0,0,-14,0)},
        l("M182 237H160A24 24 0 0 0 160 285H182",cream,11)))),
    l("M165 261H225",sun,11)],74);
present("OpenShelf",wide,{look:6},[b(130,199,130,127,13,sky),b(141,210,108,103,7,cream),
    tomato,b(144,288,100,6,3,blue),g("Door",{a:[133,257],scale:k([[0,[100,100]],[44,[32,100]],[99,[100,100]],[168,[100,100]]])},
        b(105,199,40,127,9,navy),b(112,230,9,43,4,blue))],68);
present("Menu",step,{mood:"grin"},[b(122,204,146,117,10,plum),b(132,213,126,99,6,cream),
    berry(163,257,8,74),[233,253,273].map((y,i)=>g("Course",{pos:move(0,0,8,0,20+i*15)},b(196,y,39,8,4,plum)))],70);
present("Cutlery",still,{mood:"joy"},[rot("Fork",156,268,nod(-9,15),b(149,229,14,84,7,plum),
    b(132,225,48,21,9,plum),[132,151,170].map(x=>b(x,192,10,40,5,plum))),
    rot("Spoon",234,268,nod(9,-15),b(227,230,14,83,7,sky),e(234,219,25,32,sky))],39,269,lift(4));
present("Reviewed",skip,{mood:"joy"},[b(115,208,160,107,16,plum),b(129,219,132,85,8,cream),
    heart(165,262,-12,34),badgeCheck(226,262,78,pine)],78,264,lift(10),glints);
