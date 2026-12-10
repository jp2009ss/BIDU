import { useState } from 'react';
import type { FormEvent } from 'react';
import { Link,useNavigate } from 'react-router-dom';
import { DEMO_EMAIL,CAREGIVER_EMAIL,ADMIN_EMAIL,DEMO_PASSWORD,demoSessionRole } from './validation';
import { useDemoSession } from './Session';
import {demoHome} from './roleRoutes';
export function Login(){
  const [email,setEmail]=useState(''),[password,setPassword]=useState(''),[show,setShow]=useState(false),[error,setError]=useState('');
  const navigate=useNavigate();const {login}=useDemoSession();
  function submit(e:FormEvent<HTMLFormElement>){e.preventDefault();const role=demoSessionRole(email,password);if(!role){setError('Use as credenciais fictícias indicadas abaixo.');setPassword('');return;}setPassword('');setError('');login(role);navigate(demoHome(role),{replace:true});}
  return <section className="mx-auto max-w-lg panel"><p className="muted">ACESSO DE DEMONSTRAÇÃO</p><h1 className="mt-2 text-3xl font-extrabold">Bem-vindo de volta!</h1><p className="mt-3 text-muted">Experimente a área do tutor, cuidador ou administrador com uma conta fictícia. Não use sua senha real.</p>
    <form className="mt-7 grid gap-5" onSubmit={submit}>
      <label className="label" htmlFor="email">E-mail fictício<input className="mt-2" id="email" type="email" autoComplete="off" maxLength={120} required value={email} onChange={e=>setEmail(e.target.value)} /></label>
      <div><label className="label" htmlFor="password">Senha de demonstração</label><div className="mt-2 flex flex-wrap gap-2 sm:flex-nowrap"><input className="flex-1 min-w-0" id="password" type={show?'text':'password'} autoComplete="off" maxLength={64} required value={password} onChange={e=>setPassword(e.target.value)}/><button type="button" className="action secondary" aria-pressed={show} onClick={()=>setShow(v=>!v)}>{show?'Ocultar':'Mostrar'}</button></div></div>
      {error&&<p role="alert" className="font-semibold">{error}</p>}
      <button className="action primary" type="submit">Entrar na demonstração</button>
      <button className="action secondary" type="button" onClick={()=>{setEmail(DEMO_EMAIL);setPassword(DEMO_PASSWORD);setError('')}}>Preencher conta fictícia</button>
          <button className="action secondary" type="button" onClick={()=>{setEmail(CAREGIVER_EMAIL);setPassword(DEMO_PASSWORD);setError('')}}>Preencher conta de cuidador</button>
      <button className="action secondary" type="button" onClick={()=>{setEmail(ADMIN_EMAIL);setPassword(DEMO_PASSWORD);setError('')}}>Preencher conta administrativa</button>
    </form><p className="mt-5 muted">Conta: {DEMO_EMAIL} · Senha: {DEMO_PASSWORD}</p><p className="mt-4 text-sm">Ainda não conhece o BIDU? <Link to="/cadastro">Simular cadastro</Link></p>
  </section>;
}
