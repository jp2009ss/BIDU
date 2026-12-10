import {describe,it,expect,vi} from 'vitest';
import {identity,localOrigin,publicKey,LocalClient} from './client';
const id='12345678-1234-4234-8234-123456789abc',p=[{user_id:id,display_name:'Fixture',status:'active'}],roles=(...r:string[])=>r.map(role=>({user_id:id,role}));
describe('local transport and role contract',()=>{
 it('only allows exact local origins',()=>{expect(localOrigin('http://127.0.0.1:4173')).toBe(true);for(const url of ['https://bidu.onrender.com','http://127.0.0.1.evil:4173','http://localhost:4173'])expect(localOrigin(url)).toBe(false)});
 it('rejects service role keys',()=>{expect(publicKey('x.'+btoa(JSON.stringify({role:'service_role'}))+'.x')).toBe(false);expect(publicKey('sb_secret_test')).toBe(false)});
 it('allows public anon key format',()=>expect(publicKey('x.'+btoa(JSON.stringify({role:'anon'}))+'.x')).toBe(true));
 it('accepts operational dual roles',()=>expect(identity(id,p,roles('tutor','caregiver')).roles).toEqual(['tutor','caregiver']));
 it('accepts exclusive admin',()=>expect(identity(id,p,roles('admin')).roles).toEqual(['admin']));
 it('rejects mixed admin and unknown roles',()=>{expect(()=>identity(id,p,roles('admin','tutor'))).toThrow();expect(()=>identity(id,p,roles('owner'))).toThrow()});
 it('rejects missing or suspended profiles and foreign role rows',()=>{expect(()=>identity(id,[],roles('tutor'))).toThrow();expect(()=>identity(id,[{...p[0],status:'suspended'}],roles('tutor'))).toThrow();expect(()=>identity(id,p,[{user_id:'other',role:'admin'}])).toThrow()});
 it('rejects unauthenticated RPC without network',async()=>{const transport=vi.fn();const c=new LocalClient('sb_publishable_test','http://127.0.0.1:4173',transport);await expect(c.savePet('Pet')).rejects.toThrow();expect(transport).not.toHaveBeenCalled()});
});
