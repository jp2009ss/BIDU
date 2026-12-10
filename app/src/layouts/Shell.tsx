import { useEffect,useState } from 'react';
import { NavLink,Outlet,useLocation } from 'react-router-dom';
import { Brand } from '../components/Brand';
export function Shell(){
  const [dark,setDark]=useState(()=>window.matchMedia('(prefers-color-scheme: dark)').matches);
  useEffect(()=>{document.documentElement.dataset.theme=dark?'dark':'light'},[dark]);
  const {pathname}=useLocation();
  useEffect(()=>{document.getElementById('main')?.focus();document.title='BIDU — '+(({'/':'Início','/entrar':'Acesso de demonstração','/cadastro':'Cadastro simulado','/tutor':'Área do tutor'} as Record<string,string>)[pathname]??(pathname.startsWith('/tutor/')?'Área do tutor':(pathname==='/cuidador'||pathname.startsWith('/cuidador/'))?'Área do cuidador':(pathname==='/admin'||pathname.startsWith('/admin/'))?'Área administrativa':'Página não encontrada'))},[pathname]);
  return <div className="min-h-screen flex flex-col">
    <a href="#main" onClick={e=>{e.preventDefault();document.getElementById('main')?.focus()}} className="sr-only focus:not-sr-only">Ir ao conteúdo</a>
    <header className="border-b border-line bg-surface"><div className="mx-auto max-w-6xl px-4 py-4 flex flex-wrap items-center justify-between gap-4"><Brand/><nav aria-label="Navegação principal" className="flex flex-wrap items-center gap-4 text-sm font-semibold"><NavLink to="/entrar">Entrar</NavLink><NavLink to="/cadastro">Cadastro</NavLink><button type="button" className="action secondary" aria-pressed={dark} onClick={()=>setDark(v=>!v)}>{dark?'Tema claro':'Tema escuro'}</button></nav></div></header>
    <div className="text-center text-sm font-semibold px-4 py-2 border-b border-line">Protótipo local · Dados fictícios · Cadastro real fechado</div>
    <main id="main" tabIndex={-1} className="flex-1 w-full max-w-6xl mx-auto px-4 py-8 sm:py-14"><Outlet/></main>
    <footer className="border-t border-line px-4 py-5 text-center muted">BIDU · Ambiente de demonstração. Nenhuma informação enviada.</footer>
  </div>;
}
