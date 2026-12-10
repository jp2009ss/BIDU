// Fixed target; read-only, no secrets, no PII, no retries.
import {performance} from "node:perf_hooks";
const endpoint="https://osukasuaygeqkxehmcux.supabase.co/functions/v1/waitlist";
const origin="https://bidu.onrender.com";
const results=[];
async function sample(phase){
  const start=performance.now();
  let code=0, valid=false;
  try {
    const res=await fetch(endpoint,{headers:{Origin:origin},signal:AbortSignal.timeout(5000),redirect:"error"});
    code=res.status;
    const body=await res.json();
    valid=code===200 && res.headers.get("access-control-allow-origin")===origin && Object.keys(body).length===1 && Number.isSafeInteger(body.count) && body.count>=0;
  } catch {}
  results.push({phase,ms:Math.round(performance.now()-start),code,valid});
}
function report(phase){
  const rows=results.filter(x=>x.phase===phase), times=rows.map(x=>x.ms).sort((a,b)=>a-b);
  const successes=rows.filter(x=>x.valid).length;
  const status={};for(const r of rows)status[r.code]=(status[r.code]||0)+1;
  console.log(JSON.stringify({phase,requests:rows.length,successes,successRate:successes/rows.length,meanMs:Math.round(times.reduce((a,b)=>a+b,0)/times.length),p50Ms:times[Math.ceil(times.length*.5)-1],p95Ms:times[Math.ceil(times.length*.95)-1],maxMs:times.at(-1),status}));
}
for(let i=0;i<20;i++)await sample("sequential");
for(let i=0;i<4;i++)await Promise.all(Array.from({length:5},()=>sample("concurrent")));
report("sequential");report("concurrent");
if(results.some(x=>!x.valid))process.exitCode=1;
