begin;
create table public.waitlist_quota (
  bucket text primary key check (bucket in ('read','write')),
  window_start timestamptz not null,
  hits integer not null check (hits > 0)
);
alter table public.waitlist_quota enable row level security;
revoke all on public.waitlist_quota from public, anon, authenticated, service_role;
grant select, insert, update on public.waitlist_quota to service_role;
create function public.waitlist_allow(p_bucket text)
returns boolean language plpgsql security invoker set search_path = '' as $$
declare
  cap integer;
  used integer;
  slot timestamptz := date_trunc('minute', clock_timestamp());
begin
  cap := case p_bucket when 'read' then 120 when 'write' then 20 else null end;
  if cap is null then return false; end if;
  insert into public.waitlist_quota as q(bucket,window_start,hits) values(p_bucket,slot,1)
  on conflict(bucket) do update set window_start=excluded.window_start,
    hits=case when q.window_start < excluded.window_start then 1 else q.hits+1 end
  where q.window_start < excluded.window_start or q.hits < cap
  returning hits into used;
  return used is not null;
end;
$$;
revoke all on function public.waitlist_allow(text) from public, anon, authenticated;
grant execute on function public.waitlist_allow(text) to service_role;
commit;