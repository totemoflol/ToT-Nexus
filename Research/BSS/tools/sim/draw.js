// node draw.js out.png screen.json [more.json ...] [--crop x,y,w,h] [--scale 2] [--cols n]
// Draws what run.py --pictures wrote. Needs Playwright. FONTS = a folder with montserrat-latin-500 / 700 /
// 900-normal.woff2 (npm: @fontsource/montserrat); without it a plain font is used and texts are a bit wider or narrower.
const fs=require('fs'),{chromium}=require('playwright');const path=require('path');
const args=process.argv.slice(2);const out=args.shift();const names=[];let crop=null,scale=1,cols=1,label=true;
while(args.length){const a=args.shift();if(a=='--crop')crop=args.shift().split(',').map(Number);else if(a=='--scale')scale=+args.shift();else if(a=='--cols')cols=+args.shift();else if(a=='--nolabel')label=false;else names.push(a)}
const rgba=(c,t)=>`rgba(${c.join(',')},${Math.max(0,Math.min(1,1-t)).toFixed(4)})`;
const esc=s=>s.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
const lerp=(a,b,t)=>a+(b-a)*t;
function at(list,t){if(t<=list[0][0])return list[0][1];for(let i=1;i<list.length;i++){if(t<=list[i][0]){const[a,b]=[list[i-1],list[i]];const u=(t-a[0])/((b[0]-a[0])||1);return Array.isArray(a[1])?a[1].map((v,k)=>lerp(v,b[1][k],u)):lerp(a[1],b[1],u)}}return list[list.length-1][1]}
function css(g,base,bt){const ts=[...new Set([...g.c.map(k=>k[0]),...g.t.map(k=>k[0])])].sort((a,b)=>a-b);const r=((g.rot%360)+360)%360*Math.PI/180;const sh=g.ox*Math.cos(r)+g.oy*Math.sin(r);
const stops=ts.map(t=>{const c=at(g.c,t).map((v,i)=>Math.round(v*base[i]/255));return `${rgba(c,1-(1-bt)*(1-at(g.t,t)))} ${((t+sh)*100).toFixed(2)}%`});return `linear-gradient(${(g.rot+90).toFixed(2)}deg,${stops.join(',')})`}
const W={GothamMedium:500,Gotham:500,GothamBold:700,GothamSemibold:700,GothamBlack:900};
const BADGE=fs.readFileSync(path.join(__dirname,'../../../../Assets/ToT.png')).toString('base64');
function R(o){let s=`position:absolute;left:${o.x.toFixed(2)}px;top:${o.y.toFixed(2)}px;width:${o.w.toFixed(2)}px;height:${o.h.toFixed(2)}px;z-index:${o.z};`,inner='',deco='';
if(o.rot)s+=`transform:rotate(${o.rot}deg);`;
const rad=o.corner?Math.min(o.corner,Math.min(o.w,o.h)/2):0;
const isImg=!!o.img;
let bgs='';if(o.bt<1)bgs=o.grad?`background:${css(o.grad,o.bg,o.bt)};`:`background:${rgba(o.bg,o.bt)};`;
deco+=`<div style="position:absolute;inset:0;border-radius:${rad}px;${bgs}"></div>`;
if(isImg){const id=(o.img.match(/\d+/)||['0'])[0];const c=rgba(o.ic,o.it);let b;
if(o.img.includes('ToTHub/badge')){deco+=`<img src="data:image/png;base64,${BADGE}" style="position:absolute;inset:0;width:100%;height:100%;opacity:${1-o.it}">`;b=''}else if(id=='6014261993'){deco+=`<div style="position:absolute;inset:24px;border-radius:14px;box-shadow:0 0 24px 10px ${c}"></div>`;b=''}
else if(id=='8992230677')b=`radial-gradient(closest-side,${c},${rgba(o.ic,1)})`;
else if(id=='5587865193')b=`linear-gradient(90deg,${rgba(o.ic,1)},${c} 50%,${rgba(o.ic,1)})`;
else if(id=='241876428')b=`radial-gradient(closest-side,${c},${rgba(o.ic,1)})`;
else b=`radial-gradient(circle at 35% 30%,${rgba([255,225,120],o.it)},transparent 42%),radial-gradient(circle at 60% 60%,${rgba([240,170,40],o.it)},${rgba([90,60,20],o.it)} 60%,transparent 62%)`;
if(b){let m='';if(o.grad&&o.bt>=1){m=`-webkit-mask-image:${css({...o.grad,c:[[0,[0,0,0]],[1,[0,0,0]]]},[255,255,255],0)};`}deco+=`<div style="position:absolute;inset:0;border-radius:${rad}px;background:${b};${m}"></div>`}}
for(const k of o.strokes||[]){if(!k.border)continue;if(k.t>=1)continue;const b=k.grad?css(k.grad,k.c,k.t):rgba(k.c,k.t);
deco+=`<div style="position:absolute;inset:${-k.th}px;border-radius:${rad+k.th}px;padding:${k.th}px;background:${b};-webkit-mask:linear-gradient(#000 0 0) content-box,linear-gradient(#000 0 0);-webkit-mask-composite:xor;mask-composite:exclude;pointer-events:none"></div>`}
let txt='';if(o.text!==undefined&&o.tt<1){const fam=W[o.font]?'Mont':(o.font=='Ubuntu'?'Ubuntu,monospace':'monospace');let body=o.rich?o.text.replace(/<font color="([^"]+)">/g,'<span style="color:$1">').replace(/<\/font>/g,'</span>'):esc(o.text);
const ha={Left:'flex-start',Right:'flex-end',Center:'center'}[o.xa],va={Top:'flex-start',Bottom:'flex-end',Center:'center'}[o.ya];const col=o.grad&&o.bt>=1&&!isImg?`background:${css(o.grad,o.tc,o.tt)};-webkit-background-clip:text;color:transparent;`:`color:${rgba(o.tc,o.tt)};`;
const tr=o.trunc&&!o.wrap?'overflow:hidden;text-overflow:ellipsis;min-width:0;':'';const p=o.pad;const st=(o.strokes||[]).find(k=>!k.border&&k.t<1);
txt=`<div style="position:absolute;left:${p[0]}px;right:${p[1]}px;top:${p[2]}px;bottom:${p[3]}px;display:flex;justify-content:${ha};align-items:${va};${o.wrap||o.trunc?'overflow:hidden;':''}"><div style="font:${W[o.font]||500} ${o.em.toFixed(3)}px ${fam},sans-serif;line-height:${o.ts}px;white-space:${o.wrap?'pre-wrap':'pre'};text-align:${o.xa.toLowerCase()};${tr}${col}${st?`-webkit-text-stroke:${st.th*2}px ${rgba(st.c,st.t)};paint-order:stroke fill;`:''}">${body}</div></div>`}
let bar='';if(o.bar&&o.bar.t<1)bar=`<div style="position:absolute;right:0;top:${o.bar.y}px;width:${o.bar.w}px;height:${o.bar.h}px;background:${rgba(o.bar.c,o.bar.t)};border-radius:${o.bar.w/2}px;z-index:9999"></div>`;
const kids=o.ch.map(R).join('');
return `<div style="${s}">${deco}${txt}<div style="position:absolute;inset:0;${o.clip?'overflow:hidden;':''}">${kids}${bar}</div></div>`}
(async()=>{const b=await chromium.launch();const ff=(process.env.FONTS?[500,700,900]:[]).map(w=>`@font-face{font-family:Mont;font-weight:${w};src:url(data:font/woff2;base64,${fs.readFileSync(path.join(process.env.FONTS,`montserrat-latin-${w}-normal.woff2`)).toString('base64')})}`).join('');
const cells=names.map(n=>{const S=JSON.parse(fs.readFileSync(n));const c=crop||[0,0,S.w,S.h];return [path.basename(n,'.json'),S,c]});
const cw=Math.max(...cells.map(c=>c[2][2])),chs=cells.map(c=>c[2][3]);
const page=await b.newPage({viewport:{width:cw*cols+10*(cols-1),height:900},deviceScaleFactor:scale});
await page.setContent(`<style>${ff}body{margin:0;background:#222;display:flex;flex-wrap:wrap;gap:10px}</style>`+cells.map(([n,S,c])=>`<div style="position:relative;width:${c[2]}px;height:${c[3]}px;overflow:hidden"><div style="position:absolute;left:${-c[0]}px;top:${-c[1]}px;width:${S.w}px;height:${S.h}px;background:linear-gradient(#8fc3e8 0,#a9d3a0 42%,#5f9a4c 43%,#4d8440);z-index:0">${S.ch.map(R).join('')}</div>${label?`<b style="position:absolute;right:4px;top:2px;font:11px sans-serif;color:#fff;background:#0008;padding:1px 4px;z-index:99">${n}</b>`:''}</div>`).join(''));
await page.waitForTimeout(300);await page.screenshot({path:out,fullPage:true});await b.close()})()
