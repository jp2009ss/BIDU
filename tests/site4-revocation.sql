-- Disposable exercise only. No production migration or messaging integration.
\set ON_ERROR_STOP on
begin;
create schema site4_private;
revoke all on schema site4_private from public, anon, authenticated, service_role;
-- Synthetic revocation ledger; real retention and legal basis require approval.
create table site4_private.revocations (
 email text primary key,
 revoked_at timestamptz not null default clock_timestamp()
);
revoke all on site4_private.revocations from public, anon, authenticated, service_role;
create view site4_private.eligible as
 select w.id,w.email,w.consent_at from public.waitlist w
 where not exists (select 1 from site4_private.revocations r where r.email=w.email);
revoke all on site4_private.eligible from public, anon, authenticated, service_role;
create temp table original as select * from public.waitlist;
insert into site4_private.revocations(email) values ('site4-tutor@example.invalid');
do $test$
begin
 if exists(select 1 from site4_private.eligible where email='site4-tutor@example.invalid') or (select count(*) from site4_private.eligible)<>(select count(*)-1 from public.waitlist) then raise exception 'revocation suppression failed'; end if;
 if exists(select * from original except select * from public.waitlist) then raise exception 'original consent changed'; end if;
 raise notice 'SITE4 PASS 11 revocation excludes target without rewriting historical evidence';
end $test$;
do $test$
declare r text;
begin
 foreach r in array array['anon','authenticated','service_role'] loop
  execute format('set local role %I',r);
  begin
   delete from site4_private.revocations where email='site4-tutor@example.invalid';
   raise exception 'unauthorized reactivation allowed';
  exception when insufficient_privilege then null; end;
  reset role;
 end loop;
 raise notice 'SITE4 PASS 12 unprivileged roles cannot clear suppression';
end $test$;
-- Repeated public registration is not proof of identity or permission to resume messages.
insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version)
values ('New synthetic attempt','site4-tutor@example.invalid',null,'Tutor','','','waitlist-v4') on conflict(email) do nothing;
do $test$
begin
 if exists(select 1 from site4_private.eligible where email='site4-tutor@example.invalid') then raise exception 'duplicate silently reactivated consent'; end if;
 raise notice 'SITE4 PASS 13 duplicate signup does not reactivate revoked contact';
end $test$;
-- Simulate restoration of pre-revocation registration rows with newer suppression
-- state reconciled before any recipient selection. Not a provider backup test.
delete from public.waitlist;
insert into public.waitlist select * from original;
do $test$
begin
 if exists(select 1 from site4_private.eligible where email='site4-tutor@example.invalid') or (select count(*) from site4_private.eligible)<>(select count(*)-1 from original) then raise exception 'restore reconciliation failed'; end if;
 raise notice 'SITE4 PASS 14 restored registration snapshot remains suppressed';
end $test$;
rollback;
