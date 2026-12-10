import {createWaitlistHandler} from "../supabase/functions/waitlist/index.ts";
const origin="https://bidu.onrender.com";
const env=(key:string)=>({BIDU_WAITLIST_MODE:"production",BIDU_ALLOWED_ORIGINS:origin,SUPABASE_URL:"https://example.invalid",SUPABASE_SERVICE_ROLE_KEY:"fake-key",BIDU_TURNSTILE_SECRET:"fake-secret"} as Record<string,string>)[key];
const valid={nome:"Teste BIDU",email:"teste@example.com",whatsapp:"11900000000",perfil:"Tutor",consent:true,captcha:"token"};
const req=(body:unknown, from=origin)=>new Request("https://example.invalid/waitlist",{method:"POST",headers:{"Content-Type":"application/json",Origin:from},body:JSON.stringify(body)});
function check(value:unknown, expected:unknown){if(value!==expected)throw Error("expected "+expected+" got "+value);}
function mock(quota=true,captcha=true){const calls:string[]=[];const fn:typeof fetch=async (input,init)=>{const url=String(input);calls.push(url);if(url.includes("/rpc/waitlist_public_count"))return Response.json(1);if(url.includes("/rpc/"))return Response.json(quota);if(url.includes("siteverify"))return Response.json({success:captcha,action:"waitlist",hostname:"bidu.onrender.com"});if(url.includes("select=id"))return new Response(null,{headers:{"content-range":"0-0/1"}});if(url.includes("on_conflict=email")){const data=JSON.parse(String(init?.body));check(data.whatsapp,"5511900000000");check(data.consent_version,"waitlist-v3");return new Response(null,{status:201});}throw Error("unexpected call");};return {calls,fn};}
Deno.test("reject foreign origin before backend",async()=>{const m=mock();const r=await createWaitlistHandler()(req(valid,"https://foreign.invalid"),env,m.fn);check(r.status,403);check(r.headers.has("access-control-allow-origin"),false);check(m.calls.length,0);});
Deno.test("invalid fields and consent rejected without quota",async()=>{for(const bad of [{nome:"A"},{email:"x"},{whatsapp:"123"},{consent:false},{captcha:""},{perfil:"Admin"}]){const m=mock();check((await createWaitlistHandler()(req({...valid,...bad}),env,m.fn)).status,400);check(m.calls.length,0);}});
Deno.test("quota exhausted",async()=>{const m=mock(false);check((await createWaitlistHandler()(req(valid),env,m.fn)).status,429);check(m.calls.length,1);});
Deno.test("invalid captcha never writes",async()=>{const m=mock(true,false);check((await createWaitlistHandler()(req(valid),env,m.fn)).status,400);check(m.calls.length,2);});
Deno.test("valid captcha inserts and confirms",async()=>{const m=mock();const r=await createWaitlistHandler()(req(valid),env,m.fn);check(r.status,200);check((await r.json()).accepted,true);check(m.calls.length,4);});
Deno.test("counter returns aggregate only",async()=>{const m=mock();const r=await createWaitlistHandler()(new Request("https://example.invalid",{headers:{Origin:origin}}),env,m.fn);check(r.status,200);check((await r.json()).count,1);check(m.calls.length,1);});
Deno.test("missing secret fails closed",async()=>{const m=mock();check((await createWaitlistHandler()(req(valid),k=>k==="BIDU_TURNSTILE_SECRET"?undefined:env(k),m.fn)).status,503);check(m.calls.length,0);});

Deno.test("concurrent counter requests share a single read and cache",async()=>{
  const handler=createWaitlistHandler(),m=mock();
  const requests=Array.from({length:20},()=>handler(new Request("https://example.invalid",{headers:{Origin:origin}}),env,m.fn));
  for(const r of await Promise.all(requests)){check(r.status,200);check((await r.json()).count,1);}
  check(m.calls.length,1);
  check((await handler(new Request("https://example.invalid",{headers:{Origin:origin}}),env,m.fn)).status,200);
  check(m.calls.length,1);
});
Deno.test("invalid captcha consumes verification only, never write quota",async()=>{
  const buckets:string[]=[];
  const fn:typeof fetch=async(input,init)=>{
    if(String(input).includes("/rpc/")){buckets.push(JSON.parse(String(init?.body)).p_bucket);return Response.json(true);}
    return Response.json({success:false});
  };
  check((await createWaitlistHandler()(req(valid),env,fn)).status,400);
  check(buckets.join(","),"verify");
});
Deno.test("verified submission rejected if write quota exhausted",async()=>{
  const fn:typeof fetch=async(input,init)=>{
    if(String(input).includes("/rpc/"))return Response.json(JSON.parse(String(init?.body)).p_bucket==="verify");
    if(String(input).includes("siteverify"))return Response.json({success:true,action:"waitlist",hostname:"bidu.onrender.com"});
    throw Error("unexpected insert");
  };
  check((await createWaitlistHandler()(req(valid),env,fn)).status,429);
});
Deno.test("successful submission invalidates cached aggregate",async()=>{
  const handler=createWaitlistHandler(),m=mock();
  const read=()=>handler(new Request("https://example.invalid",{headers:{Origin:origin}}),env,m.fn);
  await read(); await handler(req(valid),env,m.fn); await read();
  check(m.calls.filter(x=>x.includes("waitlist_public_count")).length,2);
});
Deno.test("failed counter is not cached",async()=>{
  let n=0;
  const fn:typeof fetch=async()=>{n++;return n===1?new Response(null,{status:503}):Response.json(0);};
  const handler=createWaitlistHandler();
  const read=()=>handler(new Request("https://example.invalid",{headers:{Origin:origin}}),env,fn);
  check((await read()).status,503);check((await read()).status,200);check(n,2);
});
Deno.test("wrong captcha hostname rejected",async()=>{
  const fn:typeof fetch=async(input)=>String(input).includes("/rpc/")?Response.json(true):Response.json({success:true,action:"waitlist",hostname:"foreign.invalid"});
  check((await createWaitlistHandler()(req(valid),env,fn)).status,400);
});

Deno.test("pilot and unknown modes reject before reading body or calling providers",async()=>{
  for(const mode of [undefined,"","pilot","Production","production ","invalid"]){
    const m=mock(), request=req(valid);
    const r=await createWaitlistHandler()(request,k=>k==="BIDU_WAITLIST_MODE"?mode:env(k),m.fn);
    check(r.status,403);check((await r.json()).error,"pilot_closed");check(request.bodyUsed,false);check(m.calls.length,0);
  }
});
Deno.test("pilot permits aggregate GET and preflight only",async()=>{
  const m=mock(),handler=createWaitlistHandler(),pilot=(k:string)=>k==="BIDU_WAITLIST_MODE"?"pilot":env(k);
  const read=await handler(new Request("https://example.invalid",{headers:{Origin:origin}}),pilot,m.fn);
  check(read.status,200);check((await read.json()).count,1);check(m.calls.length,1);
  const preflight=await handler(new Request("https://example.invalid",{method:"OPTIONS",headers:{Origin:origin}}),pilot,m.fn);
  check(preflight.status,204);check(m.calls.length,1);
});
Deno.test("pilot blocks malformed POST without credentials or body",async()=>{
  const m=mock();const r=await createWaitlistHandler()(new Request("https://example.invalid",{method:"POST",headers:{Origin:origin}}),k=>k==="BIDU_ALLOWED_ORIGINS"?origin:undefined,m.fn);
  check(r.status,403);check((await r.json()).error,"pilot_closed");check(m.calls.length,0);
});
