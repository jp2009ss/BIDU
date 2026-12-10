begin;
create extension if not exists pg_cron with schema pg_catalog;
create schema if not exists bidu_private;
revoke all on schema bidu_private from public, anon, authenticated, service_role;
create index if not exists waitlist_created_at_idx on public.waitlist(created_at);
create or replace function bidu_private.purge_waitlist()
returns integer language plpgsql security invoker set search_path = '' as $$
declare removed integer;
begin
  delete from public.waitlist where created_at <= now() - interval '180 days';
  get diagnostics removed = row_count;
  return removed;
end;
$$;
revoke all on function bidu_private.purge_waitlist() from public, anon, authenticated, service_role;
select cron.schedule('bidu-waitlist-retention','0 6 * * *','select bidu_private.purge_waitlist();');
commit;
