import {describe,it,expect} from 'vitest';
import {initialState,execute,directory,indicators,createAdminStore} from './model';
import type {Command,State} from './model';
const now=Date.UTC(2026,11,9,12),seed=()=>initialState(now);
const base={key:'op-1',target:'carer-a',now};
const grant:Command={...base,kind:'grant_role',role:'tutor',reason:'role_assignment'};
const review:Command={...base,kind:'review_caregiver',review:'approved',reason:'caregiver_review'};
describe('administrative simulation',()=>{
 it('counts operational fixtures',()=>expect(indicators(seed())).toMatchObject({tutors:3,caregivers:2,pending:1,walks:2}));
 it('rejects non-admin and hides directory',()=>{const s={...seed(),actor:'tutor-a'};expect(execute(s,grant).error).toBeTruthy();expect(directory(s)).toEqual([]);expect(indicators(s)).toBeNull()});
 it('rejects suspended admin',()=>{const s=seed();s.profiles[0]!.status='suspended';expect(execute(s,grant).error).toBeTruthy()});
 it('rejects admin with mixed roles',()=>{const s=seed();s.profiles[0]!.roles.push('tutor');expect(execute(s,grant).error).toBeTruthy()});
 it('rejects self and nonexistent target',()=>{for(const target of ['admin-demo','missing'])expect(execute(seed(),{...grant,target}).error).toBeTruthy()});
 it('rejects other admin target',()=>{const s=seed();s.profiles.push({id:'admin-b',name:'Admin exemplo B',roles:['admin'],status:'active'});expect(execute(s,{...grant,target:'admin-b'}).error).toBeTruthy()});
 it('rejects attempted admin promotion',()=>expect(execute(seed(),{...grant,role:'admin'} as unknown as Command).error).toBeTruthy());
 it('rejects reason outside action allowlist',()=>expect(execute(seed(),{...grant,reason:'support_case'}).error).toBeTruthy());
 it('grants operational role and records audit atomically',()=>{const s=seed();const r=execute(s,grant);expect(r.error).toBeUndefined();expect(r.state.profiles[2]?.roles).toEqual(['caregiver','tutor']);expect(r.state.audit[0]).toMatchObject({actor:'admin-demo',target:'carer-a',action:'grant_role',result:'ok'});expect(s.audit).toHaveLength(0)});
 it('rejects duplicate operation key',()=>{const r=execute(seed(),grant);expect(execute(r.state,{...review}).error).toBeTruthy()});
 it('rejects duplicate role',()=>expect(execute(seed(),{...grant,role:'caregiver'}).error).toBeTruthy());
 it('revokes operational role without releasing reservations',()=>{const s=seed();const r=execute(s,{...base,target:'carer-b',kind:'revoke_role',role:'caregiver',reason:'role_revocation'});expect(r.state.profiles[3]).toMatchObject({roles:['tutor'],review:'suspended'});expect(r.state.walks).toEqual(s.walks)});
 it('approves and audits caregiver',()=>{const r=execute(seed(),review);expect(r.state.profiles[2]?.review).toBe('approved');expect(r.state.audit[0]?.action).toBe('review_caregiver')});
 it('rejects review of noncaregiver',()=>expect(execute(seed(),{...review,target:'tutor-a'}).error).toBeTruthy());
 it('suspends without changing reservations',()=>{const s=seed();const r=execute(s,{...base,target:'carer-b',kind:'suspend_profile',reason:'security_incident'});expect(r.state.profiles[3]?.status).toBe('suspended');expect(r.state.walks).toEqual(s.walks);expect(execute(r.state,{...review,target:'carer-b',key:'op-2'}).error).toBeTruthy()});
 it('rejects mutation of closed profile',()=>expect(execute(seed(),{...grant,target:'closed-a'}).error).toBeTruthy());
 it('support read requires valid reason and logs before return',()=>{const s=seed();const r=execute(s,{...base,kind:'support_read',reason:'support_case'});expect(r.profile?.id).toBe('carer-a');expect(r.state.audit[0]?.action).toBe('support_read');expect(execute(s,{...base,kind:'support_read',reason:'security_incident'}).profile).toBeUndefined()});
 it('audit read scoped to target and itself logged',()=>{const s=execute(seed(),grant).state;const r=execute(s,{...base,key:'op-2',kind:'audit_read',reason:'audit_review'});expect(r.events?.map(e=>e.action)).toEqual(['grant_role','audit_read']);const other=execute(r.state,{...base,key:'op-3',target:'tutor-a',kind:'audit_read',reason:'audit_review'});expect(other.events?.map(e=>e.target)).toEqual(['tutor-a'])});
 it('failed operations preserve state and append no audit',()=>{const s:State=seed();const r=execute(s,{...grant,target:'missing'});expect(r.state).toBe(s);expect(r.state.audit).toHaveLength(0)});
});

describe('session audit transaction store',()=>{
 it('retains suspension, support and audit in one ordered transaction stream',()=>{
  const store=createAdminStore(seed());
  const r=store.dispatch({...base,target:'carer-b',kind:'suspend_profile',reason:'security_incident'});
  expect(r.error).toBeUndefined();
  expect(store.dispatch({...base,key:'op-2',target:'carer-b',kind:'support_read',reason:'support_case'}).profile?.status).toBe('suspended');
  const a=store.dispatch({...base,key:'op-3',target:'carer-b',kind:'audit_read',reason:'audit_review'});
  expect(a.events?.map(e=>e.action)).toEqual(['suspend_profile','support_read','audit_read']);
  expect(store.snapshot().audit).toHaveLength(3);
  expect(a.events?.[0]).toMatchObject({actor:'admin-demo',target:'carer-b',reason:'security_incident',result:'ok',at:now});
 });
 it('scopes each read and keeps previous snapshots independent',()=>{
  const store=createAdminStore(seed());store.dispatch(grant);
  const a=store.dispatch({...base,key:'op-2',kind:'audit_read',reason:'audit_review'});
  const b=store.dispatch({...base,key:'op-3',target:'tutor-b',kind:'audit_read',reason:'audit_review'});
  expect(b.events?.map(e=>e.target)).toEqual(['tutor-b']);
  expect(a.events?.map(e=>e.target)).toEqual(['carer-a','carer-a']);
  a.events![0]!.target='tampered';expect(store.snapshot().audit[0]?.target).toBe('carer-a');
 });
 it('rejects failed command without dropping previously committed events',()=>{
  const store=createAdminStore(seed());store.dispatch(grant);const before=store.snapshot();
  expect(store.dispatch({...review,key:'op-2',target:'missing'}).error).toBeTruthy();
  expect(store.snapshot()).toBe(before);expect(store.snapshot().audit).toHaveLength(1);
 });
 it('fresh session resets state and audit independently',()=>{
  const store=createAdminStore(seed());store.dispatch(grant);
  const fresh=createAdminStore(seed());expect(fresh.snapshot().audit).toEqual([]);expect(fresh.snapshot().profiles[2]?.roles).toEqual(['caregiver']);
 });
});
