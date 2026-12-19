const svgpath = require("svgpath");
const fs = require("node:fs");
const path = require("node:path");
const app=path.resolve(__dirname,"../../ios/Fridgely");
const end=168;
const clean=n=>Math.round(n*1000)/1000;
const arr=(v)=> Array.isArray(v) ? v : [v];
const val=k=>({a:0,k});
const rgb=s=>[...s.slice(1).match(/../g).map(v=>clean(parseInt(v,16)/255)),1];
const track=k=>({keys:k});
const first=v=>v?.keys instanceof Array?v.keys[0][1]:v;
function prop(v){
    if(!Array.isArray(v?.keys))return val(v);
    const n=v.keys.length-1;
    return {a:1,k:v.keys.map(([t,x,curve],i)=>{
        const [ox,oy,ix,iy]=curve??[.36,0,.26,1];
        return i===n?{t,s:arr(x)}:{t,s:arr(x),e:arr(v.keys[i+1][1]),o:{x:[ox],y:[oy]},i:{x:[ix],y:[iy]}};
    })};
}
function bezier(d){
    const path=svgpath(d).abs().unshort().unarc();
    if(path.err)throw Error(d+path.err);
    const v=[],o=[],i=[];
    let c=false;
    function add(x,y,ix=0,iy=0){
        v.push([clean(x),clean(y)]); o.push([0,0]); i.push([clean(ix),clean(iy)]);
    }
    for(const [op,a,b,q,r,u,w] of path.segments){
        const [x,y]=v.at(-1)??[0,0];
        switch(op){
            case "M": if(v.length)throw Error("Compound path: "+d);
            case "L":add(a,b);break;
            case "V":add(x,a);break;
            case "H":add(a,y);break;
            case "Q":o[o.length-1]=[clean(2*(a-x)/3),clean(2*(b-y)/3)]; add(q,r,2*(a-q)/3,2*(b-r)/3);break;
            case "C":o[o.length-1]=[clean(a-x),clean(b-y)];add(u,w,q-u,r-w);break;
            case "Z":c=true;break;
            default:throw Error(op);
        }
    }
    if(c && v[0].join()==v.at(-1).join()){v.pop();o.pop();i[0]=i.pop()}
    return {v,o,i,c};
}
const p=(d,f)=>({d,f});
const l=(d,s,w)=>({d,s,w});
const e=(x,y,rx,ry,f)=>({x,y,rx,ry,f});
const dot=(x,y,r,f)=>e(x,y,r,r,f);
const b=(x,y,width,height,r,f)=>({x,y,width,height,r,f});
const g=(name,opts,...kids)=>({name,opts,kids:kids.flat(Infinity).filter(Boolean)});
const rot=(name,x,y,r,...a)=>g(name,{a:[x,y],r},a);
const at=(name,x,y,r,scale,...a)=>g(name,{pos:[x,y],r,scale:[scale,scale]},a);
const pop=(name,x,y,scale,...a)=>g(name,{a:[x,y],scale},a);
function trans({a=[0,0],pos=a,r=0,scale=[100,100],opacity=100}){
    return {ty:"tr",nm:"Transform",a:val(a),p:prop(pos),r:prop(r),s:prop(scale),o:prop(opacity),sk:val(0),sa:val(0)};
}
function json(n) {
    if(n.kids)return {ty:"gr",nm:n.name,it:[...n.kids.map(json).reverse(),trans(n.opts)]};
    const shape=n.d ? {ty:"sh",ks:val(bezier(n.d))}: n.width?
        {ty:"rc",s:val([n.width,n.height]),p:val([n.x+n.width/2,n.y+n.height/2]),r:val(n.r),d:1} :
        {ty:"el",p:val([n.x,n.y]),s:val([2*n.rx,2*n.ry]),d:1};
    const style=n.s ? {ty:"st",nm:"Line",c:val(rgb(n.s)),w:val(n.w),lc:2,lj:2,ml:4,o:val(100)}:
        {ty:"fl",nm:"Color",c:val(rgb(n.f)),o:val(100),r:1};
    return {ty:"gr",nm:n.s?"Stroke":"Cutout",it:[{...shape,nm:"Path"},style,trans({})]};
}
function svg(n,level=1){
    const sp="  ".repeat(level);
    if(n.kids){
        const {a=[0,0],pos=a,r=0,scale=[100,100],opacity=100}=n.opts;
        const t=[...(first(pos).some(Boolean)?[`translate(${first(pos).join(" ")})`]:[]),
             ...(first(r)?[`rotate(${first(r)})`]:[]),
             ...(first(scale).some(c=>c!==100)?[`scale(${first(scale).map(c=>clean(c/100)).join(" ")})`]:[]),
             ...(a.some(Boolean)?[`translate(${-a[0]} ${-a[1]})`]:[])].join(" ");
        return `${sp}<g${t?` transform="${t}"`:""}${first(opacity)!==100?` opacity="${first(opacity)/100}"`:""}>\n${n.kids.map(c=>svg(c,level+1)).join("\n")}\n${sp}</g>`;
    }
    const paint=n.s?`fill="none" stroke="${n.s}" stroke-width="${n.w}"`:`fill="${n.f}"`;
    const shape=n.d?`path d="${n.d}"`:n.width?`rect x="${n.x}" y="${n.y}" width="${n.width}" height="${n.height}" rx="${n.r}"`:`ellipse cx="${n.x}" cy="${n.y}" rx="${n.rx}" ry="${n.ry}"`;
    return `${sp}<${shape} ${paint}/>`;
}
function emit(file, text) {
    if (process.argv.includes("--check")) {
        if (fs.readFileSync(file, "utf8") !== text) throw Error(`Stale asset: ${file}`);
    } else {
        fs.mkdirSync(path.dirname(file), {recursive:true});
        fs.writeFileSync(file, text);
    }
}

// One drawing, two exports: the vector still is always frame zero of the clip.
function scene(name,...kids){
    const group=g(name,{},kids);
    const still=`<svg xmlns="http://www.w3.org/2000/svg" width="400" height="400" viewBox="0 0 400 400" stroke-linecap="round" stroke-linejoin="round">\n${svg(group)}\n</svg>\n`;
    const clip={v:"5.12.2",fr:60,w:400,h:400,ip:0,op:end,nm:`Fridgely / ${name}`,ddd:0,assets:[],layers:group.kids.slice().reverse().map((child,j)=>{
        const {ty,sk,sa,nm,...ks}=trans({});
        return {ty:4,ind:j+1,nm:child.name||"Accent",ddd:0,ks,ao:0,ip:0,op:end,st:0,sr:1,bm:0,shapes:[json(child)]};
    })};
    const id = "Fridge" + name;
    const catalog = path.join(app,"Assets.xcassets/Mascots",id+".imageset");
    emit(path.join(app,"Animations",id+".json"), JSON.stringify(clip)+"\n");
    emit(path.join(catalog,id+".svg"), still);
    emit(path.join(catalog,"Contents.json"), `{
  "images": [{ "filename": "${id}.svg", "idiom": "universal" }],
  "info": { "author": "xcode", "version": 1 },
  "properties": { "preserves-vector-representation": true, "template-rendering-intent": "original" }
}
`);
}
module.exports={l,p,g,e,b,dot,rot,at,pop,scene,track};
