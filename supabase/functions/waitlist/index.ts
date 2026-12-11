// Public endpoint; table access remains server-only.
// Cache only the public aggregate, never personal information.
export function createWaitlistHandler() {
  let cached: {count:number, until:number} | undefined;
  let pending: Promise<number> | undefined;
  let generation = 0;
  return async function handleWaitlist(req: Request, env = (key: string) => Deno.env.get(key), call = fetch) {
  const origin = req.headers.get("origin") || "";
  const allowed = (env("BIDU_ALLOWED_ORIGINS") || "").split(",").map(x=>x.trim()).filter(Boolean);
  const headers = {...(allowed.includes(origin) ? {"Access-Control-Allow-Origin":origin} : {}),"Access-Control-Allow-Methods":"GET, POST, OPTIONS","Access-Control-Allow-Headers":"content-type","Access-Control-Max-Age":"600","Vary":"Origin","Cache-Control":"no-store","X-Content-Type-Options":"nosniff","Content-Type":"application/json"};
  const reply = (status:number, body:unknown) => new Response(JSON.stringify(body),{status,headers});
  if (!allowed.includes(origin)) return reply(403,{error:"forbidden"});
  if (req.method === "OPTIONS") return new Response(null,{status:204,headers});
  // Fail closed before reading any submitted data or calling any provider.
  const closed = () => env("BIDU_WAITLIST_MODE") !== "production";
  const closedReply = () => reply(403,{error:"pilot_closed"});
  if (req.method === "POST" && closed()) return closedReply();
  const url = env("SUPABASE_URL");
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return reply(503,{error:"unavailable"});
  const api = url + "/rest/v1/rpc/waitlist_register";
  const auth = {apikey:key,Authorization:"Bearer "+key};
  try {
    if (!["GET","POST"].includes(req.method)) return reply(405,{error:"method"});
    const secret = env("BIDU_TURNSTILE_SECRET");
    const limit = async (bucket: string) => {
      const quota = await call(url+"/rest/v1/rpc/waitlist_allow", {method:"POST",headers:{...auth,"Content-Type":"application/json"},body:JSON.stringify({p_bucket:bucket}),signal:AbortSignal.timeout(5000)});
    if (!quota.ok) return reply(503,{error:"unavailable"});
    if (await quota.json() !== true) return new Response(JSON.stringify({error:"rate_limit"}),{status:429,headers:{...headers,"Retry-After":"60"}});
      return null;
    };
    if (req.method === "GET") {
      if (cached && cached.until > Date.now()) return reply(200,{count:cached.count});
      if (!pending) {
        const current = generation;
        const task = (async () => {
          const r = await call(url+"/rest/v1/rpc/waitlist_public_count", {method:"POST",headers:{...auth,"Content-Type":"application/json"},body:"{}",signal:AbortSignal.timeout(5000)});
          if (!r.ok) throw new Error("counter unavailable");
          const count = await r.json();
          if (!Number.isSafeInteger(count) || count < 0) throw new Error("invalid counter");
          if (generation === current) cached = {count,until:Date.now()+15000};
          return count as number;
        })();
        pending = task;
        void task.finally(() => { if (pending === task) pending=undefined; }).catch(()=>{});
      }
      return reply(200,{count:await pending});
    }
    if (!secret) return reply(503,{error:"unavailable"});
    if (req.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") return reply(415,{error:"content"});
    if (Number(req.headers.get("content-length")) > 4096) return reply(413,{error:"size"});
    const reader = req.body?.getReader();
    if (!reader) return reply(400,{error:"invalid"});
    const deadline = AbortSignal.timeout(5000);
    const decoder = new TextDecoder("utf-8", {fatal:true});
    let raw = "", size = 0;
    while (true) {
      if (deadline.aborted) { void reader.cancel(); return reply(408,{error:"timeout"}); }
      let cancelRead: (() => void) | undefined;
      let chunk: ReadableStreamReadResult<Uint8Array>;
      try {
        chunk = await Promise.race([reader.read(),new Promise<never>((_,reject)=>{
          cancelRead=()=>{void reader.cancel().catch(()=>{});reject(new Error("timeout"));};
          deadline.addEventListener("abort",cancelRead,{once:true});
        })]);
      } catch { return reply(408,{error:"timeout"}); }
      finally { if(cancelRead) deadline.removeEventListener("abort",cancelRead); }
      if (closed()) { void reader.cancel().catch(()=>{}); return closedReply(); }
      const {done,value}=chunk;
      if (done) break;
      size += value.byteLength;
      if (size > 4096) { await reader.cancel(); return reply(413,{error:"size"}); }
      try { raw += decoder.decode(value,{stream:true}); } catch { void reader.cancel().catch(()=>{}); return reply(400,{error:"invalid"}); }
    }
    try { raw += decoder.decode(); } catch { return reply(400,{error:"invalid"}); }
    let d; try { d=JSON.parse(raw); } catch { return reply(400,{error:"invalid"}); }
    if (!d || typeof d !== "object" || Array.isArray(d)) return reply(400,{error:"invalid"});
    const nome = typeof d.nome==="string" ? d.nome.trim() : "";
    const email = typeof d.email==="string" ? d.email.trim().toLowerCase() : "";
    if (d.whatsapp != null && typeof d.whatsapp !== "string") return reply(400,{error:"invalid"});
    let phone: string | null = typeof d.whatsapp === "string" && d.whatsapp !== "" ? d.whatsapp : null;
    if (phone !== null && (phone.length===10 || phone.length===11)) phone="55"+phone;
    if (nome.length<2 || nome.length>120 || email.length>254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || (phone !== null && !/^55[1-9][0-9]{9,10}$/.test(phone)) || !["Tutor","Cuidador"].includes(d.perfil) || d.consent!==true || d.consent_version!=="waitlist-v4") return reply(400,{error:"invalid"});
    if (typeof d.captcha !== "string" || d.captcha.length < 1 || d.captcha.length > 2048) return reply(400,{error:"captcha"});
    if (closed()) return closedReply();
    const blocked = await limit("verify");
    if (closed()) return closedReply();
    if (blocked) return blocked;
    const verification = await call("https://challenges.cloudflare.com/turnstile/v0/siteverify",{method:"POST",body:new URLSearchParams({secret,response:d.captcha}),signal:AbortSignal.timeout(5000)});
    if (closed()) return closedReply();
    if (!verification.ok) return reply(503,{error:"unavailable"});
    const verdict = await verification.json();
    if (closed()) return closedReply();
    if (verdict.success !== true || verdict.action !== "waitlist" || verdict.hostname !== new URL(origin).hostname) return reply(400,{error:"captcha"});
    const writeBlocked = await limit("write");
    if (closed()) return closedReply();
    if (writeBlocked) return writeBlocked;
    // Last local check before dispatch; a dispatched insert cannot be recalled.
    if (closed()) return closedReply();
    const register = () => call(api,{method:"POST",headers:{...auth,"Content-Type":"application/json",Prefer:"return=minimal"},body:JSON.stringify({nome,email,whatsapp:phone,perfil:d.perfil,source:"",campaign:"",consent_version:"waitlist-v4"}),signal:AbortSignal.timeout(5000)});
    let r = await register();
    if (!r.ok && (await r.json().catch(() => null))?.code === "40001") {
      if (closed()) return closedReply();
      r = await register();
    }
    if (!r.ok) return reply(503,{error:"unavailable"});
    generation++; cached=undefined; pending=undefined;
    return reply(200,{accepted:true});
  } catch { return reply(503,{error:"unavailable"}); }
  };
}
export const handleWaitlist = createWaitlistHandler();
if (import.meta.main) Deno.serve(req => handleWaitlist(req));
