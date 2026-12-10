#!/usr/bin/env bash
# Called by privacy-v4-postgres.sh with its isolated container. Never accepts a database URL.
set -euo pipefail
c=${1:?}
[[ $c =~ ^bidu-privacy-v4-[a-zA-Z0-9-]+$ ]]
run(){ docker exec -i "$c" "$@"; }
db(){ run psql -X -qAt -v ON_ERROR_STOP=1 -U postgres -d bidu_privacy_test "$@"; }
target(){ run psql -X -qAt -v ON_ERROR_STOP=1 -U postgres -d lifecycle_restore "$@"; }
db <<'SQL'
insert into public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version)
select 'Synthetic','preserve-'||v||'@example.invalid',null,'Tutor','','',v
from unnest(array['waitlist-v2','waitlist-v3','waitlist-v4']) v;
create table bidu_private.lifecycle_expected as
select * from public.waitlist where email like 'preserve-%@example.invalid';
SQL
db < supabase/waitlist-collection-gate.sql
db < supabase/waitlist-registration.sql
db < supabase/waitlist-lifecycle.sql
db <<'SQL'
create function pg_temp.assert_true(v boolean) returns void language plpgsql as $$
begin if v is distinct from true then raise exception 'lifecycle assertion failed'; end if; end $$;
select pg_temp.assert_true(not bidu_private.reconciled());
select bidu_private.reconcile(bidu_private.history_digest());
-- Simulate a future approved opening exclusively inside the synthetic container.
update bidu_collection_private.gate set opened=true;
set role service_role;
select public.waitlist_register('Synthetic','race@example.invalid',null,'Tutor','','','waitlist-v4');
select public.waitlist_register('Synthetic','delete@example.invalid',null,'Tutor','','','waitlist-v4');
select public.waitlist_register('Synthetic','hold@example.invalid',null,'Tutor','','','waitlist-v4');
reset role;
insert into public.waitlist(nome,email,perfil,source,campaign,consent_version,created_at)
 select 'Synthetic','day'||d||'@example.invalid','Tutor','','','waitlist-v4',now()-d*interval '1 day'
 from unnest(array[179,180,181]) d;
select pg_temp.assert_true(not exists(select from bidu_private.recipients() where email in ('day180@example.invalid','day181@example.invalid')));
SQL
echo 'LIFECYCLE PASS 01 default quarantine, synthetic signup and recipient cutoff'
# Backup predates revocation, deletion, legal preservation and retention purge.
run pg_dump -U postgres -d bidu_privacy_test -Fc --exclude-schema=cron --exclude-extension=pg_cron -f /tmp/older.dump
db <<'SQL'
begin;
do $$ begin
  begin
    perform bidu_private.hold_evidence('hold@example.invalid','Synthetic basis',now()+interval '1 day','infinity');
    raise exception 'infinite hold accepted';
  exception when check_violation then null; end;
end $$;
select bidu_private.hold_evidence('hold@example.invalid','Synthetic basis',now()+interval '2 days',now()+interval '7 days');
select bidu_private.hold_evidence('hold@example.invalid','Synthetic basis',now()+interval '2 days',now()+interval '7 days');
set local role bidu_privacy_operator;
select bidu_private.review_evidence('hold@example.invalid',now()+interval '3 days');
select bidu_private.withdraw('hold@example.invalid','revoked');
reset role;
select bidu_private.withdraw('delete@example.invalid','deleted');
select bidu_private.withdraw('delete@example.invalid','deleted');
select bidu_private.purge_waitlist();
commit;
SQL
echo 'LIFECYCLE PASS 02 bounded legal hold and idempotent withdrawal'
# Hold revocation open while an independent registration is demonstrably waiting.
(
  db <<'SQL'
begin;
select bidu_private.withdraw('race@example.invalid','revoked');
\! touch /tmp/lifecycle-revoked
\! while [ ! -e /tmp/lifecycle-release ]; do sleep 0.1; done
commit;
SQL
) &
blocker=$!
trap 'run touch /tmp/lifecycle-release; wait "$blocker" || true' EXIT
for i in {1..80}; do if run test -e /tmp/lifecycle-revoked; then break; fi; sleep 0.1; done
run test -e /tmp/lifecycle-revoked
db -c "set application_name='lifecycle_race'; set role service_role; select public.waitlist_register('Other',' RACE@example.invalid ',null,'Tutor','','','waitlist-v4')" &
writer=$!
for i in {1..80}; do
  if [[ $(db -c "select count(*) from pg_stat_activity where application_name='lifecycle_race' and wait_event_type='Lock'") == 1 ]]; then waited=1; break; fi
  sleep 0.1
done
[[ ${waited:-0} == 1 ]]
run touch /tmp/lifecycle-release
wait "$blocker"
wait "$writer"
trap - EXIT
echo 'LIFECYCLE PASS 03 concurrent signup waits for committed withdrawal'
db <<'SQL'
do $$
declare r text; op text;
begin
  if (select count(*) from public.waitlist where email in ('race@example.invalid','hold@example.invalid','delete@example.invalid','day180@example.invalid','day181@example.invalid')) <> 0
    or not exists(select from public.waitlist where email='day179@example.invalid')
    or not exists(select from bidu_history.evidence where consent_version='waitlist-v4' and last_reviewed_at is not null)
    then raise exception 'disposition or retention mismatch'; end if;
  if not exists(select from bidu_history.suppression where subject=bidu_private.subject_key('race@example.invalid') and reason='revoked')
    or (select count(*) from bidu_history.suppression where subject=bidu_private.subject_key('delete@example.invalid') and reason='deleted')<>1 then
    raise exception 'suppression evidence missing'; end if;
  foreach r in array array['anon','authenticated','service_role'] loop
    execute format('set local role %I',r);
    foreach op in array array['select * from public.waitlist','select * from bidu_history.evidence',
      'delete from bidu_history.suppression','select * from bidu_private.recipients()',
      'select bidu_private.reconcile(null)','select bidu_private.withdraw(null,null)',
      'update bidu_collection_private.gate set opened=true','select * from bidu_private.recovery_permit',
      'select bidu_private.history_digest()','delete from public.waitlist'] loop
      begin execute op; raise exception 'unauthorized access'; exception when insufficient_privilege then null; end;
    end loop;
    if r <> 'service_role' then
      begin perform public.waitlist_register(null,null,null,null,null,null,null); raise exception 'unauthorized RPC';
      exception when insufficient_privilege then null; end;
    end if;
    reset role;
  end loop;
end $$;
SQL
echo 'LIFECYCLE PASS 04 retention, consent evidence and duplicate suppression'
echo 'LIFECYCLE PASS 05 role isolation including BYPASSRLS'
run createdb -U postgres lifecycle_restore
run pg_restore --exit-on-error -U postgres -d lifecycle_restore /tmp/older.dump
[[ $(target -c 'select bidu_private.reconciled()') == f ]]
echo 'LIFECYCLE PASS 06 older logical restore starts in quarantine'
docker cp supabase/waitlist-recover.sh "$c:/tmp/recover.sh"
recover(){ run env PGUSER=postgres PGDATABASE=lifecycle_restore bash /tmp/recover.sh "$@"; }
digest=$(db -c "select encode(bidu_private.history_digest(),'hex')")
run pg_dump -U postgres -d bidu_privacy_test -Fc --data-only -n bidu_history -f /tmp/current.dump
if recover /tmp/missing.dump "$digest"; then exit 1; fi
if recover /tmp/older.dump "$digest"; then exit 1; fi
if target -c 'select * from bidu_private.recipients()' >/dev/null 2>&1; then exit 1; fi
echo 'LIFECYCLE PASS 07 unavailable or stale history blocks communications'
recover /tmp/current.dump "$digest"
recover /tmp/current.dump "$digest"
target <<'SQL'
do $$
begin
  if exists(select * from bidu_private.lifecycle_expected except select * from public.waitlist)
    then raise exception 'historical consent changed'; end if;
  if not bidu_private.reconciled() or (select opened from bidu_collection_private.gate where id)
    or exists(select from public.waitlist where email in ('race@example.invalid','hold@example.invalid','delete@example.invalid','day180@example.invalid','day181@example.invalid'))
    or not exists(select from bidu_private.recipients() where email='day179@example.invalid')
    or not exists(select from bidu_history.evidence where subject=bidu_private.subject_key('hold@example.invalid')) then
    raise exception 'restore reconciliation incorrect';
  end if;
end $$;
\echo 'LIFECYCLE PASS 08 replay reconciles post-backup events and expired rows idempotently'
-- Advance the synthetic evidence decision beyond its review date.
update bidu_history.evidence set decided_at=now()-interval '2 days',review_at=now()-interval '1 day';
select bidu_private.purge_waitlist();
do $$ begin if exists(select from bidu_history.evidence) then raise exception 'missed review retained'; end if; end $$;
SQL
echo 'LIFECYCLE PASS 09 overdue review discards historical evidence'
echo 'LIFECYCLE_PASS: 9/9'
