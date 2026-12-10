import { describe,expect,it } from 'vitest';
import { DEMO_EMAIL,DEMO_PASSWORD,validDemoLogin,validateDemoRegistration } from './validation';
describe('local demo',()=>{
 it('accepts only fixture credentials',()=>{expect(validDemoLogin(DEMO_EMAIL,DEMO_PASSWORD)).toBe(true);expect(validDemoLogin('real@example.com',DEMO_PASSWORD)).toBe(false);expect(validDemoLogin(DEMO_EMAIL,'wrong')).toBe(false)});
 it('accepts normalized fixture email',()=>{expect(validDemoLogin(' TUTOR@EXAMPLE.INVALID ',DEMO_PASSWORD)).toBe(true)});
 it('rejects real registration email',()=>{expect(validateDemoRegistration('Pessoa exemplo','real@example.com','tutor')).not.toBeNull()});
 it('allows only tutor or caregiver',()=>{expect(validateDemoRegistration('Pessoa exemplo','exemplo@example.invalid','admin')).not.toBeNull();expect(validateDemoRegistration('Pessoa exemplo','exemplo@example.invalid','caregiver')).toBeNull()});
 it('requires valid name',()=>{expect(validateDemoRegistration(' ','exemplo@example.invalid','tutor')).not.toBeNull()});
 it('allows synthetic tutor',()=>{expect(validateDemoRegistration('Pessoa exemplo','exemplo@example.invalid','tutor')).toBeNull()});
});
