import { createContext,useContext,useState } from 'react';
import type { ReactNode } from 'react';
import type { SessionRole } from './validation';
type DemoSession={name:string;role:SessionRole};
type State={session:DemoSession|null;login:(role:SessionRole)=>void;logout:()=>void};
const Context=createContext<State|null>(null);
export function DemoSessionProvider({children}:{children:ReactNode}){
  const [session,setSession]=useState<DemoSession|null>(null);
  return <Context.Provider value={{session,login:role=>setSession({name:role==='tutor'?'Tutor exemplo':'Administrador exemplo',role}),logout:()=>setSession(null)}}>{children}</Context.Provider>;
}
export function useDemoSession(){const value=useContext(Context);if(!value)throw new Error('Demo context unavailable');return value;}
