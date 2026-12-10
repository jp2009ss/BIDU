-- All externally callable RPCs derive identity from auth.uid(). Explicit grants at end.
create function bidu_mvp_private.lock_profiles(ids uuid[]) returns void language plpgsql set search_path='' as $$
begin perform 1 from bidu_mvp.profiles where user_id=any(ids) order by user_id for update; end $$;
create function bidu_mvp_private.require_role(id uuid,r bidu_mvp.role) returns void language plpgsql set search_path='' as $$
begin if id is null or not exists(select 1 from bidu_mvp.profiles p join bidu_mvp.user_roles u on u.user_id=p.user_id where p.user_id=id and p.status='active' and u.role=r) then raise exception 'not authorized' using errcode='42501'; end if; end $$;
create function bidu_mvp_private.approved(id uuid) returns void language plpgsql set search_path='' as $$
begin perform bidu_mvp_private.require_role(id,'caregiver'); if not exists(select 1 from bidu_mvp.caregiver_profiles where user_id=id and review_status='approved') then raise exception 'not authorized' using errcode='42501'; end if; end $$;
create function bidu_mvp_private.hash(v jsonb) returns bytea language sql immutable set search_path='' as $$ select sha256(convert_to(v::text,'UTF8')) $$;
create function bidu_mvp_private.result(id uuid,s bidu_mvp.walk_status,v bigint) returns jsonb language sql immutable set search_path='' as $$select jsonb_build_object('id',id,'status',s,'version',v)$$;
create function bidu_mvp.save_pet(p_id uuid,p_name text,p_species bidu_mvp.species,p_size bidu_mvp.size,p_notes text default null) returns uuid language plpgsql security definer set search_path='' as $$
declare a uuid=auth.uid(); out_id uuid;
begin
 perform bidu_mvp_private.lock_profiles(array[a]); perform bidu_mvp_private.require_role(a,'tutor');
 if p_id is null then insert into bidu_mvp.pets(tutor_id,name,species,size,notes) values(a,btrim(p_name),p_species,p_size,p_notes) returning id into out_id;
 else update bidu_mvp.pets set name=btrim(p_name),species=p_species,size=p_size,notes=p_notes where id=p_id and tutor_id=a returning id into out_id; if not found then raise exception 'not authorized' using errcode='42501'; end if; end if; return out_id;
end $$;
create function bidu_mvp.delete_pet(p_id uuid) returns void language plpgsql security definer set search_path='' as $$
declare a uuid=auth.uid(); begin perform bidu_mvp_private.lock_profiles(array[a]); perform bidu_mvp_private.require_role(a,'tutor'); delete from bidu_mvp.pets where id=p_id and tutor_id=a; if not found then raise exception 'not authorized' using errcode='42501'; end if; end $$;
create function bidu_mvp.save_caregiver(p_bio text) returns void language plpgsql security definer set search_path='' as $$
declare a uuid=auth.uid();begin perform bidu_mvp_private.lock_profiles(array[a]);perform bidu_mvp_private.require_role(a,'caregiver');insert into bidu_mvp.caregiver_profiles(user_id,bio) values(a,p_bio) on conflict(user_id) do update set bio=excluded.bio;end $$;
create function bidu_mvp.save_slot(p_id uuid,p_start timestamptz,p_end timestamptz,p_delete boolean default false) returns uuid language plpgsql security definer set search_path='' as $$
declare a uuid=auth.uid(); result_id uuid;
begin
 perform bidu_mvp_private.lock_profiles(array[a]); perform bidu_mvp_private.require_role(a,'caregiver');
 if p_delete then delete from bidu_mvp.availability_slots where id=p_id and caregiver_id=a returning id into result_id;
 elsif p_id is null then insert into bidu_mvp.availability_slots(caregiver_id,start_at,end_at) values(a,p_start,p_end) returning id into result_id;
 else update bidu_mvp.availability_slots set start_at=p_start,end_at=p_end where id=p_id and caregiver_id=a returning id into result_id; end if;
 if result_id is null then raise exception 'not authorized' using errcode='42501'; end if;
 if exists(select 1 from bidu_mvp.walks w where w.caregiver_id=a and w.status in ('accepted','in_progress') and not exists(select 1 from bidu_mvp.availability_slots s where s.caregiver_id=a and s.start_at<=w.start_at and s.end_at>=w.end_at)) then raise exception 'active reservation requires coverage' using errcode='23514'; end if; return result_id;
end $$;
create function bidu_mvp.request_walk(p_caregiver uuid,p_start timestamptz,p_end timestamptz,p_pets uuid[],p_key uuid) returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare a uuid=auth.uid(); w bidu_mvp.walks%rowtype; ordered uuid[]; h bytea; wid uuid;
begin
 perform bidu_mvp_private.lock_profiles(array[a,p_caregiver]); perform bidu_mvp_private.require_role(a,'tutor'); perform bidu_mvp_private.approved(p_caregiver);
 if p_key is null or p_caregiver=a or p_start is null or p_end is null or not isfinite(p_start) or not isfinite(p_end) or p_end<=p_start or coalesce(cardinality(p_pets),0)=0 or array_position(p_pets,null) is not null then raise exception 'invalid request' using errcode='22023'; end if;
 select array_agg(distinct x order by x) into ordered from unnest(p_pets) x;
 if cardinality(ordered)<>cardinality(p_pets) then raise exception 'duplicate pets' using errcode='22023'; end if;
 h=bidu_mvp_private.hash(jsonb_build_array(1,'request',a,p_caregiver,p_start,p_end,ordered));
 select * into w from bidu_mvp.walks where tutor_id=a and request_key=p_key;
 if found then if w.request_fingerprint<>h then raise exception 'idempotency conflict' using errcode='23505'; end if; return bidu_mvp_private.result(w.id,'requested',1); end if;
 if p_start<=clock_timestamp() or (select count(*) from bidu_mvp.pets where id=any(ordered) and tutor_id=a and species='dog')<>cardinality(ordered) then raise exception 'invalid time or pets' using errcode='22023'; end if;
 insert into bidu_mvp.walks(tutor_id,caregiver_id,start_at,end_at,request_key,request_fingerprint) values(a,p_caregiver,p_start,p_end,p_key,h) returning id into wid;
 insert into bidu_mvp.walk_pets(walk_id,pet_id,tutor_id) select wid,x,a from unnest(ordered) x;
 insert into bidu_mvp.walk_events(walk_id,actor_id,to_status,operation_key,version,operation_fingerprint) values(wid,a,'requested',p_key,1,h);
 return bidu_mvp_private.result(wid,'requested',1);
end $$;
create function bidu_mvp_private.transition(p_walk uuid,p_to bidu_mvp.walk_status,p_version bigint,p_key uuid,p_system boolean default false,p_reason text default null) returns jsonb language plpgsql set search_path='' as $$
declare a uuid=auth.uid(); w bidu_mvp.walks%rowtype; e bidu_mvp.walk_events%rowtype; h bytea; t timestamptz; adm boolean=false; ah bytea;
begin
 select * into w from bidu_mvp.walks where id=p_walk;
 if not found then raise exception 'not authorized' using errcode='42501'; end if;
 perform bidu_mvp_private.lock_profiles(array[a,w.tutor_id,w.caregiver_id]);
 select * into w from bidu_mvp.walks where id=p_walk for update;
 if not found then raise exception 'not authorized' using errcode='42501'; end if;
 if p_system then if a is not null or p_to not in ('expired','no_show') then raise exception 'not authorized' using errcode='42501'; end if;
 elsif a=w.tutor_id then perform bidu_mvp_private.require_role(a,'tutor'); if p_to<>'cancelled' then raise exception 'not authorized' using errcode='42501'; end if;
 elsif a=w.caregiver_id then perform bidu_mvp_private.require_role(a,'caregiver'); if p_to not in ('accepted','rejected','cancelled','in_progress','completed') then raise exception 'not authorized' using errcode='42501'; end if;
 if p_to in ('accepted','in_progress','completed') then perform bidu_mvp_private.approved(a); end if;
 else perform bidu_mvp_private.require_role(a,'admin'); adm=true; if p_to not in ('cancelled','no_show','interrupted') or p_reason is null or p_reason not in ('local_test','safety','support') then raise exception 'not authorized' using errcode='42501'; end if; end if;
 if p_key is null or p_version is null or p_to is null then raise exception 'invalid transition input' using errcode='22023'; end if;
 h=bidu_mvp_private.hash(jsonb_build_array(1,'transition',a,p_walk,p_to,p_version,p_system,p_reason));
 select * into e from bidu_mvp.walk_events where walk_id=p_walk and operation_key=p_key;
 if found then if e.operation_fingerprint<>h then raise exception 'idempotency conflict' using errcode='23505'; end if; return bidu_mvp_private.result(p_walk,e.to_status,e.version); end if;
 if w.version<>p_version then raise exception 'stale version' using errcode='40001'; end if;
 t=clock_timestamp();
 if not (
 (w.status='requested' and p_to='accepted' and a=w.caregiver_id and t<w.start_at) or
 (w.status='requested' and p_to='rejected' and a=w.caregiver_id and t<w.start_at) or
 (w.status='requested' and p_to='cancelled' and (a=w.tutor_id or adm) and t<w.start_at) or
 (w.status='requested' and p_to='expired' and p_system and t>=w.start_at) or
 (w.status='accepted' and p_to='cancelled' and not p_system and t<w.start_at) or
 (w.status='accepted' and p_to='in_progress' and a=w.caregiver_id and t>=w.start_at and t<w.end_at) or
 (w.status='accepted' and p_to='no_show' and (adm or p_system) and t>=w.end_at) or
 (w.status='in_progress' and p_to='completed' and a=w.caregiver_id) or
 (w.status='in_progress' and p_to='interrupted' and adm)
 ) then raise exception 'invalid transition' using errcode='23514'; end if;
 if p_to in ('accepted','in_progress') then perform bidu_mvp_private.require_role(w.tutor_id,'tutor'); perform bidu_mvp_private.approved(w.caregiver_id); end if;
 if p_to='accepted' then
 if not exists(select 1 from bidu_mvp.availability_slots s where s.caregiver_id=w.caregiver_id and s.start_at<=w.start_at and s.end_at>=w.end_at) or exists(select 1 from bidu_mvp.walks x where x.id<>w.id and x.status in ('accepted','in_progress') and (x.tutor_id in (w.tutor_id,w.caregiver_id) or x.caregiver_id in (w.tutor_id,w.caregiver_id)) and tstzrange(x.start_at,x.end_at,'[)') && tstzrange(w.start_at,w.end_at,'[)')) then raise exception 'schedule conflict' using errcode='23P01'; end if; end if;
 if p_to='in_progress' and exists(select 1 from bidu_mvp.walks x where x.id<>w.id and x.status='in_progress' and (x.tutor_id in (w.tutor_id,w.caregiver_id) or x.caregiver_id in (w.tutor_id,w.caregiver_id))) then raise exception 'ongoing walk' using errcode='23P01'; end if;
 if p_to='completed' and not exists(select 1 from bidu_mvp.walk_events where walk_id=w.id and to_status='in_progress' and created_at<=t) then raise exception 'invalid completion' using errcode='23514'; end if;
 if adm then ah=bidu_mvp_private.hash(jsonb_build_array(1,'resolve_walk',a,p_walk,p_to,p_version,p_reason)); insert into bidu_mvp_private.admin_events(actor_id,target_user_id,target_walk_id,action,reason_code,operation_key,operation_fingerprint,result_code) values(a,w.tutor_id,w.id,'resolve_walk',p_reason,p_key,ah,'applied'); end if;
 update bidu_mvp.walks set status=p_to,version=version+1 where id=p_walk;
 insert into bidu_mvp.walk_events(walk_id,actor_id,from_status,to_status,operation_key,version,operation_fingerprint,created_at) values(p_walk,a,w.status,p_to,p_key,w.version+1,h,t);
 return bidu_mvp_private.result(p_walk,p_to,w.version+1);
end $$;
create function bidu_mvp.transition_walk(p_walk uuid,p_to bidu_mvp.walk_status,p_version bigint,p_key uuid,p_reason text default null) returns jsonb language plpgsql security definer set search_path='' as $$
begin if auth.uid() is null then raise exception 'not authorized' using errcode='42501'; end if; return bidu_mvp_private.transition(p_walk,p_to,p_version,p_key,false,p_reason); end $$;
create function bidu_mvp_private.system_transition(p_walk uuid,p_to bidu_mvp.walk_status,p_version bigint,p_key uuid) returns jsonb language sql security definer set search_path='' as $$select bidu_mvp_private.transition(p_walk,p_to,p_version,p_key,true,null)$$;
-- Minimal caregiver view; no tutor identity or pet notes outside active assigned walk.
create function bidu_mvp.assigned_walk(p_walk uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare a uuid=auth.uid();w bidu_mvp.walks%rowtype;res jsonb;
begin perform bidu_mvp_private.require_role(a,'caregiver');select * into w from bidu_mvp.walks where id=p_walk and caregiver_id=a;if not found then raise exception 'not authorized' using errcode='42501';end if;
res=jsonb_build_object('id',w.id,'start_at',w.start_at,'end_at',w.end_at,'status',w.status,'version',w.version,'pet_count',(select count(*) from bidu_mvp.walk_pets where walk_id=w.id));
if w.status in ('accepted','in_progress') then res=res||jsonb_build_object('pets',(select jsonb_agg(jsonb_build_object('name',p.name,'size',p.size,'notes',p.notes) order by p.id) from bidu_mvp.walk_pets x join bidu_mvp.pets p on p.id=x.pet_id where x.walk_id=w.id));end if;return res;end $$;
create function bidu_mvp.walk_history(p_walk uuid) returns table(version bigint,status bidu_mvp.walk_status,created_at timestamptz) language plpgsql security definer set search_path='' as $$
declare a uuid=auth.uid();w bidu_mvp.walks%rowtype;begin select * into w from bidu_mvp.walks where id=p_walk;if not found then raise exception 'not authorized' using errcode='42501';end if;
if a=w.tutor_id then perform bidu_mvp_private.require_role(a,'tutor');elsif a=w.caregiver_id then perform bidu_mvp_private.require_role(a,'caregiver');else raise exception 'not authorized' using errcode='42501';end if;
return query select e.version,e.to_status,e.created_at from bidu_mvp.walk_events e where e.walk_id=p_walk order by e.version;end $$;
-- Administrative writes: no admin grants, no self-management, explicit audit and idempotency.
create function bidu_mvp.manage_user(p_target uuid,p_action text,p_value text,p_reason text,p_key uuid) returns text language plpgsql security definer set search_path='' as $$
declare a uuid=auth.uid();h bytea;e bidu_mvp_private.admin_events%rowtype;begin
perform bidu_mvp_private.lock_profiles(array[a,p_target]);perform bidu_mvp_private.require_role(a,'admin');
if p_target is null or p_target=a or p_key is null or p_action is null or p_value is null or p_reason is null or p_reason not in ('local_test','role_management','caregiver_review','safety') or not exists(select 1 from bidu_mvp.profiles where user_id=p_target) or exists(select 1 from bidu_mvp.user_roles where user_id=p_target and role='admin') then raise exception 'not authorized' using errcode='42501';end if;
h=bidu_mvp_private.hash(jsonb_build_array(1,a,p_target,p_action,p_value,p_reason));select * into e from bidu_mvp_private.admin_events where operation_key=p_key;
if found then if e.operation_fingerprint<>h then raise exception 'idempotency conflict' using errcode='23505';end if;return e.result_code;end if;
if p_action='grant_role' and p_value in ('tutor','caregiver') then insert into bidu_mvp.user_roles(user_id,role,granted_by) values(p_target,p_value::bidu_mvp.role,a) on conflict do nothing;
elsif p_action='revoke_role' and p_value in ('tutor','caregiver') then delete from bidu_mvp.user_roles where user_id=p_target and role=p_value::bidu_mvp.role;
elsif p_action='review_caregiver' and p_value in ('pending','approved','rejected','suspended') then update bidu_mvp.caregiver_profiles set review_status=p_value::bidu_mvp.review_status where user_id=p_target; if not found then raise exception 'missing caregiver' using errcode='22023';end if;
elsif p_action='suspend_profile' and p_value in ('active','suspended') then update bidu_mvp.profiles set status=p_value::bidu_mvp.profile_status where user_id=p_target and status<>'closed';if not found then raise exception 'invalid target' using errcode='22023';end if;
else raise exception 'invalid action' using errcode='22023';end if;
insert into bidu_mvp_private.admin_events(actor_id,target_user_id,action,reason_code,operation_key,operation_fingerprint,result_code) values(a,p_target,p_action,p_reason,p_key,h,'applied');return 'applied';end $$;
-- Privacy reads only; event writes and support reads deferred until policy/allowlist reviewed.
create function bidu_mvp.my_privacy_events() returns table(event_type bidu_mvp.privacy_event_type,policy_version varchar,purpose_code varchar,created_at timestamptz) language plpgsql security definer set search_path='' as $$
begin if not bidu_mvp_private.has_role() then raise exception 'not authorized' using errcode='42501';end if;return query select e.event_type,e.policy_version,e.purpose_code,e.created_at from bidu_mvp.privacy_events e where user_id=auth.uid() order by e.created_at;end $$;
do $$
declare f record;
begin
 for f in select p.oid::regprocedure as sig,n.nspname,p.proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in ('bidu_mvp','bidu_mvp_private') loop
 execute format('revoke all on function %s from public,anon,authenticated,service_role',f.sig);
 execute format('alter function %s owner to bidu_mvp_executor',f.sig);
 if f.nspname='bidu_mvp' or f.proname='has_role' then execute format('grant execute on function %s to authenticated',f.sig);end if;
 end loop;
end $$;
revoke create on schema bidu_mvp,bidu_mvp_private from bidu_mvp_executor;
-- system_transition intentionally has no client grant; local postgres operator only.
