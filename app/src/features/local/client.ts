// Local-only transport. No remote URL, service key, persistence or refresh token.
export const LOCAL_API='http://127.0.0.1:55321';
export type Role='tutor'|'caregiver'|'admin';
export type PetInput={name:string;species:'dog'|'cat'|'other';size:'small'|'medium'|'large';notes:string|null};
export type LocalPet=PetInput&{id:string;tutor_id:string};
export type CaregiverProfile={user_id:string;bio:string|null;review_status:'pending'|'approved'|'rejected'|'suspended'};
export type LocalSlot={id:string;caregiver_id:string;start_at:string;end_at:string};
export type Identity={id:string;name:string;roles:Role[]};
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export function localOrigin(origin:string){return origin==='http://127.0.0.1:4173'||origin==='http://127.0.0.1:5173'}
export function publicKey(key:string){
 if(/^sb_publishable_[A-Za-z0-9_-]+$/.test(key))return true;
 try{const parts=key.split('.');if(parts.length!==3||!parts[2])return false;return JSON.parse(atob(parts[1]!.replace(/-/g,'+').replace(/_/g,'/'))).role==='anon'}catch{return false}
}
export function identity(id:string,profiles:unknown,roles:unknown):Identity{
 if(!uuid.test(id)||!Array.isArray(profiles)||profiles.length!==1||!Array.isArray(roles)||!roles.length)throw Error('Identidade indisponível.');
 const p=profiles[0];if(p.user_id!==id||p.status!=='active'||typeof p.display_name!=='string')throw Error('Identidade indisponível.');
 const r=roles.map(x=>{if(x.user_id!==id||!['tutor','caregiver','admin'].includes(x.role))throw Error('Papel inválido.');return x.role as Role});
 if(new Set(r).size!==r.length||(r.includes('admin')&&r.length!==1))throw Error('Papéis incompatíveis.');
 return {id,name:p.display_name,roles:r};
}
export class LocalClient {
 private token:string|null=null;
 private expires=0;
 private generation=0;
 constructor(private key:string,origin:string,private transport:typeof fetch=(input,init)=>fetch(input,init)){if(!localOrigin(origin)||!publicKey(key))throw Error('Ambiente local ou chave pública inválida.')}
 clear(){this.generation++;this.token=null;this.expires=0}
 private async request(path:string,method='GET',body?:unknown,token?:string):Promise<unknown>{
  const stage=path.startsWith('/auth/v1/token')?'token':path.startsWith('/auth/v1/user')?'user':path.startsWith('/rest/v1/profiles')?'profile':path.startsWith('/rest/v1/user_roles')?'roles':path.startsWith('/auth/v1/logout')?'logout':'data';
  const transport=this.transport;
  let res:Response;
  try{res=await transport(LOCAL_API+path,{method,redirect:'error',cache:'no-store',credentials:'omit',headers:{apikey:this.key,Authorization:'Bearer '+(token??this.key),'Content-Type':'application/json',...(path.startsWith('/rest/')?{'Accept-Profile':'bidu_mvp','Content-Profile':'bidu_mvp'}:{})},...(body===undefined?{}:{body:JSON.stringify(body)}),signal:AbortSignal.timeout(10000)});}catch{throw Error('Transporte local indisponível ('+stage+').')}
  if(!res.ok)throw Error('Operação recusada pelo servidor ('+stage+', HTTP '+res.status+').');
  if(res.status===204)return null;
  const content=await res.text();return content?JSON.parse(content):null;
 }
 private bearer(){if(!this.token||Date.now()>=this.expires){this.clear();throw Error('Sessão encerrada. Entre novamente.')}return this.token}
 async login(email:string,password:string):Promise<Identity>{
  this.clear();const g=this.generation;
  if(!/^[a-z0-9._+-]+@example\.invalid$/i.test(email.trim()))throw Error('Use apenas conta sintética local.');
  try{
   const s=await this.request('/auth/v1/token?grant_type=password','POST',{email:email.trim(),password}) as {access_token?:string;expires_in?:number};
   if(typeof s.access_token!=='string'||s.access_token.split('.').length!==3||typeof s.expires_in!=='number'||!Number.isFinite(s.expires_in)||s.expires_in<=0)throw Error('Sessão inválida.');
   const u=await this.request('/auth/v1/user','GET',undefined,s.access_token) as {id:string};
   const p=await this.request('/rest/v1/profiles?select=user_id,display_name,status','GET',undefined,s.access_token);
   const r=await this.request('/rest/v1/user_roles?select=user_id,role','GET',undefined,s.access_token);
   const result=identity(u.id,p,r);if(g!==this.generation)throw Error('Sessão cancelada.');
   this.token=s.access_token;this.expires=Date.now()+Math.min(s.expires_in,3600)*1000;return result;
  }catch(e){if(g===this.generation)this.clear();throw e}
 }
 async current(){const t=this.bearer(),g=this.generation;try{const u=await this.request('/auth/v1/user','GET',undefined,t) as {id:string};const p=await this.request('/rest/v1/profiles?select=user_id,display_name,status','GET',undefined,t);const r=await this.request('/rest/v1/user_roles?select=user_id,role','GET',undefined,t);const value=identity(u.id,p,r);if(g!==this.generation)throw Error('Sessão cancelada.');return value}catch(e){if(g===this.generation)this.clear();throw e}}
 async pets(){const t=this.bearer();return this.request('/rest/v1/pets?select=id,tutor_id,name,species,size','GET',undefined,t)}
 async caregiver(){const t=this.bearer();return this.request('/rest/v1/caregiver_profiles?select=user_id,bio,review_status','GET',undefined,t)}
 async privacy(){return this.request('/rest/v1/rpc/my_privacy_events','POST',{},this.bearer())}
 async savePet(name:string){return this.request('/rest/v1/rpc/save_pet','POST',{p_id:null,p_name:name,p_species:'dog',p_size:'small',p_notes:null},this.bearer())}
 async tutorIdentity(){const u=await this.current();if(!u.roles.includes('tutor'))throw Error('Papel incompatível.');return u}
 async tutorPets():Promise<LocalPet[]>{const u=await this.tutorIdentity();const rows=await this.request('/rest/v1/pets?select=id,tutor_id,name,species,size,notes&order=name.asc,id.asc','GET',undefined,this.bearer());if(!Array.isArray(rows)||rows.some(p=>!p||p.tutor_id!==u.id||!uuid.test(p.id)))throw Error('Resposta incompatível.');return rows as LocalPet[]}
 async updateTutorName(name:string){const u=await this.tutorIdentity();const n=name.trim();if(n.length<2||n.length>120)throw Error('Nome inválido.');await this.request('/rest/v1/profiles?user_id=eq.'+u.id,'PATCH',{display_name:n},this.bearer());const confirmed=await this.tutorIdentity();if(confirmed.name!==n)throw Error('Alteração não confirmada.');return confirmed}
 async writeTutorPet(id:string|null,p:PetInput){await this.tutorIdentity();const name=p.name.trim();if((id!==null&&!uuid.test(id))||name.length<2||name.length>80||!['dog','cat','other'].includes(p.species)||!['small','medium','large'].includes(p.size)||(p.notes!==null&&p.notes.length>500))throw Error('Pet inválido.');return this.request('/rest/v1/rpc/save_pet','POST',{p_id:id,p_name:name,p_species:p.species,p_size:p.size,p_notes:p.notes},this.bearer())}
 async removeTutorPet(id:string){await this.tutorIdentity();if(!uuid.test(id))throw Error('Pet inválido.');await this.request('/rest/v1/rpc/delete_pet','POST',{p_id:id},this.bearer())}
 async caregiverIdentity(){const u=await this.current();if(!u.roles.includes('caregiver'))throw Error('Papel incompatível.');return u}
 async caregiverProfile():Promise<CaregiverProfile|null>{const u=await this.caregiverIdentity();const rows=await this.request('/rest/v1/caregiver_profiles?select=user_id,bio,review_status','GET',undefined,this.bearer());if(!Array.isArray(rows)||rows.length>1||rows.some(p=>!p||p.user_id!==u.id||!['pending','approved','rejected','suspended'].includes(p.review_status)))throw Error('Resposta incompatível.');return rows[0]??null}
 async updateCaregiverName(name:string){const u=await this.caregiverIdentity();const n=name.trim();if(n.length<2||n.length>120)throw Error('Nome inválido.');await this.request('/rest/v1/profiles?user_id=eq.'+u.id,'PATCH',{display_name:n},this.bearer());const confirmed=await this.caregiverIdentity();if(confirmed.name!==n)throw Error('Alteração não confirmada.');return confirmed}
 async saveCaregiverBio(bio:string){await this.caregiverIdentity();if(bio.length>500)throw Error('Biografia inválida.');await this.request('/rest/v1/rpc/save_caregiver','POST',{p_bio:bio.trim()||null},this.bearer());const p=await this.caregiverProfile();if(!p||p.bio!==(bio.trim()||null))throw Error('Alteração não confirmada.');return p}
 async caregiverSlots():Promise<LocalSlot[]>{const u=await this.caregiverIdentity();const rows=await this.request('/rest/v1/availability_slots?select=id,caregiver_id,start_at,end_at&order=start_at.asc,id.asc','GET',undefined,this.bearer());if(!Array.isArray(rows)||rows.some(s=>!s||s.caregiver_id!==u.id||!uuid.test(s.id)))throw Error('Resposta incompatível.');return rows as LocalSlot[]}
 async writeCaregiverSlot(id:string|null,start:string,end:string){await this.caregiverIdentity();const a=Date.parse(start),b=Date.parse(end);if((id!==null&&!uuid.test(id))||!Number.isFinite(a)||!Number.isFinite(b)||a<=Date.now()||b<=a)throw Error('Intervalo inválido.');return this.request('/rest/v1/rpc/save_slot','POST',{p_id:id,p_start:new Date(a).toISOString(),p_end:new Date(b).toISOString(),p_delete:false},this.bearer())}
 async removeCaregiverSlot(id:string){await this.caregiverIdentity();if(!uuid.test(id))throw Error('Intervalo inválido.');return this.request('/rest/v1/rpc/save_slot','POST',{p_id:id,p_start:null,p_end:null,p_delete:true},this.bearer())}
 async logout(){const t=this.token;this.clear();if(t)await this.request('/auth/v1/logout?scope=local','POST',{},t)}
}
