// Public endpoint; table access remains server-only.
Deno.serve(async (req) => {
  const origin = req.headers.get("origin") || "";
  const allowed = (Deno.env.get("BIDU_ALLOWED_ORIGINS") || "").split(",").map(x=>x.trim()).filter(Boolean);
  const headers = {"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Methods":"GET, POST, OPTIONS","Access-Control-Allow-Headers":"content-type","Vary":"Origin","Cache-Control":"no-store","Content-Type":"application/json"};
  const reply = (status:number, body:unknown) => new Response(JSON.stringify(body),{status,headers});
  if (!allowed.includes(origin)) return reply(403,{error:"forbidden"});
  if (req.method === "OPTIONS") return new Response(null,{status:204,headers});
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return reply(503,{error:"unavailable"});
  const api = url + "/rest/v1/waitlist";
  const auth = {apikey:key,Authorization:"Bearer "+key};
  try {
    if (!["GET","POST"].includes(req.method)) return reply(405,{error:"method"});
    const secret = Deno.env.get("BIDU_TURNSTILE_SECRET");
    if (!secret) return reply(503,{error:"unavailable"});
    const quota = await fetch(url+"/rest/v1/rpc/waitlist_allow", {method:"POST",headers:{...auth,"Content-Type":"application/json"},body:JSON.stringify({p_bucket:req.method==="GET"?"read":"write"}),signal:AbortSignal.timeout(5000)});
    if (!quota.ok) return reply(503,{error:"unavailable"});
    if (await quota.json() !== true) return new Response(JSON.stringify({error:"rate_limit"}),{status:429,headers:{...headers,"Retry-After":"60"}});
    if (req.method === "GET") {
      const r = await fetch(api+"?select=id",{method:"HEAD",headers:{...auth,Prefer:"count=exact",Range:"0-0"}});
      const count = Number(r.headers.get("content-range")?.split("/")[1] || NaN);
      return (r.ok || r.status===416) && Number.isSafeInteger(count) && count>=0 ? reply(200,{count}) : reply(503,{error:"unavailable"});
    }
    if (req.method !== "POST") return reply(405,{error:"method"});
    if (!req.headers.get("content-type")?.startsWith("application/json")) return reply(415,{error:"content"});
    const reader = req.body?.getReader();
    if (!reader) return reply(400,{error:"invalid"});
    const decoder = new TextDecoder();
    let raw = "", size = 0;
    while (true) {
      const {done,value} = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > 4096) { await reader.cancel(); return reply(413,{error:"size"}); }
      raw += decoder.decode(value,{stream:true});
    }
    raw += decoder.decode();
    let d; try { d=JSON.parse(raw); } catch { return reply(400,{error:"invalid"}); }
    if (!d || typeof d !== "object") return reply(400,{error:"invalid"});
    const nome = typeof d.nome==="string" ? d.nome.trim() : "";
    const email = typeof d.email==="string" ? d.email.trim().toLowerCase() : "";
    let phone = typeof d.whatsapp==="string" ? d.whatsapp : "";
    if (phone.length===10 || phone.length===11) phone="55"+phone;
    if (nome.length<2 || nome.length>120 || email.length>254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !/^55[1-9][0-9]{9,10}$/.test(phone) || !["Tutor","Cuidador"].includes(d.perfil) || d.consent!==true) return reply(400,{error:"invalid"});
    if (typeof d.captcha !== "string" || d.captcha.length < 1 || d.captcha.length > 2048) return reply(400,{error:"captcha"});
    const verification = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify",{method:"POST",body:new URLSearchParams({secret,response:d.captcha}),signal:AbortSignal.timeout(5000)});
    if (!verification.ok) return reply(503,{error:"unavailable"});
    const verdict = await verification.json();
    if (verdict.success !== true || verdict.action !== "waitlist" || verdict.hostname !== new URL(origin).hostname) return reply(400,{error:"captcha"});
    const short = (v:unknown) => typeof v==="string" ? v.slice(0,100) : "";
    const r = await fetch(api+"?on_conflict=email",{method:"POST",headers:{...auth,"Content-Type":"application/json",Prefer:"resolution=ignore-duplicates,return=minimal"},body:JSON.stringify({nome,email,whatsapp:phone,perfil:d.perfil,source:short(d.source),campaign:short(d.campaign),consent_version:"waitlist-v2"})});
    return r.ok ? reply(200,{accepted:true}) : reply(503,{error:"unavailable"});
  } catch { return reply(503,{error:"unavailable"}); }
});
