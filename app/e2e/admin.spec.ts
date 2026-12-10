import {test,expect} from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';
import type {Page} from '@playwright/test';
const nav=(p:Page)=>p.getByRole('navigation',{name:'Menu administrativo'});
async function login(p:Page){await p.goto('/#/entrar');await p.getByRole('button',{name:'Preencher conta administrativa'}).click();await p.getByRole('button',{name:'Entrar na demonstração'}).click();await expect(p).toHaveURL(/#\/admin$/)}
test.beforeEach(async({page})=>{await page.route('**/*',r=>r.request().url().startsWith('http://127.0.0.1:4173/')?r.continue():r.abort());await login(page)});
// Wait for the committed destination before interacting with shared labels.
const destinations:Record<string,[string,string]>={'Usuários':['usuarios','Gerenciamento de usuários'],'Cuidadores':['cuidadores','Revisão de cuidadores'],'Permissões':['permissoes','Controle de permissões'],'Auditoria':['auditoria','Auditoria administrativa']};
async function openSection(p:Page,menu:string){
 const [path,heading]=destinations[menu]!;
 await nav(p).getByRole('link',{name:menu,exact:true}).click();
 await expect(p).toHaveURL(new RegExp('#/admin/'+path+'p:Page,menu:string,target:string,op:string,reason:string){await openSection(p,menu);await p.getByLabel('Perfil alvo').selectOption(target);await expect(p.getByLabel('Perfil alvo')).toHaveValue(target);await p.getByLabel('Operação').selectOption(op);await expect(p.getByLabel('Operação')).toHaveValue(op);await p.getByLabel('Justificativa').selectOption(reason);await expect(p.getByLabel('Justificativa')).toHaveValue(reason);await expect(p.getByRole('button',{name:'Revisar operação'})).toBeEnabled();await p.getByRole('button',{name:'Revisar operação'}).click();await p.getByRole('button',{name:'Confirmar operação'}).click()}
test('approval and audited support read',async({page})=>{await operation(page,'Cuidadores','carer-a','approved','caregiver_review');await expect(page.getByRole('status')).toContainText('registrada');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Revisão: Aprovado')).toBeVisible()});
test('suspension and scoped audit',async({page})=>{await operation(page,'Usuários','carer-b','suspend_profile','security_incident');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Situação: Suspenso')).toBeVisible();await openSection(page,'Auditoria');await page.getByLabel('Perfil alvo').selectOption('carer-b');await expect(page.getByLabel('Perfil alvo')).toHaveValue('carer-b');await page.getByLabel('Justificativa').selectOption('audit_review');await page.getByRole('button',{name:'Consultar auditoria'}).click();await expect(page.getByRole('heading',{name:'Suspender perfil'})).toBeVisible()});
test('grant and revoke only operational permissions',async({page})=>{await operation(page,'Permissões','carer-a','grant_tutor','role_assignment');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Papéis: Cuidador, Tutor')).toBeVisible();await operation(page,'Permissões','carer-a','revoke_tutor','role_revocation');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Papéis: Cuidador',{exact:true})).toBeVisible();await expect(page.getByLabel('Operação').locator('option')).toHaveCount(5)});
test('confirmation and justification mandatory, admin not selectable',async({page})=>{await nav(page).getByRole('link',{name:'Usuários'}).click();await expect(page.getByLabel('Perfil alvo').locator('option[value="admin-demo"]')).toHaveCount(0);await page.getByLabel('Perfil alvo').selectOption('tutor-a');await page.getByLabel('Operação').selectOption('suspend_profile');await expect(page.getByRole('button',{name:'Revisar operação'})).toBeDisabled();await page.getByLabel('Justificativa').selectOption('security_incident');await page.getByRole('button',{name:'Revisar operação'}).click();await page.getByRole('button',{name:'Voltar',exact:true}).click();await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Situação: Ativo')).toBeVisible()});
test('logout and role guard',async({page})=>{await page.getByRole('button',{name:'Sair',exact:true}).click();await page.goto('/#/admin/auditoria');await expect(page).toHaveURL(/#\/entrar$/);await page.getByRole('button',{name:'Preencher conta fictícia',exact:true}).click();await page.getByRole('button',{name:'Entrar na demonstração'}).click();await page.goto('/#/admin');await expect(page).toHaveURL(/#\/tutor$/)});
test('refresh destroys simulated audit and session',async({page})=>{await operation(page,'Usuários','tutor-a','suspend_profile','security_incident');await page.reload();await expect(page).toHaveURL(/#\/entrar$/);await login(page);await nav(page).getByRole('link',{name:'Usuários'}).click();await page.getByLabel('Perfil alvo').selectOption('tutor-a');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Situação: Ativo')).toBeVisible();expect(await page.evaluate(()=>[localStorage.length,sessionStorage.length])).toEqual([0,0])});
for(const width of [320,768,1280])test('admin responsive '+width,async({page})=>{await page.setViewportSize({width,height:900});for(const label of ['Visão geral','Usuários','Cuidadores','Permissões','Auditoria']){await nav(page).getByRole('link',{name:label,exact:true}).click();await expect(page.locator('main h1')).toBeVisible();expect(await page.evaluate(()=>document.documentElement.scrollWidth)).toBeLessThanOrEqual(width)}});
for(const theme of ['light','dark'])test('admin accessibility '+theme,async({page})=>{const toggle=page.getByRole('button',{name:theme==='dark'?'Tema escuro':'Tema claro'});if(await toggle.count())await toggle.click();for(const label of ['Visão geral','Usuários','Cuidadores','Permissões','Auditoria']){await nav(page).getByRole('link',{name:label,exact:true}).click();expect((await new AxeBuilder({page}).withTags(['wcag2a','wcag2aa','wcag21a','wcag21aa']).analyze()).violations).toEqual([])}});

async function audit(p:Page,target:string){
 await openSection(p,'Auditoria');
 await p.getByLabel('Perfil alvo').selectOption(target);
 await expect(p.getByLabel('Perfil alvo')).toHaveValue(target);
 await p.getByLabel('Justificativa').selectOption('audit_review');
 await expect(p.getByLabel('Justificativa')).toHaveValue('audit_review');
 await expect(p.getByRole('button',{name:'Consultar auditoria'})).toBeEnabled();
 await p.getByRole('button',{name:'Consultar auditoria'}).click();
 await expect(p.getByRole('status')).toContainText('registrada');
 return p.getByRole('region',{name:'Eventos do perfil consultado'});
}
test('audit survives route navigation and includes suspension and both reads',async({page})=>{
 await operation(page,'Usuários','carer-b','suspend_profile','security_incident');
 await expect(page.getByRole('status')).toContainText('registrada');
 await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();
 await expect(page.getByText('Situação: Suspenso')).toBeVisible();
 await nav(page).getByRole('link',{name:'Visão geral'}).click();
 const region=await audit(page,'carer-b');
 await expect(region.getByRole('heading',{name:'Suspender perfil',exact:true})).toBeVisible();
 await expect(region.getByRole('heading',{name:'Consulta de suporte',exact:true})).toBeVisible();
 await expect(region.getByRole('heading',{name:'Consulta de auditoria',exact:true})).toBeVisible();
 await expect(region.locator('article')).toHaveCount(3);
 await expect(region.getByText('Incidente de segurança · Resultado: concluído')).toBeVisible();
});
test('switching audit target clears old snapshot and excludes unrelated events',async({page})=>{
 await operation(page,'Usuários','carer-b','suspend_profile','security_incident');
 await operation(page,'Cuidadores','carer-a','approved','caregiver_review');
 const region=await audit(page,'carer-b');
 await expect(region.getByRole('heading',{name:'Suspender perfil'})).toBeVisible();
 await expect(region.getByRole('heading',{name:'Revisar cuidador'})).toHaveCount(0);
 await page.getByLabel('Perfil alvo').selectOption('carer-a');
 await expect(region).toHaveCount(0);
 await page.getByRole('button',{name:'Consultar auditoria'}).click();
 await expect(region.getByRole('heading',{name:'Revisar cuidador'})).toBeVisible();
 await expect(region.getByRole('heading',{name:'Suspender perfil'})).toHaveCount(0);
 await expect(region.getByText(/Alvo: carer-b/)).toHaveCount(0);
});
test('logout discards prior audit and failed operations do not append',async({page})=>{
 await operation(page,'Usuários','carer-b','suspend_profile','security_incident');
 await operation(page,'Usuários','carer-b','suspend_profile','security_incident');
 await expect(page.getByRole('alert')).toContainText('não está ativo');
 let region=await audit(page,'carer-b');
 await expect(region.getByRole('heading',{name:'Suspender perfil',exact:true})).toHaveCount(1);
 await page.getByRole('button',{name:'Sair',exact:true}).click();
 await login(page);
 region=await audit(page,'carer-b');
 await expect(region.getByRole('heading',{name:'Suspender perfil',exact:true})).toHaveCount(0);
 await expect(region.locator('article')).toHaveCount(1);
 expect(await page.evaluate(()=>[localStorage.length,sessionStorage.length])).toEqual([0,0]);
});
));
 await expect(p.getByRole('heading',{name:heading,exact:true,level:1})).toBeVisible();
 console.log('ADMIN navigation committed: '+path);
}
async function operation(p:Page,menu:string,target:string,op:string,reason:string){await nav(p).getByRole('link',{name:menu,exact:true}).click();await p.getByLabel('Perfil alvo').selectOption(target);await p.getByLabel('Operação').selectOption(op);await p.getByLabel('Justificativa').selectOption(reason);await p.getByRole('button',{name:'Revisar operação'}).click();await p.getByRole('button',{name:'Confirmar operação'}).click()}
test('approval and audited support read',async({page})=>{await operation(page,'Cuidadores','carer-a','approved','caregiver_review');await expect(page.getByRole('status')).toContainText('registrada');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Revisão: Aprovado')).toBeVisible()});
test('suspension and scoped audit',async({page})=>{await operation(page,'Usuários','carer-b','suspend_profile','security_incident');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Situação: Suspenso')).toBeVisible();await nav(page).getByRole('link',{name:'Auditoria'}).click();await page.getByLabel('Perfil alvo').selectOption('carer-b');await page.getByLabel('Justificativa').selectOption('audit_review');await page.getByRole('button',{name:'Consultar auditoria'}).click();await expect(page.getByRole('heading',{name:'Suspender perfil'})).toBeVisible()});
test('grant and revoke only operational permissions',async({page})=>{await operation(page,'Permissões','carer-a','grant_tutor','role_assignment');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Papéis: Cuidador, Tutor')).toBeVisible();await operation(page,'Permissões','carer-a','revoke_tutor','role_revocation');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Papéis: Cuidador',{exact:true})).toBeVisible();await expect(page.getByLabel('Operação').locator('option')).toHaveCount(5)});
test('confirmation and justification mandatory, admin not selectable',async({page})=>{await nav(page).getByRole('link',{name:'Usuários'}).click();await expect(page.getByLabel('Perfil alvo').locator('option[value="admin-demo"]')).toHaveCount(0);await page.getByLabel('Perfil alvo').selectOption('tutor-a');await page.getByLabel('Operação').selectOption('suspend_profile');await expect(page.getByRole('button',{name:'Revisar operação'})).toBeDisabled();await page.getByLabel('Justificativa').selectOption('security_incident');await page.getByRole('button',{name:'Revisar operação'}).click();await page.getByRole('button',{name:'Voltar',exact:true}).click();await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Situação: Ativo')).toBeVisible()});
test('logout and role guard',async({page})=>{await page.getByRole('button',{name:'Sair',exact:true}).click();await page.goto('/#/admin/auditoria');await expect(page).toHaveURL(/#\/entrar$/);await page.getByRole('button',{name:'Preencher conta fictícia',exact:true}).click();await page.getByRole('button',{name:'Entrar na demonstração'}).click();await page.goto('/#/admin');await expect(page).toHaveURL(/#\/tutor$/)});
test('refresh destroys simulated audit and session',async({page})=>{await operation(page,'Usuários','tutor-a','suspend_profile','security_incident');await page.reload();await expect(page).toHaveURL(/#\/entrar$/);await login(page);await nav(page).getByRole('link',{name:'Usuários'}).click();await page.getByLabel('Perfil alvo').selectOption('tutor-a');await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();await expect(page.getByText('Situação: Ativo')).toBeVisible();expect(await page.evaluate(()=>[localStorage.length,sessionStorage.length])).toEqual([0,0])});
for(const width of [320,768,1280])test('admin responsive '+width,async({page})=>{await page.setViewportSize({width,height:900});for(const label of ['Visão geral','Usuários','Cuidadores','Permissões','Auditoria']){await nav(page).getByRole('link',{name:label,exact:true}).click();await expect(page.locator('main h1')).toBeVisible();expect(await page.evaluate(()=>document.documentElement.scrollWidth)).toBeLessThanOrEqual(width)}});
for(const theme of ['light','dark'])test('admin accessibility '+theme,async({page})=>{const toggle=page.getByRole('button',{name:theme==='dark'?'Tema escuro':'Tema claro'});if(await toggle.count())await toggle.click();for(const label of ['Visão geral','Usuários','Cuidadores','Permissões','Auditoria']){await nav(page).getByRole('link',{name:label,exact:true}).click();expect((await new AxeBuilder({page}).withTags(['wcag2a','wcag2aa','wcag21a','wcag21aa']).analyze()).violations).toEqual([])}});

async function audit(p:Page,target:string){
 await nav(p).getByRole('link',{name:'Auditoria',exact:true}).click();
 await p.getByLabel('Perfil alvo').selectOption(target);
 await p.getByLabel('Justificativa').selectOption('audit_review');
 await p.getByRole('button',{name:'Consultar auditoria'}).click();
 await expect(p.getByRole('status')).toContainText('registrada');
 return p.getByRole('region',{name:'Eventos do perfil consultado'});
}
test('audit survives route navigation and includes suspension and both reads',async({page})=>{
 await operation(page,'Usuários','carer-b','suspend_profile','security_incident');
 await expect(page.getByRole('status')).toContainText('registrada');
 await page.getByRole('button',{name:'Consultar perfil com auditoria'}).click();
 await expect(page.getByText('Situação: Suspenso')).toBeVisible();
 await nav(page).getByRole('link',{name:'Visão geral'}).click();
 const region=await audit(page,'carer-b');
 await expect(region.getByRole('heading',{name:'Suspender perfil',exact:true})).toBeVisible();
 await expect(region.getByRole('heading',{name:'Consulta de suporte',exact:true})).toBeVisible();
 await expect(region.getByRole('heading',{name:'Consulta de auditoria',exact:true})).toBeVisible();
 await expect(region.locator('article')).toHaveCount(3);
 await expect(region.getByText('Incidente de segurança · Resultado: concluído')).toBeVisible();
});
test('switching audit target clears old snapshot and excludes unrelated events',async({page})=>{
 await operation(page,'Usuários','carer-b','suspend_profile','security_incident');
 await operation(page,'Cuidadores','carer-a','approved','caregiver_review');
 const region=await audit(page,'carer-b');
 await expect(region.getByRole('heading',{name:'Suspender perfil'})).toBeVisible();
 await expect(region.getByRole('heading',{name:'Revisar cuidador'})).toHaveCount(0);
 await page.getByLabel('Perfil alvo').selectOption('carer-a');
 await expect(region).toHaveCount(0);
 await page.getByRole('button',{name:'Consultar auditoria'}).click();
 await expect(region.getByRole('heading',{name:'Revisar cuidador'})).toBeVisible();
 await expect(region.getByRole('heading',{name:'Suspender perfil'})).toHaveCount(0);
 await expect(region.getByText(/Alvo: carer-b/)).toHaveCount(0);
});
test('logout discards prior audit and failed operations do not append',async({page})=>{
 await operation(page,'Usuários','carer-b','suspend_profile','security_incident');
 await operation(page,'Usuários','carer-b','suspend_profile','security_incident');
 await expect(page.getByRole('alert')).toContainText('não está ativo');
 let region=await audit(page,'carer-b');
 await expect(region.getByRole('heading',{name:'Suspender perfil',exact:true})).toHaveCount(1);
 await page.getByRole('button',{name:'Sair',exact:true}).click();
 await login(page);
 region=await audit(page,'carer-b');
 await expect(region.getByRole('heading',{name:'Suspender perfil',exact:true})).toHaveCount(0);
 await expect(region.locator('article')).toHaveCount(1);
 expect(await page.evaluate(()=>[localStorage.length,sessionStorage.length])).toEqual([0,0]);
});

test('audit confirmation requires target and reason and repeated reads retain only scoped events',async({page})=>{
 await openSection(page,'Auditoria');const submit=page.getByRole('button',{name:'Consultar auditoria'});await expect(submit).toBeDisabled();
 await page.getByLabel('Perfil alvo').selectOption('tutor-a');await expect(submit).toBeDisabled();await page.getByLabel('Justificativa').selectOption('audit_review');await expect(submit).toBeEnabled();await submit.click();
 const region=page.getByRole('region',{name:'Eventos do perfil consultado'});await expect(region.locator('article')).toHaveCount(1);await submit.click();await expect(region.locator('article')).toHaveCount(2);await expect(region.getByText(/Alvo: tutor-a/)).toHaveCount(2);
 await page.getByLabel('Justificativa').selectOption('');await expect(region).toHaveCount(0);await expect(submit).toBeDisabled();
});
