export const DEMO_EMAIL='tutor@example.invalid';
export const DEMO_PASSWORD='bidu-demo';
export type DemoRole='tutor'|'caregiver';
export function validDemoLogin(email:string,password:string):boolean {
  return email.trim().toLowerCase()===DEMO_EMAIL && password===DEMO_PASSWORD;
}
export function validateDemoRegistration(name:string,email:string,role:string):string|null {
  if(name.trim().length<2||name.trim().length>120) return 'Informe um nome fictício de 2 a 120 caracteres.';
  if(!/^[a-z0-9][a-z0-9._+-]*@example\.invalid$/i.test(email.trim())) return 'Use somente um e-mail fictício terminado em @example.invalid.';
  if(role!=='tutor'&&role!=='caregiver') return 'Selecione um perfil permitido.';
  return null;
}
