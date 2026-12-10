import {test,expect} from '@playwright/test';
import type {Page} from '@playwright/test';
const menus={tutor:'Menu do tutor',caregiver:'Menu do cuidador',admin:'Menu administrativo'};
const routes={tutor:'/tutor',caregiver:'/cuidador',admin:'/admin'};
const buttons={tutor:'Preencher conta fictícia',caregiver:'Preencher conta de cuidador',admin:'Preencher conta administrativa'};
type Role=keyof typeof routes;
async function login(p:Page,role:Role){await p.goto('/#/entrar');await p.getByRole('button',{name:buttons[role],exact:true}).click();await p.getByRole('button',{name:'Entrar na demonstração',exact:true}).click();await expect(p).toHaveURL(new RegExp('#'+routes[role]+'$'))}
test.beforeEach(async({page})=>{await page.route('**/*',r=>r.request().url().startsWith('http://127.0.0.1:4173/')?r.continue():r.abort())});
for(const role of ['tutor','caregiver','admin'] as const)test(role+' cannot enter either other role in same session',async({page})=>{
 await login(page,role);
 for(const other of ['tutor','caregiver','admin'] as const){if(other===role)continue;await page.evaluate(path=>{location.hash=path},routes[other]+'/historico');await expect(page).toHaveURL(new RegExp('#'+routes[role]+'$'));await expect(page.getByRole('navigation',{name:menus[role]})).toBeVisible();await expect(page.getByRole('navigation',{name:menus[other]})).toHaveCount(0)}
});
test('anonymous administrative deep link denied; admin logout removes access',async({page})=>{await page.goto('/#/admin/auditoria');await expect(page).toHaveURL(/#\/entrar$/);await login(page,'admin');await page.getByRole('navigation',{name:menus.admin}).getByRole('link',{name:'Auditoria',exact:true}).click();await expect(page).toHaveTitle('BIDU — Área administrativa');await page.getByRole('button',{name:'Sair',exact:true}).click();await expect(page).toHaveURL(/#\/entrar$/);await login(page,'caregiver');await page.evaluate(()=>{location.hash='/admin/auditoria'});await expect(page).toHaveURL(/#\/cuidador$/);await expect(page.getByRole('navigation',{name:menus.admin})).toHaveCount(0)});
