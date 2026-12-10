// CI-only REST adapter: real Edge handler and PostgreSQL, synthetic CAPTCHA/quota.
import {createWaitlistHandler} from "../supabase/functions/waitlist/index.ts";
const name=Deno.env.get("BIDU_SITE4_CONTAINER")??"";
if(!/^bidu-site4-[0-9]+$/.test(name))throw Error("invalid disposable container");
const origin="http://127.0.0.1:4174";
const env=(k:string)=>({BIDU_WAITLIST_MODE:"production",BIDU_ALLOWED_ORIGINS:origin,SUPABASE_URL:"https://site4.invalid",SUPABASE_SERVICE_ROLE_KEY:"synthetic",BIDU_TURNSTILE_SECRET:"synthetic"} as Record<string,string>)[k];
async function sql(query:string){
 const result=await new Deno.Command("docker",{args:["exec",name,"psql","-X","-At","-v","ON_ERROR_STOP=1","-U","postgres","-d","site4","-c",query]}).output();
 if(!result.success)throw Error("disposable SQL failed");
 return new TextDecoder().decode(result.stdout).trim();
}
const failures = new Set<string>();
const call:typeof fetch=async(input,init)=>{
 const u=String(input);
 if(u==="https://challenges.cloudflare.com/turnstile/v0/siteverify")return Response.json({success:true,action:"waitlist",hostname:"127.0.0.1"});
 if(u==="https://site4.invalid/rest/v1/rpc/waitlist_allow")return Response.json(true);
 if(u==="https://site4.invalid/rest/v1/rpc/waitlist_public_count")return Response.json(Number(await sql("select count(*) from public.waitlist")));
 if(u==="https://site4.invalid/rest/v1/waitlist?on_conflict=email"){
  if(new Headers(init?.headers).get("prefer")!=="resolution=ignore-duplicates,return=minimal")throw Error("unexpected insert contract");
  const data=JSON.parse(String(init?.body));
  const email=String(data.email);
  const fault=["site4-before-failure@example.invalid","site4-after-failure@example.invalid"].includes(email)&&!failures.has(email);
  if(fault) failures.add(email);
  if(fault&&email.startsWith("site4-before-")) throw Error("synthetic connection loss before commit");
  const hex=Array.from(new TextEncoder().encode(String(init?.body)),b=>b.toString(16).padStart(2,"0")).join("");
  await sql("SET ROLE service_role; INSERT INTO public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version) SELECT nome,email,whatsapp,perfil,source,campaign,consent_version FROM jsonb_to_record(convert_from(decode('"+hex+"','hex'),'UTF8')::jsonb) AS d(nome text,email text,whatsapp text,perfil text,source text,campaign text,consent_version text) ON CONFLICT(email) DO NOTHING;");
  if(fault&&email.startsWith("site4-after-")) throw Error("synthetic connection loss after commit");
  return new Response(null,{status:201});
 }
 throw Error("external call refused");
};
const handler=createWaitlistHandler();
Deno.serve({hostname:"127.0.0.1",port:4175},req=>handler(req,env,call));
