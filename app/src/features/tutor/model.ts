// Demonstration only. No persistence, network calls or authorization claims.
export type Species='dog'|'cat'|'other';
export type Size='small'|'medium'|'large';
export type Pet={id:string;name:string;species:Species;size:Size};
export type Status='requested'|'accepted'|'rejected'|'expired'|'cancelled'|'in_progress'|'completed'|'no_show'|'interrupted';
export type Walk={id:string;petIds:string[];caregiverId:string;start:number;end:number;status:Status;version:number};
export type Slot={id:string;caregiverId:string;name:string;start:number;end:number};
export type Notice={id:string;text:string;read:boolean};
export type State={name:string;pets:Pet[];walks:Walk[];slots:Slot[];notices:Notice[]};
export type Action={type:'savePet';pet:Pet}|{type:'deletePet';id:string}|{type:'request';id:string;slotId:string;petIds:string[];now:number}|{type:'cancel';id:string;now:number}|{type:'read';id:string}|{type:'profile';name:string};
export type Result={state:State;error?:string};
export const speciesLabels:Record<Species,string>={dog:'Cão',cat:'Gato',other:'Outro'};
export const sizeLabels:Record<Size,string>={small:'Pequeno',medium:'Médio',large:'Grande'};
export const statusLabels:Record<Status,string>={requested:'Solicitado',accepted:'Aceito',rejected:'Recusado',expired:'Expirado',cancelled:'Cancelado',in_progress:'Em andamento',completed:'Concluído',no_show:'Não compareceu',interrupted:'Interrompido'};
const H=3600000;
export function initialState(now=Date.now()):State {
 const start=new Date(now);start.setDate(start.getDate()+1);start.setHours(9,0,0,0);
 return {name:'Tutor exemplo',pets:[{id:'pet-luna',name:'Luna',species:'dog',size:'medium'},{id:'pet-mimi',name:'Mimi',species:'cat',size:'small'}],
 slots:[{id:'slot-a',caregiverId:'carer-a',name:'Cuidador exemplo A',start:+start,end:+start+H},{id:'slot-b',caregiverId:'carer-b',name:'Cuidador exemplo B',start:+start+2*H,end:+start+3*H}],
 walks:[{id:'walk-history',petIds:['pet-luna'],caregiverId:'carer-a',start:now-48*H,end:now-47*H,status:'completed',version:4}],
 notices:[{id:'welcome',text:'Bem-vindo à demonstração do BIDU.',read:false}]};
}
export function canCancel(w:Walk,now:number){return (w.status==='requested'||w.status==='accepted')&&now<w.start;}
export function formatTime(value:number){return new Intl.DateTimeFormat('pt-BR',{dateStyle:'short',timeStyle:'short'}).format(value);}
export function apply(s:State,a:Action):Result{
 const fail=(error:string)=>({state:s,error});
 const ok=(state:State)=>({state});
 switch(a.type){
 case 'savePet':{
  const p={...a.pet,name:a.pet.name.trim()};
  if(p.name.length<2||p.name.length>80||!Object.hasOwn(speciesLabels,p.species)||!Object.hasOwn(sizeLabels,p.size))return fail('Confira nome, espécie e porte.');
  const old=s.pets.find(x=>x.id===p.id);
  if(old&&old.species!==p.species&&s.walks.some(w=>w.petIds.includes(p.id)))return fail('A espécie de um pet com histórico não pode ser alterada.');
  return ok({...s,pets:old?s.pets.map(x=>x.id===p.id?p:x):[...s.pets,p]});
 }
 case 'deletePet':
  if(s.walks.some(w=>w.petIds.includes(a.id)))return fail('Pets vinculados a passeios não podem ser excluídos.');
  return ok({...s,pets:s.pets.filter(p=>p.id!==a.id)});
 case 'request':{
  const slot=s.slots.find(x=>x.id===a.slotId);
  if(!slot||slot.start<=a.now||slot.end<=slot.start)return fail('Selecione um horário futuro disponível.');
  if(!a.petIds.length||new Set(a.petIds).size!==a.petIds.length||a.petIds.some(id=>!s.pets.some(p=>p.id===id&&p.species==='dog')))return fail('Selecione pelo menos um cão próprio, sem duplicatas.');
  if(s.walks.some(w=>w.id===a.id))return fail('Identificador de solicitação já utilizado.');
  const w:Walk={id:a.id,petIds:[...a.petIds],caregiverId:slot.caregiverId,start:slot.start,end:slot.end,status:'requested',version:1};
  return ok({...s,walks:[...s.walks,w],notices:[{id:'request-'+w.id,text:'Solicitação fictícia registrada; aguarda aceite do cuidador.',read:false},...s.notices]});
 }
 case 'cancel':{
  const w=s.walks.find(x=>x.id===a.id);
  if(!w||!canCancel(w,a.now))return fail('Este passeio não pode ser cancelado pelo tutor.');
  return ok({...s,walks:s.walks.map(x=>x.id===a.id?{...x,status:'cancelled',version:x.version+1}:x),notices:[{id:'cancel-'+w.id,text:'Passeio fictício cancelado.',read:false},...s.notices]});
 }
 case 'read':return ok({...s,notices:s.notices.map(n=>n.id===a.id?{...n,read:true}:n)});
 case 'profile':{
  const name=a.name.trim();if(name.length<2||name.length>120)return fail('Informe um nome fictício de 2 a 120 caracteres.');
  return ok({...s,name});
 }
 }
}
