\set ON_ERROR_STOP on
begin;
do $test$
begin
 if (select count(*) from public.waitlist) <> 2 or exists(select * from public.waitlist except select * from public.test_legacy_snapshot) or exists(select * from public.test_legacy_snapshot except select * from public.waitlist) then raise exception 'legacy changed'; end if;
 raise notice 'PASS 01 legacy v2/v3 complete rows preserved';
 if not (select relrowsecurity from pg_class where oid='public.waitlist'::regclass) then raise exception 'RLS disabled'; end if;
 raise notice 'PASS 02 RLS enabled';
 if has_table_privilege('anon','public.waitlist','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('authenticated','public.waitlist','SELECT,INSERT,UPDATE,DELETE') then raise exception 'public grants exposed'; end if;
 raise notice 'PASS 03 anon/authenticated grants denied';
 if not has_table_privilege('service_role','public.waitlist','SELECT') or not has_table_privilege('service_role','public.waitlist','INSERT') or has_table_privilege('service_role','public.waitlist','UPDATE,DELETE') then raise exception 'service grants changed'; end if;
 raise notice 'PASS 04 service select/insert only';
end $test$;
set local role service_role;
insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version) values
 ('Optional Phone','optional@example.invalid',null,'Tutor','','','waitlist-v4'),
 ('Valid Phone','phone@example.invalid','5511900000002','Cuidador','','','waitlist-v4');
do $test$
begin
 if not exists(select 1 from public.waitlist where email='optional@example.invalid' and whatsapp is null and consent_version='waitlist-v4' and consent_at is not null) then raise exception 'optional phone not saved'; end if;
 raise notice 'PASS 05 null phone and consent evidence saved';
 if not exists(select 1 from public.waitlist where email='phone@example.invalid' and whatsapp='5511900000002' and source='' and campaign='') then raise exception 'valid phone or empty attribution missing'; end if;
 raise notice 'PASS 06 valid phone and empty attribution saved';
 begin
 insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version) values ('Invalid Phone','invalid@example.invalid','123','Tutor','','','waitlist-v4');
 raise exception 'invalid phone accepted';
 exception when check_violation then null; end;
 raise notice 'PASS 07 invalid phone rejected';
 begin
 insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version) values ('Invalid Source','source@example.invalid',null,'Tutor','tag','','waitlist-v4');
 raise exception 'source accepted';
 exception when check_violation then null; end;
 begin
 insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version) values ('Invalid Campaign','campaign@example.invalid',null,'Tutor','','tag','waitlist-v4');
 raise exception 'campaign accepted';
 exception when check_violation then null; end;
 raise notice 'PASS 08 source and campaign individually rejected';
 begin
 insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version) values ('Invalid Version','version@example.invalid',null,'Tutor','','','waitlist-v5');
 raise exception 'unknown version accepted';
 exception when check_violation then null; end;
 raise notice 'PASS 09 unknown consent version rejected';
 begin
 insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version) values ('Duplicate','optional@example.invalid',null,'Tutor','','','waitlist-v4');
 raise exception 'duplicate accepted';
 exception when unique_violation then null; end;
 raise notice 'PASS 10 duplicate email rejected';
end $test$;
reset role;
insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version,created_at,consent_at) values
 ('Expired','expired@example.invalid',null,'Tutor','','','waitlist-v4',now()-interval '181 days',now()-interval '181 days'),
 ('Boundary','boundary@example.invalid',null,'Tutor','','','waitlist-v4',now()-interval '180 days',now()-interval '180 days'),
 ('Current','current@example.invalid',null,'Tutor','','','waitlist-v4',now()-interval '179 days',now()-interval '179 days');
do $test$
begin
 -- Execute the mutating function separately from the reads: SQL expression evaluation order is not guaranteed.
 if bidu_private.purge_waitlist()<>2 then raise exception 'retention: expected exactly two deleted rows'; end if;
 if exists(select 1 from public.waitlist where email in ('expired@example.invalid','boundary@example.invalid')) then raise exception 'retention: expired or boundary row survived'; end if;
 if not exists(select 1 from public.waitlist where email='current@example.invalid') then raise exception 'retention: 179-day row deleted'; end if;
 if (select count(*) from public.waitlist)<>5 then raise exception 'retention: expected five surviving rows'; end if;
 if exists(select * from public.test_legacy_snapshot except select * from public.waitlist) then raise exception 'retention: recent legacy evidence changed'; end if;
 raise notice 'PASS 11 180-day inclusive cutoff; current and legacy preserved';
 if bidu_private.purge_waitlist()<>0 then raise exception 'purge not idempotent'; end if;
 raise notice 'PASS 12 purge idempotent';
end $test$;
rollback;
