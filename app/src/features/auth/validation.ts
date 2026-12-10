export const DEMO_EMAIL='tutor@example.invalid';
export const CAREGIVER_EMAIL='cuidador@example.invalid';
export const ADMIN_EMAIL='admin@example.invalid';
export const DEMO_PASSWORD='bidu-demo';
export type DemoRole='tutor'|'caregiver';
export function validDemoLogin(email:string,password:string):boolean {
  return demoSessionRole(email,password)!==null;
}
export function demoRole(email:string,password:string):DemoRole|null {
 if(password!==DEMO_PASSWORD)return null;
 const normalized=email.trim().toLowerCase();
 return normalized===DEMO_EMAIL?'tutor':normalized===CAREGIVER_EMAIL?'caregiver':null;
}
// Operational role lookup remains restricted; admin is a separate pre-provisioned demo identity.
export type SessionRole=DemoRole|'admin';
export function demoSessionRole(email:string,password:string):SessionRole|null {
 return password===DEMO_PASSWORD&&email.trim().toLowerCase()===ADMIN_EMAIL?'admin':demoRole(email,password);
}
export function validateDemoRegistration(name:string,email:string,role:string):string|null {
  if(name.trim().length<2||name.trim().length>120) return 'Informe um nome fictício de 2 a 120 caracteres.';
  if(!/^[a-z0-9][a-z0-9._+-]*@example\.invalid$/i.test(email.trim())) return 'Use somente um e-mail fictício terminado em @example.invalid.';
  if(role!=='tutor'&&role!=='caregiver') return 'Selecione um perfil permitido.';
  return null;
}
