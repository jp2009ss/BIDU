-- Local-only pgTAP smoke; M2.3 must expand to concurrency and full negative matrix.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path=extensions,public,pg_catalog;
select plan(8);
select is((select count(*)::integer from pg_tables where schemaname in ('bidu_mvp','bidu_mvp_private')),10,'ten tables');
select is((select count(*)::integer from pg_tables where schemaname in ('bidu_mvp','bidu_mvp_private') and rowsecurity),10,'all RLS enabled');
select ok(not has_schema_privilege('anon','bidu_mvp','USAGE'),'anon has no schema access');
select ok(not has_table_privilege('authenticated','bidu_mvp.walks','INSERT'),'no direct walk insert');
select ok(not has_column_privilege('authenticated','bidu_mvp.walks','request_fingerprint','SELECT'),'fingerprint hidden');
select ok(not has_table_privilege('authenticated','bidu_mvp_private.admin_events','SELECT'),'private audit denied');
select ok(not has_function_privilege('authenticated','bidu_mvp_private.system_transition(uuid,bidu_mvp.walk_status,bigint,uuid)','EXECUTE'),'system RPC denied');
select is((select count(*)::integer from bidu_mvp.profiles),7,'seven synthetic profiles');
select * from finish();
rollback;
