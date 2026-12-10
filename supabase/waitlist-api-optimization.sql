-- Apply after waitlist-retention.sql. Backward compatible with the deployed v4.
begin;
alter table public.waitlist_quota drop constraint waitlist_quota_bucket_check;
alter table public.waitlist_quota add constraint waitlist_quota_bucket_check check(bucket in ('read','write','verify'));
create or replace function public.waitlist_allow(p_bucket text)
returns boolean language plpgsql security invoker set search_path = '' as $$
declare cap integer; used integer; slot timestamptz := date_trunc('minute',clock_timestamp());
begin
  cap := case p_bucket when 'read' then 120 when 'verify' then 60 when 'write' then 20 else null end;
  if cap is null then return false; end if;
  insert into public.waitlist_quota as q(bucket,window_start,hits) values(p_bucket,slot,1)
  on conflict(bucket) do update set window_start=greatest(q.window_start,excluded.window_start),
    hits=case when q.window_start < excluded.window_start then 1 else q.hits+1 end
  where q.window_start < excluded.window_start or q.hits < cap
  returning hits into used;
  return used is not null;
end;
$$;
revoke all on function public.waitlist_allow(text) from public, anon, authenticated;
grant execute on function public.waitlist_allow(text) to service_role;
-- A read-only RPC avoids a quota-table write for every counter request.
create or replace function public.waitlist_public_count()
returns bigint language sql stable security invoker set search_path = '' as $$
  select count(*) from public.waitlist;
$$;
revoke all on function public.waitlist_public_count() from public, anon, authenticated;
grant execute on function public.waitlist_public_count() to service_role;
commit;
