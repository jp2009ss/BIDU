// Local fixtures only. The backend must enforce all real authorization and locking.
export type Status='requested'|'accepted'|'rejected'|'cancelled'|'in_progress'|'completed'|'expired'|'no_show'|'interrupted';
export type Review='pending'|'approved'|'rejected'|'suspended';
export type Slot={id:string;start:number;end:number};
export type Walk={id:string;caregiver:string;tutor:string;tutorActive:boolean;start:number;end:number;status:Status;version:number;petCount:number;pets:{name:string;size:string;notes:string}[];started?:number;events:{status:Status;at:number;version:number}[]};
export type State={actor:string;active:boolean;role:boolean;review:Review;bio:string;slots:Slot[];walks:Walk[];notices:{id:string;text:string;read:boolean}[]};
export type Action={type:'bio';bio:string}|{type:'slot';slot:Slot;now:number}|{type:'remove';id:string;now:number}|{type:'transition';id:string;to:Status;version:number;now:number}|{type:'read';id:string};
export const labels:Record<Status,string>={requested:'Solicitado',accepted:'Aceito',rejected:'Recusado',cancelled:'Cancelado',in_progress:'Em andamento',completed:'Concluído',expired:'Expirado',no_show:'Não compareceu',interrupted:'Interrompido'};
const H=3600000;
export function initialState(now=Date.now()):State{
 const make=(id:string,start:number,end:number,status:Status,version:number,caregiver='carer-a'):Walk=>({id,caregiver,tutor:'fixture-'+id,tutorActive:true,start,end,status,version,petCount:1,pets:[{name:'Luna',size:'Médio',notes:'Guia curta (exemplo)'}],events:[{status:'requested',at:start-2*H,version:1},...(version>=2?[{status:'accepted' as const,at:start-H,version:2}]:[]),...(version>=3?[{status:'in_progress' as const,at:start,version:3}]:[]),...(version>=4?[{status:'completed' as const,at:end,version:4}]:[])]});
 return {actor:'carer-a',active:true,role:true,review:'approved',bio:'Cuidador fictício de cães.',slots:[{id:'slot-current',start:now-H,end:now+H},{id:'slot-next',start:now+2*H,end:now+5*H}],walks:[make('walk-a',now+2*H,now+3*H,'requested',1),make('walk-b',now+2.5*H,now+3.5*H,'requested',1),make('walk-now',now-H/2,now+H/2,'accepted',2),make('walk-old',now-48*H,now-47*H,'completed',4),make('other',now+3*H,now+4*H,'requested',1,'carer-b')],notices:[{id:'welcome',text:'Bem-vindo à área demonstrativa do cuidador.',read:false}]};
}
export const overlap=(a:Slot|Walk,b:Slot|Walk)=>a.start<b.end&&b.start<a.end;
const reserved=(w:Walk)=>w.status==='accepted'||w.status==='in_progress';
const covers=(s:Slot,w:Walk)=>s.start<=w.start&&s.end>=w.end;
const participants=(w:Walk)=>[w.tutor,w.caregiver];
const shares=(a:Walk,b:Walk)=>participants(a).some(id=>participants(b).includes(id));
export function visibleWalks(s:State){
 if(!s.active||!s.role)return [];
 return s.walks.filter(w=>w.caregiver===s.actor).map(w=>({id:w.id,start:w.start,end:w.end,status:w.status,version:w.version,petCount:w.petCount,pets:w.status==='accepted'||w.status==='in_progress'?w.pets.map(p=>({...p})):[],events:w.events.map(e=>({...e}))}));
}
export function apply(s:State,a:Action):{state:State;error?:string}{
 const fail=(error:string)=>({state:s,error}),ok=(state:State)=>({state});
 if(!s.active||!s.role)return fail('Perfil inativo ou papel revogado.');
 if(a.type==='bio'){if(a.bio.trim().length>500)return fail('Biografia limitada a 500 caracteres.');return ok({...s,bio:a.bio.trim()});}
 if(a.type==='read')return ok({...s,notices:s.notices.map(n=>n.id===a.id?{...n,read:true}:n)});
 if(a.type==='slot'||a.type==='remove'){
  const slots=a.type==='slot'?s.slots.filter(x=>x.id!==a.slot.id).concat(a.slot):s.slots.filter(x=>x.id!==a.id);
  if(a.type==='slot'&&(!Number.isFinite(a.slot.start)||!Number.isFinite(a.slot.end)||a.slot.start<=a.now||a.slot.end<=a.slot.start))return fail('Informe um intervalo futuro válido.');
  if(slots.some((x,i)=>slots.some((y,j)=>i!==j&&overlap(x,y))))return fail('Horários sobrepostos.');
  if(s.walks.some(w=>w.caregiver===s.actor&&reserved(w)&&!slots.some(x=>covers(x,w))))return fail('O horário deve cobrir os passeios aceitos ou em andamento.');
  return ok({...s,slots});
 }
 const w=s.walks.find(x=>x.id===a.id&&x.caregiver===s.actor);
 if(!w)return fail('Passeio não designado.');
 if(w.version!==a.version)return fail('Versão desatualizada.');
 if(!Number.isFinite(a.now))return fail('Horário inválido.');
 const approved=s.review==='approved';
 const early=a.now<w.start;
 const valid=(w.status==='requested'&&early&&((a.to==='accepted'&&approved&&w.tutorActive)||a.to==='rejected'))||(w.status==='accepted'&&((a.to==='cancelled'&&early)||(a.to==='in_progress'&&approved&&w.tutorActive&&a.now>=w.start&&a.now<w.end)))||(w.status==='in_progress'&&a.to==='completed'&&approved&&w.started!==undefined&&a.now>=w.started);
 if(!valid)return fail('Transição não permitida neste estado ou horário.');
 if(a.to==='accepted'&&(!s.slots.some(x=>covers(x,w))||s.walks.some(x=>x.id!==w.id&&reserved(x)&&shares(x,w)&&overlap(x,w))))return fail('Conflito de agenda ou disponibilidade insuficiente.');
 if(a.to==='in_progress'&&s.walks.some(x=>x.id!==w.id&&x.status==='in_progress'&&shares(x,w)))return fail('Já existe um passeio em andamento.');
 const version=w.version+1;
 const updated:Walk={...w,status:a.to,version,started:a.to==='in_progress'?a.now:w.started,events:[...w.events,{status:a.to,at:a.now,version}]};
 return ok({...s,walks:s.walks.map(x=>x.id===w.id?updated:x),notices:[{id:w.id+'-'+version,text:'Passeio fictício '+labels[a.to].toLowerCase()+'.',read:false},...s.notices]});
}
