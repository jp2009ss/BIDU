-- Apply with collection closed. Fixed inputs prevent forged timestamps, IDs or attribution.
begin;
create function public.waitlist_register(nome text, email text, whatsapp text, perfil text,
                                        source text, campaign text, consent_version text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if consent_version is distinct from 'waitlist-v4' or source is distinct from ''
     or campaign is distinct from '' then
    raise exception 'invalid registration' using errcode = '22023';
  end if;
  insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version)
  values ($1,lower(trim($2)),$3,$4,'','','waitlist-v4') on conflict do nothing;
exception
  when sqlstate '55000' then raise exception 'collection closed' using errcode='55000';
  when serialization_failure or deadlock_detected then raise exception 'retry registration' using errcode='40001';
  when others then raise exception 'registration unavailable';
end;
$$;
revoke all on function public.waitlist_register(text,text,text,text,text,text,text)
  from public, anon, authenticated, service_role;
grant execute on function public.waitlist_register(text,text,text,text,text,text,text) to service_role;
commit;
