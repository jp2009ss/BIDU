// No credentials, no personal data, no retries. Run only against the BIDU pilot.
import assert from "node:assert/strict";
import {setTimeout as sleep} from "node:timers/promises";
const endpoint="https://osukasuaygeqkxehmcux.supabase.co/functions/v1/waitlist";
const origin="https://bidu.onrender.com";
async function request(method,from=origin,body) {
  const headers=from ? {Origin:from} : {};
  if(body!==undefined) headers["Content-Type"]="application/json";
  if(method==="OPTIONS"){
    headers["Access-Control-Request-Method"]="POST";
    headers["Access-Control-Request-Headers"]="content-type";
  }
  const r=await fetch(endpoint,{method,headers,body,redirect:"error",signal:AbortSignal.timeout(5000)});
  const data=r.status===204?null:await r.json();
  // Log only expected status and safe aggregate, never an unexpected response body.
  return {status:r.status,data,cors:r.headers.get("access-control-allow-origin"),cache:r.headers.get("cache-control")};
}
function check(label,r,status,data,cors=origin){
  assert.equal(r.status,status,label+" HTTP status");
  assert.ok(JSON.stringify(r.data)===JSON.stringify(data),label+" response schema/value");
  assert.equal(r.cors,cors,label+" CORS");
  assert.ok(r.cache?.includes("no-store"),label+" cache control");
  console.log(JSON.stringify({check:label,status:r.status,result:"PASS",...(status===200?{count:r.data.count}:{})}));
}
check("counter_before",await request("GET"),200,{count:0});
check("empty_post",await request("POST"),403,{error:"pilot_closed"});
check("empty_json",await request("POST",origin,"{}"),403,{error:"pilot_closed"});
check("malformed_json",await request("POST",origin,"{"),403,{error:"pilot_closed"});
check("foreign_origin",await request("POST","https://example.invalid","{}"),403,{error:"forbidden"},null);
check("missing_origin",await request("POST","","{}"),403,{error:"forbidden"},null);
check("preflight",await request("OPTIONS"),204,null);
// Exceed the 15 s per-instance aggregate TTL before checking the count again.
await sleep(16000);
check("counter_after",await request("GET"),200,{count:0});
console.log("PILOT_HTTP_SECURITY_PASS: 8/8; zero aggregate before and after.");
