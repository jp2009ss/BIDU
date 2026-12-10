-- Executor is not table owner and does not bypass RLS. Only named RPCs are granted.
create role bidu_mvp_executor nologin noinherit nobypassrls;
grant usage on schema bidu_mvp,bidu_mvp_private,auth to bidu_mvp_executor;
grant create on schema bidu_mvp,bidu_mvp_private to bidu_mvp_executor;
grant bidu_mvp_executor to postgres;
grant execute on function auth.uid() to bidu_mvp_executor;
revoke all on schema bidu_mvp,bidu_mvp_private from public,anon,authenticated,service_role;
revoke all on all tables in schema bidu_mvp,bidu_mvp_private from public,anon,authenticated,service_role;
revoke all on all sequences in schema bidu_mvp,bidu_mvp_private from public,anon,authenticated,service_role;
alter default privileges in schema bidu_mvp,bidu_mvp_private revoke execute on functions from public,anon,authenticated,service_role;
alter default privileges in schema bidu_mvp,bidu_mvp_private revoke all on tables from public,anon,authenticated,service_role;
grant usage on schema bidu_mvp,bidu_mvp_private to authenticated;
do $$
declare t record;
begin
 for t in select schemaname,tablename from pg_tables where schemaname in ('bidu_mvp','bidu_mvp_private') loop
  execute format('alter table %I.%I enable row level security',t.schemaname,t.tablename);
  execute format('create policy executor_access on %I.%I to bidu_mvp_executor using (true) with check (true)',t.schemaname,t.tablename);
 end loop;
end $$;
grant select on all tables in schema bidu_mvp,bidu_mvp_private to bidu_mvp_executor;
grant insert,update on bidu_mvp.walks,bidu_mvp.caregiver_profiles to bidu_mvp_executor;
grant insert,update,delete on bidu_mvp.pets,bidu_mvp.availability_slots to bidu_mvp_executor;
grant insert on bidu_mvp.walk_pets,bidu_mvp.walk_events,bidu_mvp.privacy_events,bidu_mvp_private.admin_events to bidu_mvp_executor;
grant insert,delete on bidu_mvp.user_roles to bidu_mvp_executor;
grant update(status) on bidu_mvp.profiles to bidu_mvp_executor;
-- Needed for SELECT FOR UPDATE of profiles by executor.
create function bidu_mvp_private.has_role(p_role bidu_mvp.role default null) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from bidu_mvp.profiles p join bidu_mvp.user_roles r on r.user_id=p.user_id
 where p.user_id=auth.uid() and p.status='active' and (p_role is null or r.role=p_role))
$$;
alter function bidu_mvp_private.has_role(bidu_mvp.role) owner to bidu_mvp_executor;
revoke all on function bidu_mvp_private.has_role(bidu_mvp.role) from public,anon,authenticated,service_role;
grant execute on function bidu_mvp_private.has_role(bidu_mvp.role) to authenticated;
grant select(user_id,display_name,status,created_at,updated_at),update(display_name) on bidu_mvp.profiles to authenticated;
grant select(user_id,role,granted_at) on bidu_mvp.user_roles to authenticated;
grant select on bidu_mvp.pets,bidu_mvp.caregiver_profiles,bidu_mvp.availability_slots,bidu_mvp.walk_pets to authenticated;
grant select(id,tutor_id,caregiver_id,start_at,end_at,status,version,created_at,updated_at) on bidu_mvp.walks to authenticated;
create policy own_profile_select on bidu_mvp.profiles for select to authenticated using(user_id=(select auth.uid()) and (select bidu_mvp_private.has_role()));
create policy own_profile_update on bidu_mvp.profiles for update to authenticated using(user_id=(select auth.uid()) and (select bidu_mvp_private.has_role())) with check(user_id=(select auth.uid()) and (select bidu_mvp_private.has_role()));
create policy own_roles on bidu_mvp.user_roles for select to authenticated using(user_id=(select auth.uid()) and (select bidu_mvp_private.has_role()));
create policy own_pets on bidu_mvp.pets for select to authenticated using(tutor_id=(select auth.uid()) and (select bidu_mvp_private.has_role('tutor')));
create policy own_caregiver on bidu_mvp.caregiver_profiles for select to authenticated using(user_id=(select auth.uid()) and (select bidu_mvp_private.has_role('caregiver')));
create policy own_slots on bidu_mvp.availability_slots for select to authenticated using(caregiver_id=(select auth.uid()) and (select bidu_mvp_private.has_role('caregiver')));
create policy own_walks on bidu_mvp.walks for select to authenticated using(tutor_id=(select auth.uid()) and (select bidu_mvp_private.has_role('tutor')));
create policy own_walk_pets on bidu_mvp.walk_pets for select to authenticated using(tutor_id=(select auth.uid()) and (select bidu_mvp_private.has_role('tutor')));
create function bidu_mvp_private.touch() returns trigger language plpgsql set search_path='' as $$
begin new.updated_at=clock_timestamp(); return new; end $$;
create trigger touch_profile before update on bidu_mvp.profiles for each row execute function bidu_mvp_private.touch();
create trigger touch_caregiver before update on bidu_mvp.caregiver_profiles for each row execute function bidu_mvp_private.touch();
create trigger touch_walk before update on bidu_mvp.walks for each row execute function bidu_mvp_private.touch();
create function bidu_mvp_private.role_guard() returns trigger language plpgsql security definer set search_path='' as $$
begin
 perform 1 from bidu_mvp.profiles where user_id=new.user_id for update;
 if exists(select 1 from bidu_mvp.user_roles r where r.user_id=new.user_id and ((new.role='admin' and r.role<>'admin') or (new.role<>'admin' and r.role='admin'))) then
  raise exception 'exclusive admin role' using errcode='23514';
 end if;
 return new;
end $$;
alter function bidu_mvp_private.role_guard() owner to bidu_mvp_executor;
create trigger role_guard before insert or update on bidu_mvp.user_roles for each row execute function bidu_mvp_private.role_guard();
create function bidu_mvp_private.pet_guard() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.tutor_id<>old.tutor_id or new.id<>old.id or (new.species<>old.species and exists(select 1 from bidu_mvp.walk_pets where pet_id=old.id)) then
  raise exception 'immutable pet identity/species' using errcode='23514';
 end if; return new;
end $$;
alter function bidu_mvp_private.pet_guard() owner to bidu_mvp_executor;
create trigger pet_guard before update on bidu_mvp.pets for each row execute function bidu_mvp_private.pet_guard();
create function bidu_mvp_private.walk_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if (new.id,new.tutor_id,new.caregiver_id,new.start_at,new.end_at,new.request_key,new.request_fingerprint) is distinct from (old.id,old.tutor_id,old.caregiver_id,old.start_at,old.end_at,old.request_key,old.request_fingerprint) then raise exception 'immutable walk fields' using errcode='23514'; end if;
 if new.version<>old.version+1 or not (
 (old.status='requested' and new.status in ('accepted','rejected','cancelled','expired')) or
 (old.status='accepted' and new.status in ('in_progress','cancelled','no_show')) or
 (old.status='in_progress' and new.status in ('completed','interrupted'))) then raise exception 'invalid transition' using errcode='23514'; end if;
 return new;
end $$;
create trigger walk_guard before update on bidu_mvp.walks for each row execute function bidu_mvp_private.walk_guard();
create function bidu_mvp_private.check_walk(p_id uuid) returns void language plpgsql security definer set search_path='' as $$
declare w bidu_mvp.walks%rowtype;
begin
 select * into w from bidu_mvp.walks where id=p_id;
 if not found then return; end if;
 if not exists(select 1 from bidu_mvp.walk_pets where walk_id=p_id) or exists(select 1 from bidu_mvp.walk_pets x join bidu_mvp.pets p on p.id=x.pet_id where x.walk_id=p_id and p.species<>'dog') or
 (select count(*) from bidu_mvp.walk_events where walk_id=p_id)<>w.version or
 not exists(select 1 from bidu_mvp.walk_events where walk_id=p_id and version=1 and to_status='requested' and from_status is null) or
 not exists(select 1 from bidu_mvp.walk_events where walk_id=p_id and version=w.version and to_status=w.status) or
 exists(select 1 from bidu_mvp.walk_events e left join bidu_mvp.walk_events prev on prev.walk_id=e.walk_id and prev.version=e.version-1 where e.walk_id=p_id and e.version>1 and (prev.id is null or e.from_status is distinct from prev.to_status)) then
 raise exception 'walk invariant violated' using errcode='23514';
 end if;
end $$;
alter function bidu_mvp_private.check_walk(uuid) owner to bidu_mvp_executor;
create function bidu_mvp_private.check_walk_trigger() returns trigger language plpgsql security definer set search_path='' as $$
declare a uuid; b uuid;
begin
 if tg_table_name='walks' then
  if tg_op<>'INSERT' then a=old.id; end if; if tg_op<>'DELETE' then b=new.id; end if;
 else
  if tg_op<>'INSERT' then a=old.walk_id; end if; if tg_op<>'DELETE' then b=new.walk_id; end if;
 end if;
 if a is not null then perform bidu_mvp_private.check_walk(a); end if;
 if b is not null and b is distinct from a then perform bidu_mvp_private.check_walk(b); end if; return null;
end $$;
alter function bidu_mvp_private.check_walk_trigger() owner to bidu_mvp_executor;
create constraint trigger walk_integrity after insert or update or delete on bidu_mvp.walks deferrable initially deferred for each row execute function bidu_mvp_private.check_walk_trigger();
create constraint trigger walk_pet_integrity after insert or update or delete on bidu_mvp.walk_pets deferrable initially deferred for each row execute function bidu_mvp_private.check_walk_trigger();
create constraint trigger walk_event_integrity after insert or update or delete on bidu_mvp.walk_events deferrable initially deferred for each row execute function bidu_mvp_private.check_walk_trigger();
revoke all on all functions in schema bidu_mvp_private from public,anon,authenticated,service_role;
grant execute on function bidu_mvp_private.has_role(bidu_mvp.role) to authenticated;
grant execute on function bidu_mvp_private.check_walk(uuid) to bidu_mvp_executor;
