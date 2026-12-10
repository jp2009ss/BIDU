import {createContext,useContext,useRef,useState} from 'react';
import type {ReactNode} from 'react';
import type {SessionRole} from './validation';
import {createAdminStore,initialState} from '../admin/model';
import type {State as AdminState,Command,Result} from '../admin/model';
type DemoSession={name:string;role:SessionRole};
type State={session:DemoSession|null;login:(role:SessionRole)=>void;logout:()=>void;adminState:AdminState|null;dispatchAdmin:(command:Command)=>Result};
const Context=createContext<State|null>(null);
export function DemoSessionProvider({children}:{children:ReactNode}){
 const [session,setSession]=useState<DemoSession|null>(null);
 const [adminState,setAdminState]=useState<AdminState|null>(null);
 const store=useRef<ReturnType<typeof createAdminStore>|null>(null);
 function login(role:SessionRole){
  store.current=role==='admin'?createAdminStore():null;
  setAdminState(store.current?.snapshot()??null);
  setSession({name:({tutor:'Tutor exemplo',caregiver:'Cuidador exemplo',admin:'Administrador exemplo'} as const)[role],role});
 }
 function logout(){store.current=null;setAdminState(null);setSession(null)}
 function dispatchAdmin(command:Command):Result{
  if(!store.current||session?.role!=='admin')return {state:initialState(),error:'Sessão administrativa indisponível.'};
  const result=store.current.dispatch(command);
  if(!result.error)setAdminState(result.state);
  return result;
 }
 return <Context.Provider value={{session,login,logout,adminState,dispatchAdmin}}>{children}</Context.Provider>;
}
export function useDemoSession(){const value=useContext(Context);if(!value)throw new Error('Demo context unavailable');return value;}
