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
recover(){ run env -i PATH=/usr/bin:/bin bash /tmp/recover.sh "$1" "/tmp/$2.manifest" "/tmp/$2.sig"; }
deny(){ if "$@" >/dev/null 2>&1; then echo 'Expected refusal' >&2; exit 1; fi; }
digest=$(db -c "select encode(bidu_private.history_digest(),'hex')")
run pg_dump -U postgres -d bidu_privacy_test -Fc --data-only -n bidu_history -f /tmp/current.dump
trust=/run/bidu-recovery
run install -d -m 700 "$trust"
identity=$(target -c "select system_identifier||' '||oid from pg_control_system(),pg_database where datname=current_database()")
run bash -ec 'umask 077; echo "synthetic $1" > /run/bidu-recovery/target; touch /run/bidu-recovery/lock' _ "$identity"
# Published RFC 8032 test vector 1, deliberately public, never an operational key.
run bash -ec 'umask 077; printf "%s" "$1" | openssl base64 -d -A > /tmp/vector.der
  openssl pkey -inform DER -in /tmp/vector.der -pubout -out /run/bidu-recovery/signer.pem' _ 'MC4CAQAwBQYDK2VwBCIEIJ1hsZ3v/VpguoRK9JLsLMREScVpezJpGXA7rAMcrn9g'
sign(){
  run bash -ec 'h=$(sha256sum "$5" | cut -d" " -f1)
    echo "BIDU1 $2 $3 $4 $h" > "/tmp/$1.manifest"
    openssl pkeyutl -sign -rawin -inkey /tmp/vector.der -keyform DER -in "/tmp/$1.manifest" -out "/tmp/$1.sig"' _ "$@"
}
publish(){
  run bash -ec 'umask 077; h=$(sha256sum "/tmp/$1.manifest" | cut -d" " -f1)
    echo "$2 $h $(($(date +%s)+600))" > /run/bidu-recovery/latest' _ "$@"
}
sign current synthetic 2 "$digest" /tmp/current.dump
publish current 2
deny recover /tmp/missing.dump current
deny recover /tmp/older.dump current
deny target -c 'select * from bidu_private.recipients()'
echo 'LIFECYCLE PASS 07 unavailable or stale history blocks communications'
recover /tmp/current.dump current
recover /tmp/current.dump current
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
begin;
update bidu_history.evidence set decided_at=now()-interval '2 days',review_at=now()-interval '1 day';
select bidu_private.purge_waitlist();
do $$ begin if exists(select from bidu_history.evidence) then raise exception 'missed review retained'; end if; end $$;
rollback;
SQL
echo 'LIFECYCLE PASS 09 overdue review discards historical evidence'
echo 'LIFECYCLE_PASS: 9/9'

# Destination refusals must preserve even an already-issued permit.
args=(/tmp/current.dump /tmp/current.manifest /tmp/current.sig)
deny run env -i PATH=/usr/bin:/bin PGHOST=127.0.0.1 bash /tmp/recover.sh "${args[@]}"
deny run env -i PATH=/usr/bin:/bin PGDATABASE=bidu_privacy_test bash /tmp/recover.sh "${args[@]}"
run bash -ec 'cp /run/bidu-recovery/target /tmp/target.valid; echo "synthetic 1 1" > /run/bidu-recovery/target'
deny recover /tmp/current.dump current
[[ $(target -c 'select bidu_private.reconciled()') == t ]]
run cp /tmp/target.valid "$trust/target"
echo 'SITE66 PASS 01 destination and libpq validation precede mutations'

sign older synthetic 1 "$digest" /tmp/current.dump
deny recover /tmp/current.dump older
sign foreign other 2 "$digest" /tmp/current.dump
publish foreign 2
deny recover /tmp/current.dump foreign
publish current 2
run cp /tmp/current.sig /tmp/older.sig
publish older 1
deny recover /tmp/current.dump older
run mv "$trust/latest" /tmp/offline-reference
deny recover /tmp/current.dump current
[[ $(target -c 'select bidu_private.reconciled()') == f ]]
run mv /tmp/offline-reference "$trust/latest"
publish current 2
echo 'SITE66 PASS 02 signed sequence, origin, signature and independent reference'

before=$(target -c "select encode(bidu_private.history_digest(),'hex')")
sign mismatch synthetic 3 "$(printf '%064d' 0)" /tmp/current.dump
publish mismatch 3
deny recover /tmp/current.dump mismatch
[[ $(target -c "select encode(bidu_private.history_digest(),'hex')") == "$before" ]]
deny target -c 'select * from bidu_private.recipients()'
# A duly authenticated but unreadable archive must not commit the preceding history deletions.
run bash -c 'echo invalid > /tmp/unreadable.dump'
sign invalid synthetic 4 "$digest" /tmp/unreadable.dump
publish invalid 4
deny recover /tmp/unreadable.dump invalid
[[ $(target -c "select encode(bidu_private.history_digest(),'hex')") == "$before" ]]
sign valid synthetic 5 "$digest" /tmp/current.dump
publish valid 5
recover /tmp/current.dump valid
echo 'SITE66 PASS 03 partial decode and failed reconciliation roll back'

target -c 'update bidu_collection_private.gate set opened=true'
docker restart --time 10 "$c" >/dev/null
for i in {1..50}; do
  if run pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; then break; fi
  sleep 0.2
done
[[ $(target -c 'select bidu_private.reconciled()') == f ]]
deny target -c 'set role bidu_communications; select * from bidu_private.recipients()'
deny target -c "set role service_role; select public.waitlist_register('Synthetic','restart@example.invalid',null,'Tutor','','','waitlist-v4')"
recover /tmp/current.dump valid
[[ $(target -c 'select bidu_private.reconciled()') == t ]]
echo 'SITE66 PASS 04 actual PostgreSQL restart invalidates registration and communications'

# Two PostgreSQL sessions. Observe the wait in pg_stat_activity before releasing the writer.
race(){
  local change=$1 read_sql=$2 finish=$3 expected=$4
  run rm -f /tmp/transaction-held /tmp/finish-transaction
  (
    target <<SQL
begin;
$change
\! touch /tmp/transaction-held
\! timeout 15 sh -c 'until test -e /tmp/finish-transaction; do sleep 0.1; done'
$finish;
SQL
  ) >/dev/null &
  local first=$!
  for i in {1..60}; do if run test -e /tmp/transaction-held; then break; fi; sleep 0.1; done
  run test -e /tmp/transaction-held
  (target -c "set application_name='site66_waiter'; set statement_timeout='12s'; $read_sql" | run tee /tmp/observed >/dev/null) &
  local second=$! waiting=0
  for i in {1..60}; do
    if [[ $(target -c "select count(*) from pg_stat_activity where application_name='site66_waiter' and wait_event_type='Lock'") == 1 ]]; then waiting=1; break; fi
    sleep 0.1
  done
  run touch /tmp/finish-transaction
  wait "$first"
  wait "$second"
  [[ $waiting == 1 && $(run cat /tmp/observed) == "$expected" ]]
}
insert="select public.waitlist_register('Synthetic','count@example.invalid',null,'Tutor','','','waitlist-v4');"
target -c 'update bidu_collection_private.gate set opened=true'
# Contended recovery waits in the same gate -> campaign order as registration.
race "$insert" 'do $$ begin perform bidu_private.begin_recovery(); end $$; select count(*) from bidu_private.recovery_permit' rollback 0
recover /tmp/current.dump valid
echo 'SITE66 PASS 05 recovery waits for registration rollback without a deadlock'

selected="set role bidu_communications; select count(*) from bidu_private.recipient_for_dispatch('day179@example.invalid')"
withdraw="select bidu_private.withdraw('day179@example.invalid','revoked');"
race "$withdraw" "$selected" rollback 1
race "$withdraw" "$selected" commit 0
echo 'SITE66 PASS 06 dispatch selection waits for revocation and observes commit or rollback'

target -c 'update bidu_collection_private.gate set opened=true'
count_before=$(target -c 'set role service_role; select public.waitlist_public_count()')
target -c "set role service_role; $insert $insert" >/dev/null
[[ $(target -c 'set role service_role; select public.waitlist_public_count()') == "$((count_before+1))" ]]
echo 'SITE66 PASS 07 service RPC count reflects one committed duplicate-safe signup'

race "select * from bidu_private.recipient_for_dispatch('count@example.invalid');" \
     "do \$\$ begin perform bidu_private.withdraw('count@example.invalid','revoked'); end \$\$; select count(*) from bidu_private.recipient_for_dispatch('count@example.invalid')" commit 0
echo 'SITE66 PASS 08 withdrawal waits for in-flight selection; next dispatch is denied'

race "select bidu_private.withdraw('stale@example.invalid','revoked');" \
  "begin isolation level repeatable read; do \$\$ begin
     perform public.waitlist_register('Synthetic','stale@example.invalid',null,'Tutor','','','waitlist-v4');
     raise exception 'expected transaction abort';
   exception when serialization_failure then null; end \$\$; rollback; select 'retryable'" commit retryable
target -c "set role service_role; select public.waitlist_register('Synthetic','stale@example.invalid',null,'Tutor','','','waitlist-v4')" >/dev/null
[[ $(target -c "select count(*) from public.waitlist where email='stale@example.invalid'") == 0 ]]
echo 'SITE66 PASS 09 stale snapshot returns a retryable abort and fresh retry preserves withdrawal'


target -c 'update bidu_collection_private.gate set opened=true'
race "update bidu_history.campaign set closes_at=clock_timestamp() where singleton;" \
     'set role bidu_communications; select count(*) from bidu_private.recipients()' commit 0
deny target -c "set role service_role; $insert"
echo 'SITE66 PASS 10 committed campaign cutoff blocks signup and recipient selection'

target <<'SQL'
begin;
-- Move synthetic timestamps together to model a backup and suppression older than the window.
update public.waitlist set created_at=now()-interval '181 days' where email='preserve-waitlist-v4@example.invalid';
update bidu_history.suppression set recorded_at=now()-interval '180 days';
select bidu_private.purge_waitlist();
do $$ begin
  if exists(select from bidu_history.suppression where subject=bidu_private.subject_key('delete@example.invalid'))
    or not exists(select from bidu_history.suppression where subject=bidu_private.subject_key('hold@example.invalid'))
    or exists(select from public.waitlist where email='preserve-waitlist-v4@example.invalid') then raise exception 'expiry mismatch'; end if;
end $$;
commit;
SQL
echo 'SITE66 PASS 11 suppression expires at cutoff and active legal evidence survives'
deny recover /tmp/current.dump valid
[[ $(target -c 'select bidu_private.reconciled()') == f ]]
[[ $(target -c "select count(*) from public.waitlist where email='count@example.invalid'") == 0 ]]
echo 'SITE66 PASS 12 repeated checkpoint cannot replace newer local history'

target <<'SQL'
do $$ begin
  if exists(select from pg_stat_database where datname=current_database() and deadlocks<>0)
    or exists(select from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where p.prosecdef and (n.nspname in ('bidu_private','bidu_collection_private')
        or (n.nspname='public' and p.proname like 'waitlist_%'))
      and not coalesce('search_path=""'=any(p.proconfig),false))
    or exists(select from pg_class c join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='bidu_history' and c.relkind='r' and not c.relrowsecurity)
    or has_function_privilege('service_role','bidu_private.recipient_for_dispatch(text)','EXECUTE')
    or has_table_privilege('bidu_communications','bidu_history.suppression','SELECT')
    then raise exception 'lock or privilege contract failed'; end if;
end $$;
SQL
echo 'SITE66 PASS 13 database lock counters, RLS and definer search paths'

# The independent source has already discarded the expired subject's suppression.
db <<'SQL'
update bidu_history.suppression set recorded_at=now()-interval '181 days'
where subject=bidu_private.subject_key('day181@example.invalid');
select bidu_private.purge_waitlist();
SQL
[[ $(db -c "select count(*) from bidu_history.suppression where subject=bidu_private.subject_key('day181@example.invalid')") == 0 ]]
db -c 'alter database lifecycle_restore rename to previous_isolated_restore'
run createdb -U postgres lifecycle_restore
run pg_restore --exit-on-error -U postgres -d lifecycle_restore /tmp/older.dump
[[ $(target -c "select count(*) from public.waitlist where email='day181@example.invalid'") == 1 ]]
identity=$(target -c "select system_identifier||' '||oid from pg_control_system(),pg_database where datname=current_database()")
run bash -ec 'echo "synthetic $1" > /run/bidu-recovery/target' _ "$identity"
run pg_dump -U postgres -d bidu_privacy_test -Fc --data-only -n bidu_history -f /tmp/after-expiry.dump
digest=$(db -c "select encode(bidu_private.history_digest(),'hex')")
sign expiry synthetic 6 "$digest" /tmp/after-expiry.dump
publish expiry 6
run sed -i 's/ [0-9]*$/ 1000000000/' "$trust/latest"
deny recover /tmp/after-expiry.dump expiry
deny target -c 'select * from bidu_private.recipients()'
publish expiry 6
recover /tmp/after-expiry.dump expiry
[[ $(target -c "select count(*) from public.waitlist where email in ('day181@example.invalid','delete@example.invalid')") == 0 ]]
[[ $(target -c "select count(*) from public.waitlist where email='day179@example.invalid'") == 1 ]]
echo 'SITE66 PASS 14 fresh restore after suppression expiry rejects stale authority and purges old rows'
