// node tests/web/gravar.js build/web /tmp/partida  →  /tmp/partida.mp4
// Partida gravada, com a tela e o som: abertura, nome, opções de som, mapa, zoom e uma ação.
const B=require('./apoio'),fs=require('fs'),{execFileSync:X}=require('child_process');const [,,dir,fora]=process.argv;
const pinca=async(cdp,cx,cy,d0,d1)=>{const t=d=>[{x:cx-d,y:cy,id:0},{x:cx+d,y:cy,id:1}];await cdp.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:t(d0)});for(let i=1;i<=24;i++){await cdp.send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:t(d0+(d1-d0)*i/24)});await B.espera(50)}await cdp.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]});await B.espera(900)};
(async()=>{const tmp=fs.mkdtempSync('/tmp/gr-');const{s,url}=await B.servir(dir);
const PONTO=()=>{const f=(x,y)=>{const d=document.createElement('i');d.style.cssText=`position:fixed;z-index:9;left:${x-22}px;top:${y-22}px;width:44px;height:44px;border-radius:50%;background:rgba(255,214,110,.5);border:2px solid #ffd66e;box-sizing:border-box;pointer-events:none;transition:opacity .5s`;document.body.append(d);setTimeout(()=>d.style.opacity=0,250);setTimeout(()=>d.remove(),800)};for(const n of ['touchstart','touchmove'])addEventListener(n,e=>{for(const t of e.touches)f(t.clientX,t.clientY)},{capture:true,passive:true})};
const{b,c,p,cdp}=await B.abrir(url,{video:tmp,mobile:true,init:PONTO,args:['--autoplay-policy=document-user-activation-required']});
const toca=async(x,y,ms=1300)=>{await p.touchscreen.tap(x,y);await B.espera(ms)};
await B.ate(p,()=>/começar/.test(document.getElementById('etapa').textContent));await B.espera(900);await toca(605,500,3500);
await toca(814,660,1500);await toca(600,158,1000);await p.fill('#pergunta-v','');await p.type('#pergunta-v','Tássio',{delay:90});await B.espera(500);await p.touchscreen.tap(685,262).catch(()=>{});await B.espera(600);if(await p.$('#pergunta'))await p.click('#pergunta button[type=submit]');await B.espera(1500);
for(const x of [840,526,683])await toca(x,596,800);for(const x of [369,840,683])await toca(x,507,1900);
await toca(395,330,1700);await toca(814,330,1700);await toca(319,54,1200);await toca(395,660,2500);await toca(890,519,1200);await toca(890,519,1500);
await pinca(cdp,700,420,60,230);await pinca(cdp,700,420,230,70);await p.screenshot({path:fora+'.png'});
await B.espera(1500);const t1=await p.evaluate(()=>performance.now());
const n=await p.evaluate(()=>__som.pcm.length);const pcm=[];for(let i=0;i<n;i+=60)pcm.push(...JSON.parse(await p.evaluate(a=>JSON.stringify(__som.pcm.slice(a,a+60).map(x=>{const u=new Uint8Array(x.s.buffer);let t='';for(let k=0;k<u.length;k+=4096)t+=String.fromCharCode(...u.subarray(k,k+4096));return [x.n,x.ct,x.t,btoa(t)]})),i)));
const sr=await p.evaluate(()=>__som.todos.map(c=>c.sampleRate));const nav=await p.evaluate(()=>performance.timeOrigin);const logs=p.logs.filter(l=>/^ERRO|^error|SCRIPT/.test(l));
const v=await p.video().path();const t0=p.t0;await c.close();await b.close();s.close();
const SR=sr[0],mix=new Float32Array(Math.ceil((t1/1000+3)*SR));const base={};for(const [q,ct,t] of pcm)base[q]=Math.min(base[q]??1e9,t-ct*1000);   // menor atraso: relógio da saída → relógio da página
// depois de uma pausa o relógio da saída para; recalcula o deslocamento por trecho
let niveis=[];for(const [q,ct,t,d] of pcm){const a=new Int16Array(Uint8Array.from(Buffer.from(d,'base64')).buffer);const o=Math.round((base[q]/1000+ct)*SR);let e=0;for(let i=0;i<a.length;i++){const w=a[i]/32768;e+=w*w;if(o+i<mix.length)mix[o+i]+=w}niveis.push([q,(base[q]/1000+ct),10*Math.log10(e/a.length+1e-12)])}
fs.writeFileSync(tmp+'/a.f32',Buffer.from(mix.buffer));const at=(nav-t0)/1000;console.log('sr',sr,'inicio da página',at.toFixed(2),'s; blocos',pcm.length,'erros',logs);
X('ffmpeg',['-v','error','-y','-i',v,'-itsoffset',String(at),'-f','f32le','-ar',String(SR),'-ac','1','-i',tmp+'/a.f32','-af','volume=8dB,alimiter=limit=0.9','-c:v','libx264','-crf','21','-preset','veryfast','-pix_fmt','yuv420p','-c:a','aac','-b:a','160k','-movflags','+faststart','-t',String(t1/1000+at),fora+'.mp4']);
// trechos mudos da música entre o primeiro e o último som
const m=niveis.filter(x=>x[0]=='musica').map(x=>[x[1],x[2]]);const i0=m.findIndex(x=>x[1]>-60);let mudo=[];for(let i=i0;i<m.length;i++)if(m[i][1]<-60)mudo.push(m[i][0].toFixed(1));console.log('música começa em',m[i0]&&m[i0][0].toFixed(1),'s; blocos mudos:',mudo.length,mudo[0],mudo.at(-1))})();
