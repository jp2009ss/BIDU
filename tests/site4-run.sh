#!/usr/bin/env bash
set -euo pipefail
export BIDU_SITE4_CONTAINER="bidu-site4-$$"
export BIDU_SITE4_E2E=1
pid=""
cleanup(){ if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi; docker rm -f "$BIDU_SITE4_CONTAINER" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker run -d --name "$BIDU_SITE4_CONTAINER" --network none -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=site4 postgres:17-alpine >/dev/null
db(){ docker exec -i "$BIDU_SITE4_CONTAINER" psql -X -v ON_ERROR_STOP=1 -U postgres -d site4 "$@"; }
for i in {1..40}; do
 if docker exec "$BIDU_SITE4_CONTAINER" pg_isready -h 127.0.0.1 -U postgres -d site4 >/dev/null 2>&1; then break; fi
 sleep 1
done
db <<'SQL'
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
SQL
db < supabase/waitlist-schema.sql
db < supabase/waitlist-hardening.sql
db < supabase/waitlist-privacy-v4.sql
deno run --allow-env=BIDU_SITE4_CONTAINER --allow-net=127.0.0.1:4175 --allow-run=docker tests/site4-adapter.ts &
pid=$!
for i in {1..20}; do
 if curl -fsS -H 'Origin: http://127.0.0.1:4174' http://127.0.0.1:4175/waitlist >/dev/null; then break; fi
 sleep 1
done
node app/node_modules/@playwright/test/cli.js test --config=tests/site-browser.config.cjs --reporter=list,github
db <<'SQL'
DO $test$
BEGIN
 IF (SELECT count(*) FROM public.waitlist)<>2 THEN RAISE EXCEPTION 'expected two browser registrations'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.waitlist WHERE email='site4-care@example.invalid' AND perfil='Cuidador' AND whatsapp='5511900000000' AND consent_version='waitlist-v4' AND consent_at IS NOT NULL AND source='' AND campaign='') THEN RAISE EXCEPTION 'caregiver persistence invalid'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.waitlist WHERE email='site4-tutor@example.invalid' AND perfil='Tutor' AND whatsapp IS NULL AND consent_version='waitlist-v4' AND consent_at IS NOT NULL AND source='' AND campaign='') THEN RAISE EXCEPTION 'tutor persistence invalid'; END IF;
END $test$;
SQL
echo 'SITE4 browser persistence passed'

# Exercise concurrent and duplicate submissions through the real handler.
db -c "CREATE TABLE public.site4_snapshot AS SELECT * FROM public.waitlist;"
node --input-type=module <<'JS'
import assert from 'node:assert/strict';
const send=(email,nome='Pessoa ficticia')=>fetch('http://127.0.0.1:4175/waitlist',{method:'POST',headers:{Origin:'http://127.0.0.1:4174','Content-Type':'application/json'},body:JSON.stringify({nome,email,whatsapp:null,perfil:'Tutor',consent:true,consent_version:'waitlist-v4',captcha:'synthetic'})});
async function accepted(r){assert.equal(r.status,200);assert.deepEqual(await r.json(),{accepted:true});}
await accepted(await send(' SITE4-TUTOR@EXAMPLE.INVALID ','Nome alterado'));
console.log('SITE4 PASS 01 duplicate existing registration accepted without disclosure');
await Promise.all(Array.from({length:4},()=>send('site4-race@example.invalid').then(accepted)));
console.log('SITE4 PASS 02 concurrent same-email requests accepted');
await Promise.all(Array.from({length:4},(_,i)=>send('site4-parallel-'+i+'@example.invalid').then(accepted)));
console.log('SITE4 PASS 03 concurrent distinct-email requests accepted');
JS
db <<'SQL'
DO $test$
BEGIN
 IF EXISTS (SELECT * FROM public.site4_snapshot EXCEPT SELECT * FROM public.waitlist) THEN RAISE EXCEPTION 'original consent or registration overwritten'; END IF;
 IF (SELECT count(*) FROM public.waitlist WHERE email='site4-race@example.invalid')<>1 OR (SELECT count(*) FROM public.waitlist WHERE email LIKE 'site4-parallel-%@example.invalid')<>4 OR (SELECT count(*) FROM public.waitlist)<>7 THEN RAISE EXCEPTION 'concurrent persistence incorrect'; END IF;
 RAISE NOTICE 'SITE4 PASS 04 original records preserved and uniqueness enforced';
END $test$;
BEGIN;
DO $test$
DECLARE r text; removed integer;
BEGIN
 FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
  EXECUTE format('SET LOCAL ROLE %I',r);
  BEGIN
   DELETE FROM public.waitlist WHERE email='site4-tutor@example.invalid';
   RAISE EXCEPTION 'unauthorized individual delete allowed: %',r;
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  RESET ROLE;
 END LOOP;
 RAISE NOTICE 'SITE4 PASS 05 unauthorized individual delete denied';
 DELETE FROM public.waitlist WHERE email='site4-tutor@example.invalid';
 GET DIAGNOSTICS removed=ROW_COUNT;
 IF removed<>1 THEN RAISE EXCEPTION 'expected exactly one deletion'; END IF;
 IF EXISTS(SELECT 1 FROM public.waitlist WHERE email='site4-tutor@example.invalid') OR (SELECT count(*) FROM public.waitlist)<>6 OR EXISTS(SELECT * FROM public.site4_snapshot WHERE email<>'site4-tutor@example.invalid' EXCEPT SELECT * FROM public.waitlist) THEN RAISE EXCEPTION 'individual deletion affected other records'; END IF;
 RAISE NOTICE 'SITE4 PASS 06 authorized targeted deletion preserves other registrations';
 DELETE FROM public.waitlist WHERE email='site4-tutor@example.invalid';
 GET DIAGNOSTICS removed=ROW_COUNT;
 IF removed<>0 THEN RAISE EXCEPTION 'repeat deletion not idempotent'; END IF;
 RAISE NOTICE 'SITE4 PASS 07 repeat individual deletion harmless';
END $test$;
ROLLBACK;
SQL
echo 'SITE4_EXTRA_PASS: 7/7'

# Fault injection is restricted to the local adapter and synthetic addresses.
node --input-type=module <<'JS'
import assert from 'node:assert/strict';
const send=(email,nome='Pessoa ficticia')=>fetch('http://127.0.0.1:4175/waitlist',{method:'POST',headers:{Origin:'http://127.0.0.1:4174','Content-Type':'application/json'},body:JSON.stringify({nome,email,whatsapp:null,perfil:'Tutor',consent:true,consent_version:'waitlist-v4',captcha:'synthetic'}),signal:AbortSignal.timeout(10000)});
for(const phase of ['before','after']){
 const response=await send('site4-'+phase+'-failure@example.invalid');
 assert.equal(response.status,503);
 assert.deepEqual(await response.json(),{error:'unavailable'});
}
console.log('SITE4 PASS 08 transport failures never return false success');
JS
db <<'SQL'
DO $test$
BEGIN
 IF EXISTS(SELECT 1 FROM public.waitlist WHERE email='site4-before-failure@example.invalid') OR (SELECT count(*) FROM public.waitlist WHERE email='site4-after-failure@example.invalid')<>1 THEN RAISE EXCEPTION 'fault injection persistence mismatch'; END IF;
 RAISE NOTICE 'SITE4 PASS 09 pre-commit failure leaves no row; post-commit loss preserves row';
END $test$;
CREATE TABLE public.site4_fault_snapshot AS SELECT * FROM public.waitlist;
SQL
node --input-type=module <<'JS'
import assert from 'node:assert/strict';
for(const phase of ['before','after']){
 const response=await fetch('http://127.0.0.1:4175/waitlist',{method:'POST',headers:{Origin:'http://127.0.0.1:4174','Content-Type':'application/json'},body:JSON.stringify({nome:'Nome de nova tentativa',email:'site4-'+phase+'-failure@example.invalid',whatsapp:null,perfil:'Tutor',consent:true,consent_version:'waitlist-v4',captcha:'synthetic'}),signal:AbortSignal.timeout(10000)});
 assert.equal(response.status,200);
 assert.deepEqual(await response.json(),{accepted:true});
}
JS
db <<'SQL'
DO $test$
BEGIN
 IF (SELECT count(*) FROM public.waitlist)<>9 OR (SELECT count(*) FROM public.waitlist WHERE email IN ('site4-before-failure@example.invalid','site4-after-failure@example.invalid'))<>2 OR EXISTS(SELECT * FROM public.site4_fault_snapshot EXCEPT SELECT * FROM public.waitlist) THEN RAISE EXCEPTION 'retry duplicated or overwrote existing evidence'; END IF;
 RAISE NOTICE 'SITE4 PASS 10 retry recovers both cases without changing prior consent';
END $test$;
SQL
echo 'SITE4_RECOVERY_PASS: 3/3'

# Model-only revocation exercise, rolled back; no production schema change.
db < tests/site4-revocation.sql
echo 'SITE4_REVOCATION_MODEL_PASS: 4/4'
