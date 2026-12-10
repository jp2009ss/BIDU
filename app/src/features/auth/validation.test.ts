import { describe,expect,it } from 'vitest';
import { DEMO_EMAIL,CAREGIVER_EMAIL,DEMO_PASSWORD,demoRole,validDemoLogin,validateDemoRegistration } from './validation';
describe('local demo',()=>{
 it('accepts only fixture credentials',()=>{expect(validDemoLogin(DEMO_EMAIL,DEMO_PASSWORD)).toBe(true);expect(validDemoLogin('real@example.com',DEMO_PASSWORD)).toBe(false);expect(validDemoLogin(DEMO_EMAIL,'wrong')).toBe(false)});
 it('accepts normalized fixture email',()=>{expect(validDemoLogin(' TUTOR@EXAMPLE.INVALID ',DEMO_PASSWORD)).toBe(true)});
 it('rejects real registration email',()=>{expect(validateDemoRegistration('Pessoa exemplo','real@example.com','tutor')).not.toBeNull()});
 it('allows only tutor or caregiver',()=>{expect(validateDemoRegistration('Pessoa exemplo','exemplo@example.invalid','admin')).not.toBeNull();expect(validateDemoRegistration('Pessoa exemplo','exemplo@example.invalid','caregiver')).toBeNull()});
 it('requires valid name',()=>{expect(validateDemoRegistration(' ','exemplo@example.invalid','tutor')).not.toBeNull()});
 it('allows synthetic tutor',()=>{expect(validateDemoRegistration('Pessoa exemplo','exemplo@example.invalid','tutor')).toBeNull()});
});

import {demoHome} from './roleRoutes';
describe('integrated demonstration roles',()=>{
 it('maps tutor and caregiver credentials to their own role',()=>{expect(demoRole(DEMO_EMAIL,DEMO_PASSWORD)).toBe('tutor');expect(demoRole(' CUIDADOR@EXAMPLE.INVALID ',DEMO_PASSWORD)).toBe('caregiver')});
 it('rejects wrong caregiver password and administrative or unprovisioned identity',()=>{expect(demoRole(CAREGIVER_EMAIL,'wrong')).toBeNull();expect(demoRole('admin@example.invalid',DEMO_PASSWORD)).toBeNull();expect(demoRole('new@example.invalid',DEMO_PASSWORD)).toBeNull()});
 it('maps the roles to distinct home routes',()=>{expect(demoHome('tutor')).toBe('/tutor');expect(demoHome('caregiver')).toBe('/cuidador')});
});

import {ADMIN_EMAIL,demoSessionRole} from './validation';
describe('administrative session identity',()=>{
 it('recognizes only pre-provisioned admin credentials in the session resolver',()=>{expect(demoSessionRole(ADMIN_EMAIL,DEMO_PASSWORD)).toBe('admin');expect(demoSessionRole(ADMIN_EMAIL,'wrong')).toBeNull();expect(demoRole(ADMIN_EMAIL,DEMO_PASSWORD)).toBeNull()});
 it('preserves both operational logins and maps all three homes',()=>{expect(demoSessionRole(DEMO_EMAIL,DEMO_PASSWORD)).toBe('tutor');expect(demoSessionRole(CAREGIVER_EMAIL,DEMO_PASSWORD)).toBe('caregiver');expect(demoHome('admin')).toBe('/admin')});
 it('does not provision administrative role via registration',()=>expect(validateDemoRegistration('Admin exemplo',ADMIN_EMAIL,'admin')).not.toBeNull());
});
