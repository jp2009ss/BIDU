import { test, expect } from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';
import type { Page } from '@playwright/test';

const base = 'http://127.0.0.1:4173';
test.beforeEach(async ({ page }) => {
  // No external requests even in tests; assert runtime has no remote dependencies.
  const unexpected: string[] = [];
  page.on('request', r => { if (!r.url().startsWith(base + '/')) unexpected.push(r.url()); });
  await page.route('**/*', async route => {
    if (route.request().url().startsWith(base + '/')) await route.continue();
    else await route.abort();
  });
  page.on('close', () => { /* no telemetry or persistent state */ });
  // Keep the check on the page object for afterEach.
  external.set(page, unexpected);
});
const external = new WeakMap<Page,string[]>();
test.afterEach(async ({page})=>expect(external.get(page)).toEqual([]));
async function login(page: Page) {
  await page.goto('/#/entrar');
  await page.getByRole('button',{name:'Preencher conta fictícia'}).click();
  await page.getByRole('button',{name:'Entrar na demonstração'}).click();
  await expect(page).toHaveURL(/#\/tutor$/);
}
test('valid fixture login and logout',async ({page})=>{
  await login(page);
  await expect(page.getByRole('heading',{name:'Olá, Tutor exemplo!'})).toBeVisible();
  await expect(page.getByRole('heading',{name:'Luna'})).toBeVisible();
  await page.getByRole('button',{name:'Sair',exact:true}).click();
  await expect(page).toHaveURL(/#\/entrar$/);
});
test('wrong demo credentials rejected and password cleared',async ({page})=>{
  await page.goto('/#/entrar');
  await page.getByLabel('E-mail fictício').fill('tutor@example.invalid');
  await page.getByLabel('Senha de demonstração',{exact:true}).fill('wrong-fixture');
  await page.getByRole('button',{name:'Entrar na demonstração'}).click();
  await expect(page.getByRole('alert')).toContainText('credenciais fictícias');
  await expect(page.getByLabel('Senha de demonstração',{exact:true})).toHaveValue('');
});
test('password visibility toggle',async ({page})=>{
  await page.goto('/#/entrar');
  const password=page.getByLabel('Senha de demonstração',{exact:true});
  await expect(password).toHaveAttribute('type','password');
  await page.getByRole('button',{name:'Mostrar',exact:true}).click();
  await expect(password).toHaveAttribute('type','text');
  await page.getByRole('button',{name:'Ocultar',exact:true}).click();
  await expect(password).toHaveAttribute('type','password');
});
test('protected route rejects unauthenticated visitor',async ({page})=>{
  await page.goto('/#/tutor');
  await expect(page).toHaveURL(/#\/entrar$/);
});
test('refresh destroys synthetic session without storage',async ({page})=>{
  await login(page);
  expect(await page.evaluate(()=>[localStorage.length,sessionStorage.length])).toEqual([0,0]);
  await page.reload();
  await expect(page).toHaveURL(/#\/entrar$/);
});
test('registration accepts synthetic fixture and does not create session',async ({page})=>{
  await page.goto('/#/cadastro');
  await page.getByRole('button',{name:'Preencher dados fictícios'}).click();
  await page.getByRole('combobox').selectOption('caregiver');
  await page.getByRole('checkbox').check();
  await page.getByRole('button',{name:'Simular cadastro',exact:true}).click();
  await expect(page.getByRole('status')).toContainText('Nenhuma conta foi criada');
  await page.goto('/#/tutor');
  await expect(page).toHaveURL(/#\/entrar$/);
});
test('registration rejects non-fixture domain and offers no admin option',async ({page})=>{
  await page.goto('/#/cadastro');
  await page.getByRole('button',{name:'Preencher dados fictícios'}).click();
  await page.getByLabel('E-mail fictício').fill('fixture@example.com');
  await page.getByRole('checkbox').check();
  await page.getByRole('button',{name:'Simular cadastro',exact:true}).click();
  await expect(page.getByRole('alert')).toContainText('@example.invalid');
  await expect(page.getByRole('combobox').locator('option')).toHaveCount(2);
});
test('registration requires explicit simulation acknowledgement',async ({page})=>{
  await page.goto('/#/cadastro');
  await page.getByRole('button',{name:'Preencher dados fictícios'}).click();
  await page.getByRole('button',{name:'Simular cadastro',exact:true}).click();
  await expect(page.getByRole('checkbox')).toBeFocused();
  await expect(page.getByText('Simulação concluída')).toHaveCount(0);
});
test('navigation and not-found route',async ({page})=>{
  await page.goto('/');
  await page.getByRole('link',{name:'Experimentar acesso'}).click();
  await expect(page.getByRole('heading',{name:'Bem-vindo de volta!'})).toBeVisible();
  await page.getByRole('navigation').getByRole('link',{name:'Cadastro',exact:true}).click();
  await expect(page).toHaveURL(/#\/cadastro$/);
  await page.getByRole('link',{name:'BIDU — início'}).click();
  await expect(page.getByRole('heading',{name:/Mais passeios/})).toBeVisible();
  await page.goto('/#/missing');
  await expect(page.getByRole('heading',{name:'Página não encontrada'})).toBeVisible();
});
test('keyboard skip link moves focus to main without breaking hash route',async ({page})=>{
  await page.goto('/#/entrar');
  await page.getByRole('link',{name:'Ir ao conteúdo'}).focus();
  await page.keyboard.press('Enter');
  await expect(page.locator('main')).toBeFocused();
  await expect(page).toHaveURL(/#\/entrar$/);
});
for (const width of [320,375,768,1280]) {
  test('no horizontal overflow at '+width+'px',async ({page})=>{
    await page.setViewportSize({width,height:900});
    for(const path of ['/#/','/#/entrar','/#/cadastro']){
      await page.goto(path);
      await expect(page.locator('main h1')).toBeVisible();
      expect(await page.evaluate(()=>document.documentElement.scrollWidth)).toBeLessThanOrEqual(width);
    }
    await login(page);
    expect(await page.evaluate(()=>document.documentElement.scrollWidth)).toBeLessThanOrEqual(width);
  });
}
for(const theme of ['light','dark'] as const){
  test('WCAG A/AA automated checks in '+theme,async ({page})=>{
    await page.emulateMedia({colorScheme:theme,reducedMotion:'reduce'});
    for(const path of ['/#/','/#/entrar','/#/cadastro']){
      await page.goto(path);
      await expect(page.locator('html')).toHaveAttribute('data-theme',theme);
      await expect(page.locator('main h1')).toBeVisible();
      const result=await new AxeBuilder({page}).withTags(['wcag2a','wcag2aa','wcag21a','wcag21aa']).analyze();
      expect(result.violations,JSON.stringify(result.violations.map(v=>({id:v.id,nodes:v.nodes.map(n=>n.target)})))).toEqual([]);
    }
    await login(page);
    expect((await new AxeBuilder({page}).withTags(['wcag2a','wcag2aa','wcag21a','wcag21aa']).analyze()).violations).toEqual([]);
  });
}
test('theme toggle and system reduced motion',async ({page})=>{
  await page.emulateMedia({colorScheme:'light',reducedMotion:'reduce'});
  await page.goto('/');
  await page.getByRole('button',{name:'Tema escuro'}).click();
  await expect(page.locator('html')).toHaveAttribute('data-theme','dark');
  await expect(page.getByRole('button',{name:'Tema claro'})).toHaveAttribute('aria-pressed','true');
  await page.getByRole('button',{name:'Tema claro'}).click();
  await expect(page.locator('html')).toHaveAttribute('data-theme','light');
});

for (const theme of ['light','dark'] as const) {
  test('text link affordance and keyboard navigation in '+theme, async ({page}) => {
    await page.emulateMedia({colorScheme:theme});
    await page.goto('/#/entrar');
    await expect(page.locator('html')).toHaveAttribute('data-theme',theme);
    const link=page.getByRole('link',{name:'Simular cadastro',exact:true});
    await expect(link).toHaveCSS('text-decoration-line','underline');
    await link.focus();
    await expect(link).toBeFocused();
    await page.keyboard.press('Enter');
    await expect(page).toHaveURL(/#\/cadastro$/);
    await page.goto('/');
    await expect(page.getByRole('link',{name:'Experimentar acesso'})).toHaveCSS('text-decoration-line','none');
  });
}
