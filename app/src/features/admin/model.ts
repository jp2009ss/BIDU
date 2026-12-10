// Synthetic, in-memory model only. No real authority, RPC, database or storage.
export type Role='tutor'|'caregiver'|'admin';
export type Profile={id:string;name:string;roles:Role[];status:'active'|'suspended'|'closed';review?:'pending'|'approved'|'rejected'|'suspended'};
export type Walk={id:string;tutor:string;caregiver:string;status:'requested'|'accepted'|'in_progress'|'completed';start:number;end:number};
export const reasons={role_assignment:'Atribuição autorizada',role_revocation:'Revogação autorizada',caregiver_review:'Revisão profissional',security_incident:'Incidente de segurança',support_case:'Atendimento de suporte',audit_review:'Revisão de auditoria'} as const;
export type Reason=keyof typeof reasons;
export type Audit={id:string;actor:string;target:string;action:'grant_role'|'revoke_role'|'review_caregiver'|'suspend_profile'|'support_read'|'audit_read';reason:Reason;at:number;result:'ok'};
export type State={actor:string;profiles:Profile[];walks:Walk[];audit:Audit[]};
type Base={key:string;target:string;reason:Reason;now:number};
export type Command=Base&({kind:'grant_role'|'revoke_role';role:'tutor'|'caregiver'}|{kind:'review_caregiver';review:'approved'|'rejected'|'suspended'}|{kind:'suspend_profile'|'support_read'|'audit_read'});
export type Result={state:State;error?:string;profile?:Profile;events?:Audit[]};
export function initialState(now=Date.now()):State{
 return {actor:'admin-demo',profiles:[
 {id:'admin-demo',name:'Administrador exemplo',roles:['admin'],status:'active'},
 {id:'tutor-a',name:'Tutor exemplo A',roles:['tutor'],status:'active'},
 {id:'carer-a',name:'Cuidador exemplo A',roles:['caregiver'],status:'active',review:'pending'},
 {id:'carer-b',name:'Cuidador exemplo B',roles:['caregiver','tutor'],status:'active',review:'approved'},
 {id:'tutor-b',name:'Tutor exemplo B',roles:['tutor'],status:'active'},
 {id:'closed-a',name:'Perfil encerrado exemplo',roles:[],status:'closed'}],
 walks:[{id:'w-a',tutor:'tutor-a',caregiver:'carer-b',status:'accepted',start:now+3600000,end:now+7200000},{id:'w-b',tutor:'tutor-b',caregiver:'carer-b',status:'completed',start:now-7200000,end:now-3600000}],audit:[]};
}
const allowed:Record<Command['kind'],Reason[]>={grant_role:['role_assignment'],revoke_role:['role_revocation','security_incident'],review_caregiver:['caregiver_review','security_incident'],suspend_profile:['security_incident'],support_read:['support_case'],audit_read:['audit_review']};
export function isAdmin(s:State){return s.profiles.some(p=>p.id===s.actor&&p.status==='active'&&p.roles.length===1&&p.roles[0]==='admin')}
export function indicators(s:State){
 if(!isAdmin(s))return null;
 return {tutors:s.profiles.filter(p=>p.status==='active'&&p.roles.includes('tutor')).length,caregivers:s.profiles.filter(p=>p.status==='active'&&p.roles.includes('caregiver')).length,pending:s.profiles.filter(p=>p.status==='active'&&p.roles.includes('caregiver')&&p.review==='pending').length,suspended:s.profiles.filter(p=>p.status==='suspended').length,walks:s.walks.length,completed:s.walks.filter(w=>w.status==='completed').length};
}
// Synthetic directory only: minimum identifiers for selection, not profile details.
export function directory(s:State){return isAdmin(s)?s.profiles.filter(p=>!p.roles.includes('admin')).map(p=>({id:p.id,name:p.name})):[]}
export function execute(s:State,c:Command):Result{
 const fail=(error:string):Result=>({state:s,error});
 if(!isAdmin(s))return fail('Acesso administrativo negado.');
 if(!Object.hasOwn(allowed,c.kind)||!allowed[c.kind].includes(c.reason))return fail('Justificativa não permitida para a operação.');
 if(!c.key||!Number.isFinite(c.now)||s.audit.some(e=>e.id===c.key))return fail('Operação inválida ou identificador já utilizado.');
 const p=s.profiles.find(p=>p.id===c.target);
 if(!p||p.id===s.actor||p.roles.includes('admin'))return fail('Alvo administrativo protegido ou inexistente.');
 if(c.kind!=='support_read'&&c.kind!=='audit_read'&&p.status!=='active')return fail('Perfil não está ativo.');
 let next=p;
 switch(c.kind){
 case 'grant_role':
  if(c.role!=='tutor'&&c.role!=='caregiver')return fail('Papel não permitido.');
  if(p.roles.includes(c.role))return fail('Papel já atribuído.');
  next={...p,roles:[...p.roles,c.role],...(c.role==='caregiver'&&!p.review?{review:'pending' as const}:{})};break;
 case 'revoke_role':
  if((c.role!=='tutor'&&c.role!=='caregiver')||!p.roles.includes(c.role))return fail('Papel não permitido ou ausente.');
  next={...p,roles:p.roles.filter(r=>r!==c.role),...(c.role==='caregiver'?{review:'suspended' as const}:{})};break;
 case 'review_caregiver':
  if(!p.roles.includes('caregiver')||!['approved','rejected','suspended'].includes(c.review))return fail('Revisão não permitida.');
  if(p.review===c.review)return fail('Revisão já registrada.');
  next={...p,review:c.review};break;
 case 'suspend_profile':
  next={...p,status:'suspended'};break;
 case 'support_read':case 'audit_read':break;
 }
 const audit:Audit={id:c.key,actor:s.actor,target:p.id,action:c.kind,reason:c.reason,at:c.now,result:'ok'};
 const state={...s,profiles:s.profiles.map(x=>x.id===p.id?next:x),audit:[...s.audit,audit]};
 // No mutation of reservations on suspension/revocation. Return only scoped snapshots.
 return {state,...(c.kind==='support_read'?{profile:{...next,roles:[...next.roles]}}:{}),...(c.kind==='audit_read'?{events:state.audit.filter(e=>e.target===p.id).map(e=>({...e}))}:{})};
}

// One synchronous transaction queue per demo session. No stale render snapshot
// is used as the source for subsequent commands, including audited reads.
export function createAdminStore(seed:State=initialState()){
 let current=seed;
 return {snapshot:()=>current,dispatch:(command:Command):Result=>{
  const result=execute(current,command);
  if(!result.error)current=result.state;
  return result;
 }};
}
