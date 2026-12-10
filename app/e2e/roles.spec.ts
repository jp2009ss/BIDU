import {test,expect} from '@playwright/test';
import type {Page} from '@playwright/test';
const base='http://127.0.0.1:4173/';
const requests=new WeakMap<Page,string[]>();
test.beforeEach(async({page})=>{
 const external:string[]=[];requests.set(page,external);
 page.on('request',r=>{if(!r.url().startsWith(base))external.push(r.url())});
 await page.route('**/*',r=>r.request().url().startsWith(base)?r.continue():r.abort());
});
test.afterEach(async({page})=>expect(requests.get(page)).toEqual([]));
async function login(page:Page,role:'tutor'|'caregiver'){
 await page.goto('/#/entrar');
 await page.getByRole('button',{name:role==='tutor'?'Preencher conta fictícia':'Preencher conta de cuidador',exact:true}).click();
 await page.getByRole('button',{name:'Entrar na demonstração',exact:true}).click();
 await expect(page).toHaveURL(role==='tutor'?/#\/tutor$/:/#\/cuidador$/);
}
async function hash(page:Page,path:string){await page.evaluate(p=>{location.hash=p},path)}
const tutor= (p:Page)=>p.getByRole('navigation',{name:'Menu do tutor'});
const caregiver=(p:Page)=>p.getByRole('navigation',{name:'Menu do cuidador'});
test('anonymous deep links to both dashboards require login',async({page})=>{
 for(const path of ['/#/tutor/pets','/#/cuidador/agenda']){await page.goto(path);await expect(page).toHaveURL(/#\/entrar$/);await expect(tutor(page)).toHaveCount(0);await expect(caregiver(page)).toHaveCount(0)}
});
test('tutor denied caregiver deep links in the same live session',async({page})=>{
 await login(page,'tutor');
 for(const path of ['/cuidador/agenda','/cuidador/solicitacoes']){await hash(page,path);await expect(page).toHaveURL(/#\/tutor$/);await expect(tutor(page)).toBeVisible();await expect(caregiver(page)).toHaveCount(0)}
 await tutor(page).getByRole('link',{name:'Meus pets'}).click();await expect(page.getByRole('heading',{name:'Meus pets',exact:true})).toBeVisible();await expect(page).toHaveTitle('BIDU — Área do tutor');
});
test('caregiver denied tutor deep links in the same live session',async({page})=>{
 await login(page,'caregiver');
 for(const path of ['/tutor/pets','/tutor/historico']){await hash(page,path);await expect(page).toHaveURL(/#\/cuidador$/);await expect(caregiver(page)).toBeVisible();await expect(tutor(page)).toHaveCount(0)}
 await caregiver(page).getByRole('link',{name:'Disponibilidade'}).click();await expect(page.getByRole('heading',{name:'Disponibilidade',exact:true,level:1})).toBeVisible();await expect(page).toHaveTitle('BIDU — Área do cuidador');
});
test('switching roles after logout clears synthetic data and does not persist credentials',async({page})=>{
 await login(page,'tutor');
 await tutor(page).getByRole('link',{name:'Meus pets'}).click();
 await page.getByLabel('Nome fictício do pet').fill('Pet isolamento');
 await page.getByRole('button',{name:'Salvar pet'}).click();
 await expect(page.getByRole('heading',{name:'Pet isolamento'})).toBeVisible();
 await page.getByRole('button',{name:'Sair',exact:true}).click();await expect(page).toHaveURL(/#\/entrar$/);
 await login(page,'caregiver');await expect(tutor(page)).toHaveCount(0);
 await caregiver(page).getByRole('link',{name:'Perfil profissional'}).click();
 await page.getByLabel('Biografia fictícia').fill('Bio isolamento');
 await page.getByRole('button',{name:'Salvar biografia'}).click();
 await expect(page.getByRole('status')).toContainText('concluída');
 await page.getByRole('button',{name:'Sair',exact:true}).click();
 await login(page,'tutor');await tutor(page).getByRole('link',{name:'Meus pets'}).click();await expect(page.getByRole('heading',{name:'Pet isolamento'})).toHaveCount(0);
 await page.getByRole('button',{name:'Sair',exact:true}).click();
 await login(page,'caregiver');await caregiver(page).getByRole('link',{name:'Perfil profissional'}).click();await expect(page.getByLabel('Biografia fictícia')).not.toHaveValue('Bio isolamento');
 expect(await page.evaluate(()=>[localStorage.length,sessionStorage.length])).toEqual([0,0]);
});
test('refresh invalidates caregiver session and nested route',async({page})=>{
 await login(page,'caregiver');await caregiver(page).getByRole('link',{name:'Disponibilidade'}).click();await page.reload();await expect(page).toHaveURL(/#\/entrar$/);await expect(caregiver(page)).toHaveCount(0);
});
