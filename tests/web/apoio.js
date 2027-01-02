// Apoio: servidor, navegador com medidor e gravador de som, e toques no jogo.
const {chromium}=require('playwright'),http=require('http'),fs=require('fs'),path=require('path');
const T={'.html':'text/html','.js':'text/javascript','.wasm':'application/wasm','.mp3':'audio/mpeg','.webp':'image/webp','.woff2':'font/woff2','.png':'image/png'};
exports.servir=(dir,falhas={})=>new Promise(ok=>{const s=http.createServer((q,r)=>{const n=decodeURIComponent(q.url.split('?')[0]);const f=path.join(dir,n==='/'?'index.html':n);
 if(falhas[path.basename(f)]>0){falhas[path.basename(f)]--;r.writeHead(503);return r.end()}
 fs.readFile(f,(e,d)=>{if(e){r.writeHead(404);return r.end()}r.writeHead(200,{'content-type':T[path.extname(f)]||'application/octet-stream','content-length':d.length});r.end(d)})});s.listen(0,'127.0.0.1',()=>ok({s,url:`http://127.0.0.1:${s.address().port}/`}))});
const medidor=()=>{ // roda antes da página
 const W=window.__som={ctxs:[],pcm:[]};const N=window.AudioContext;window.AudioContext=class extends N{constructor(...a){super(...a);this.quem=a.length?'efeitos':'musica';(W.todos=W.todos||[]).push(this)}};const C=AudioNode.prototype.connect;
 const mod=URL.createObjectURL(new Blob([`registerProcessor('grava',class extends AudioWorkletProcessor{constructor(){super();this.b=[];}process(i){const a=i[0][0],b=i[0][1]||a;const o=new Float32Array(128);if(a)for(let k=0;k<128;k++)o[k]=(a[k]+b[k])/2;this.b.push(o);if(this.b.length==64){this.port.postMessage([currentTime,this.b]);this.b=[]}return true}})`],{type:'text/javascript'}));
 AudioNode.prototype.connect=function(d,...r){if(d instanceof AudioDestinationNode){const c=this.context;let e=W.ctxs.find(x=>x.c===c);
  if(!e){e={c,a:c.createAnalyser(),n:c.quem,sr:c.sampleRate};e.a.fftSize=8192;W.ctxs.push(e);
   c.audioWorklet.addModule(mod).then(()=>{const g=new AudioWorkletNode(c,'grava');C.call(e.a,g);C.call(g,c.destination);g.port.onmessage=m=>{const t=performance.now();const s=new Int16Array(64*128);let i=0;for(const b of m.data[1])for(const v of b)s[i++]=Math.max(-1,Math.min(1,v))*32767;W.pcm.push({n:e.n,ct:m.data[0],t,s})}})}
  C.call(this,e.a)}return C.call(this,d,...r)};
 W.nivel=()=>W.ctxs.map(e=>{const b=new Float32Array(8192);e.a.getFloatTimeDomainData(b);let s=0;for(const v of b)s+=v*v;return {quem:e.c.quem,estado:e.c.state,t:+e.c.currentTime.toFixed(2),db:e.c.state!=='running'?-120:+(10*Math.log10(s/8192+1e-12)).toFixed(1)}});
};
exports.abrir=async(url,o={})=>{const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader',...(o.args||[])]});
 const c=await b.newContext({viewport:o.vp||{width:1210,height:834},deviceScaleFactor:o.dpr||1,hasTouch:true,isMobile:!!o.mobile,...(o.video?{recordVideo:{dir:o.video,size:o.vp||{width:1210,height:834}}}:{})});
 const p=await c.newPage();p.t0=Date.now();p.logs=[];p.on('console',m=>p.logs.push(m.type()+': '+m.text().slice(0,300)));p.on('pageerror',e=>p.logs.push('ERRO: '+e.message));
 await p.addInitScript(medidor);if(o.init)await p.addInitScript(o.init);
 const cdp=await c.newCDPSession(p);p.evaluate=async(f,a)=>{const r=await cdp.send('Runtime.evaluate',{expression:`(${f})(${a===undefined?'':JSON.stringify(a)})`,awaitPromise:true,returnByValue:true,userGesture:false});if(r.exceptionDetails)throw new Error(r.exceptionDetails.exception.description);return r.result.value};await p.goto(url);return {b,c,p,cdp}};
const ate=exports.ate=async(p,f)=>{for(let i=0;i<300;i++){if(await p.evaluate(f))return;await exports.espera(150)}throw new Error('esperou demais')};
exports.pronto=p=>ate(p,()=>!document.getElementById('abertura')||document.getElementById('abertura').classList.contains('fim'));
exports.espera=ms=>new Promise(r=>setTimeout(r,ms));

// maior nível de cada saída durante ms
exports.ouvir=(p,ms)=>p.evaluate(async ms=>{const r={musica:-120,efeitos:-120,min:0};const i0=__som.pcm.length,f=performance.now()+ms;while(performance.now()<f){let m=-120;for(const e of __som.nivel()){r[e.quem]=Math.max(r[e.quem],e.db);if(e.quem=='musica')m=e.db}r.min=Math.min(r.min,m);await new Promise(q=>setTimeout(q,60))}await new Promise(q=>setTimeout(q,250));for(const b of __som.pcm.slice(i0))if(b.n=='efeitos'){let s=0;for(const v of b.s)s+=v*v;r.efeitos=Math.max(r.efeitos,+(10*Math.log10(s/b.s.length/1073676289+1e-12)).toFixed(1))}return r},ms);

exports.tocar=async(p,x,y,ms)=>{const o=exports.ouvir(p,ms+250);await exports.espera(250);await p.touchscreen.tap(x,y);return o};
