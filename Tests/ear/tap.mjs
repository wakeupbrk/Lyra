// node tap.mjs seconds id[@startAt] ... : saves tap_<id>.wav (16 kHz mono) + .start (video time of the first sample), all in one muted Chrome
import fs from 'fs'; import {spawn} from 'child_process';
const secs=+process.argv[2], jobs=process.argv.slice(3).map(x=>{const [id,at]=x.split('@');return {id,at:+(at||0)}});
const port=9333, prof=process.cwd()+'/chrome-ear';
const ch=spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',['--user-data-dir='+prof,'--no-first-run','--no-default-browser-check','--mute-audio','--disable-features=MediaSessionService,HardwareMediaKeyHandling',  // not in Now Playing, where Lyra and the media keys would find it
 '--autoplay-policy=no-user-gesture-required','--remote-debugging-port='+port,'--disable-background-timer-throttling','--disable-backgrounding-occluded-windows','--disable-renderer-backgrounding','--window-size=500,400','--window-position=40,40','about:blank'],{stdio:'ignore'});
const sleep=t=>new Promise(r=>setTimeout(r,t));
let ver; for(let i=0;i<40&&!ver;i++){await sleep(300);try{ver=await (await fetch(`http://127.0.0.1:${port}/json/version`)).json()}catch{}}
const inject=`(()=>{let on=null;document.addEventListener('play',e=>{const v=e.target;if(on)return;on=v;v.muted=false;v.volume=1;
 const A=new AudioContext(),s=A.createMediaElementSource(v),p=A.createScriptProcessor(4096,2,1);s.connect(p);p.connect(A.destination);A.resume();const k=A.sampleRate/16000;let pos=0;
 p.onaudioprocess=ev=>{ev.outputBuffer.getChannelData(0).fill(0);if(v.paused||v.readyState<3||document.querySelector('.ad-showing')||v.playbackRate!=1)return;
 const L=ev.inputBuffer.getChannelData(0),R=ev.inputBuffer.getChannelData(1),N=L.length,o=new Int16Array(Math.floor((N-pos)/k)+1),g=v.volume||1;let j=0;for(;pos<N;pos+=k){const i=Math.floor(pos);o[j++]=Math.max(-32767,Math.min(32767,(L[i]+R[i])*15000/g))}pos-=N;
 const u=new Uint8Array(o.buffer,0,j*2);let b='';for(let i=0;i<u.length;i++)b+=String.fromCharCode(u[i]);tapped(JSON.stringify([v.currentTime-N/A.sampleRate,btoa(b)]))}},true)})()`;
const bw=new WebSocket(ver.webSocketDebuggerUrl); await new Promise(r=>bw.onopen=r); let bn=0; const waits={}; bw.onmessage=m=>{const e=JSON.parse(m.data);if(waits[e.id])waits[e.id](e.result)};
const newWindow=()=>new Promise(r=>{waits[++bn]=x=>r(x.targetId);bw.send(JSON.stringify({id:bn,method:'Target.createTarget',params:{url:'about:blank',newWindow:true,width:500,height:400}}))});
async function one({id,at}){
  const tid=await newWindow(); let ws; for(let i=0;i<20&&!ws;i++){const l=await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();const x=l.find(y=>y.id===tid);if(x)ws=new WebSocket(x.webSocketDebuggerUrl);else await sleep(100)} await new Promise(r=>ws.onopen=r); let n=0; const send=(method,params={})=>ws.send(JSON.stringify({id:++n,method,params}));
  let parts=[],len=0,first=null,labels=[]; const t0=Date.now();
  return new Promise(res=>{const fin=why=>{clearTimeout(tm);if(first!==null){
      // the page's clock settles a moment after the start, so the middle one of all labels is the right one
      first=labels.sort((x,y)=>x-y)[labels.length>>1];
      const spread=labels[labels.length*9/10|0]-labels[labels.length/10|0]; if(spread>0.12){console.log(id,'stalled on the way, not kept',spread.toFixed(2));send('Page.close');ws.onmessage=null;return res()}const d=Buffer.concat(parts),h=Buffer.alloc(44);h.write('RIFF');h.writeUInt32LE(36+d.length,4);h.write('WAVEfmt ',8);h.writeUInt32LE(16,16);h.writeUInt16LE(1,20);h.writeUInt16LE(1,22);h.writeUInt32LE(16000,24);h.writeUInt32LE(32000,28);h.writeUInt16LE(2,32);h.writeUInt16LE(16,34);h.write('data',36);h.writeUInt32LE(d.length,40);fs.writeFileSync(`tap_${id}.wav`,Buffer.concat([h,d]));fs.writeFileSync(`tap_${id}.wav.start`,String(first))}
      let peak=0;const d=Buffer.concat(parts);for(let i=0;i+1<d.length;i+=2)peak=Math.max(peak,Math.abs(d.readInt16LE(i)));console.log(id,why,'from',first,'seconds',(len/32000).toFixed(1),'peak',peak);send('Page.close');ws.onmessage=null;res()};
    const tm=setTimeout(()=>fin('time up'),(secs+45)*1000);
    ws.onmessage=m=>{const e=JSON.parse(m.data);if(e.method!=='Runtime.bindingCalled')return;const [t,b]=JSON.parse(e.params.payload);const d=Buffer.from(b,'base64');
      const next=first===null?0:first+len/32000;
      if(first===null||Math.abs(t-next)>1.5){if(len>32000*20)return fin('jump');first=t;parts=[];len=0;labels=[]}else if(t-next>0.15){const z=Buffer.alloc(Math.floor((t-next)*16000)*2);parts.push(z);len+=z.length}
      labels.push(t-len/32000);parts.push(d);len+=d.length;if(len/32000>secs)fin('ok')};
    send('Runtime.enable');send('Page.enable');send('Runtime.addBinding',{name:'tapped'});send('Page.addScriptToEvaluateOnNewDocument',{source:inject});send('Page.navigate',{url:`https://www.youtube.com/watch?v=${id}`+(at?`&t=${at}s`:'')});
  });
}
await Promise.all(jobs.map(one)); ch.kill(); process.exit(0);
