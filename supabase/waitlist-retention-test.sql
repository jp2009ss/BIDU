-- Run only on a test database or an empty pilot database. Roll back all synthetic rows.
begin;
do $test$
declare removed integer;
begin
  if exists(select 1 from public.waitlist) then raise exception 'Nonempty database, abort test'; end if;
  insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version,created_at,consent_at) values
    ('Teste Retencao Vencido','retencao-vencido@example.com','5511900000000','Tutor','test','','waitlist-v3',now()-interval '181 days',now()-interval '181 days'),
    ('Teste Retencao Vigente','retencao-vigente@example.com','5511900000000','Tutor','test','','waitlist-v3',now()-interval '179 days',now()-interval '179 days'),
    ('Teste Retencao Limite','retencao-limite@example.com','5511900000000','Tutor','test','','waitlist-v3',now()-interval '180 days',now()-interval '180 days');
  removed:=bidu_private.purge_waitlist();
  if removed<>2 or exists(select 1 from public.waitlist where email in ('retencao-vencido@example.com','retencao-limite@example.com')) or not exists(select 1 from public.waitlist where email='retencao-vigente@example.com') then raise exception 'Retention regression'; end if;
  if bidu_private.purge_waitlist()<>0 then raise exception 'Idempotency regression'; end if;
end $test$;
select 'PASS: expired and boundary deleted; current preserved; idempotent' as result;
rollback;
