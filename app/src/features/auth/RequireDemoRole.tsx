import type {ReactNode} from 'react';
import {Navigate} from 'react-router-dom';
import {useDemoSession} from './Session';
import {demoHome} from './roleRoutes';
import type {SessionRole} from './validation';
// Demonstration guard only; real authorization must be enforced by RLS/RPC.
export function RequireDemoRole({role,children}:{role:SessionRole;children:ReactNode}){
 const {session}=useDemoSession();
 if(!session)return <Navigate to="/entrar" replace/>;
 if(session.role!==role)return <Navigate to={demoHome(session.role)} replace/>;
 return <>{children}</>;
}
