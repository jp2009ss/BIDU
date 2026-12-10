\set ON_ERROR_STOP on
-- Synthetic legacy rows and byte-for-byte snapshot before applying v4.
insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version,created_at,consent_at) values
 ('Legacy Two','legacy2@example.invalid','5511900000000','Tutor','old-source','old-campaign','waitlist-v2',now()-interval '2 days',now()-interval '2 days'),
 ('Legacy Three','legacy3@example.invalid','5511900000001','Cuidador','old-source','old-campaign','waitlist-v3',now()-interval '1 day',now()-interval '1 day');
create table public.test_legacy_snapshot as select * from public.waitlist;
revoke all on public.test_legacy_snapshot from public,anon,authenticated,service_role;
