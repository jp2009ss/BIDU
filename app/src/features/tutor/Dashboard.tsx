import { Link,Navigate } from 'react-router-dom';
import { useDemoSession } from '../auth/Session';
import { tutorPreview as data } from '../../mocks/tutor';
export function Dashboard(){
  const {session,logout}=useDemoSession();
  if(session?.role!=='tutor')return <Navigate to={session?'/cuidador':'/entrar'} replace/>;
  return <section><div className="flex flex-wrap items-start justify-between gap-4"><div><p className="muted">ÁREA DO TUTOR · DEMONSTRAÇÃO</p><h1 className="mt-2 text-3xl sm:text-4xl font-extrabold">Olá, {session.name}!</h1><p className="mt-2 text-muted">Veja como será acompanhar seus passeios.</p></div><button type="button" onClick={logout} className="action secondary">Sair</button></div>
  <div className="mt-8 grid gap-4 sm:grid-cols-2"><article className="panel"><p className="muted">MEU PET</p><h2 className="mt-2 text-2xl font-bold">{data.pet}</h2><p>{data.species} · {data.size}</p></article><article className="panel"><p className="muted">PRÓXIMO PASSEIO FICTÍCIO</p><h2 className="mt-2 text-xl font-bold">{data.walk}</h2><p className="mt-2">{data.time}</p><p className="mt-2 font-semibold">{data.status}</p></article></div><div className="mt-6 panel"><h2 className="font-bold text-xl">Agendamentos ainda indisponíveis</h2><p className="mt-2 text-muted">Esta tela não cria passeios nem consulta o banco. <Link to="/">Voltar ao início</Link>.</p></div></section>;
}
