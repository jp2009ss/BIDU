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

# SITE.5.1: real logical backup/restore, synthetic data only, no network access.
node --input-type=module <<'JS'
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {randomBytes,createCipheriv,createDecipheriv} from 'node:crypto';
import {mkdtempSync,writeFileSync,readFileSync,rmSync,statSync,utimesSync,readdirSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const container=process.env.BIDU_SITE4_CONTAINER;
assert.match(container,/^bidu-site4-[0-9]+$/);
const dir=mkdtempSync(join(tmpdir(),'bidu-site51-'));
const key=randomBytes(32);
const magic=Buffer.from('BIDU-AES-GCM-1');
function run(args,input){
 const result=spawnSync('docker',['exec','-i',container,...args],{input,maxBuffer:16*1024*1024});
 if(result.error||result.status!==0) throw Error('disposable PostgreSQL command failed: '+args[0]);
 return result.stdout;
}
function sql(database,query){
 return run(['psql','-X','-At','-v','ON_ERROR_STOP=1','-U','postgres','-d',database,'-c',query]).toString().trim();
}
function seal(data){
 const iv=randomBytes(12), cipher=createCipheriv('aes-256-gcm',key,iv);
 cipher.setAAD(magic);
 return Buffer.concat([magic,iv, cipher.update(data),cipher.final(),cipher.getAuthTag()]);
}
function open(data,k=key){
 assert(data.subarray(0,magic.length).equals(magic));
 assert(data.length>=magic.length+28);
 const decipher=createDecipheriv('aes-256-gcm',k,data.subarray(magic.length,magic.length+12));
 decipher.setAAD(magic);
 decipher.setAuthTag(data.subarray(-16));
 return Buffer.concat([decipher.update(data.subarray(magic.length+12,-16)),decipher.final()]);
}
const snapshot="select coalesce(jsonb_agg(to_jsonb(w) order by email),'[]'::jsonb)::text from public.waitlist w";
try{
 const source=sql('site4',snapshot);
 assert.equal(JSON.parse(source).length,9);
 assert(JSON.parse(source).every(x=>x.email.endsWith('@example.invalid')));
 const dump=run(['pg_dump','-U','postgres','-d','site4','-Fc','-t','public.waitlist']);
 const file=join(dir,'current.bidu.enc');
 writeFileSync(file,seal(dump),{mode:0o600,flag:'wx'});
 const encrypted=readFileSync(file);
 assert.equal(statSync(file).mode&0o777,0o600);
 assert.deepEqual(open(encrypted),dump);
 assert(!encrypted.includes(Buffer.from('site4-tutor@example.invalid')));
 console.log('SITE51 PASS 01 logical dump encrypted and authenticated with restricted file permissions');
 assert.throws(()=>open(encrypted,randomBytes(32)));
 const tampered=Buffer.from(encrypted);tampered[magic.length+12]^=1;
 assert.throws(()=>open(tampered));
 console.log('SITE51 PASS 02 wrong key and tampered ciphertext rejected');
 run(['createdb','-U','postgres','site51_restore']);
 run(['pg_restore','-U','postgres','-d','site51_restore','--exit-on-error'],open(encrypted));
 assert.equal(sql('site51_restore',snapshot),source);
 assert.equal(sql('site51_restore',"select relrowsecurity from pg_class where oid='public.waitlist'::regclass"),'t');
 assert.equal(sql('site51_restore',"select has_table_privilege('anon','public.waitlist','SELECT') or has_table_privilege('authenticated','public.waitlist','SELECT') or has_table_privilege('service_role','public.waitlist','DELETE')"),'f');
 console.log('SITE51 PASS 03 real pg_restore preserves all records, RLS and sampled grants');
 // Newer synthetic events, deliberately independent of the older encrypted dump.
 sql('site51_restore',"create schema recovery_private; revoke all on schema recovery_private from public,anon,authenticated,service_role; create table recovery_private.events(email text primary key,kind text not null check(kind in ('delete','revoke'))); revoke all on recovery_private.events from public,anon,authenticated,service_role; insert into recovery_private.events values ('site4-care@example.invalid','delete'),('site4-tutor@example.invalid','revoke');");
 sql('site51_restore',"delete from public.waitlist w using recovery_private.events e where w.email=e.email and e.kind='delete'");
 const restored=JSON.parse(sql('site51_restore',snapshot));
 assert.deepEqual(restored,JSON.parse(source).filter(x=>x.email!=='site4-care@example.invalid'));
 console.log('SITE51 PASS 04 newer deletion applied without altering other restored evidence');
 const eligible=JSON.parse(sql('site51_restore',"select coalesce(jsonb_agg(w.email order by w.email),'[]'::jsonb) from public.waitlist w where not exists(select 1 from recovery_private.events e where e.email=w.email)"));
 assert.equal(eligible.length,7);
 assert(!eligible.includes('site4-tutor@example.invalid')&&!eligible.includes('site4-care@example.invalid'));
 console.log('SITE51 PASS 05 newer revocation excluded from simulated recipient selection');
 // Exercise disposal using a synthetic 7-day backup lifetime, not an approved policy.
 const now=Date.now(), limit=7*86400000;
 const expired=join(dir,'expired.bidu.enc');
 writeFileSync(expired,seal(dump),{mode:0o600,flag:'wx'});
 utimesSync(expired,new Date(now-limit-86400000),new Date(now-limit-86400000));
 for(const name of readdirSync(dir)){
  const p=join(dir,name),s=statSync(p);
  if(name.endsWith('.bidu.enc')&&s.isFile()&&s.mtimeMs<=now-limit)rmSync(p);
 }
 assert.deepEqual(readdirSync(dir),['current.bidu.enc']);
 console.log('SITE51 PASS 06 synthetic expired backup removed while current backup retained');
}finally{
 key.fill(0);
 rmSync(dir,{recursive:true,force:true});
}
console.log('SITE51_BACKUP_PASS: 6/6');
JS

# SITE.5.6: prototype gate, disposable database only. Never deploy this test SQL.
db <<'SQL'
CREATE SCHEMA site56_private;
REVOKE ALL ON SCHEMA site56_private FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE site56_private.gate(id boolean PRIMARY KEY CHECK(id), opened boolean NOT NULL DEFAULT false);
INSERT INTO site56_private.gate(id) VALUES(true);
REVOKE ALL ON site56_private.gate FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION site56_private.guard_insert() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $guard$
DECLARE allowed boolean;
BEGIN
 SELECT opened INTO allowed FROM site56_private.gate WHERE id=true FOR SHARE;
 IF allowed IS DISTINCT FROM true THEN RAISE EXCEPTION 'collection closed' USING ERRCODE='55000'; END IF;
 RETURN NEW;
END $guard$;
REVOKE ALL ON FUNCTION site56_private.guard_insert() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER site56_gate BEFORE INSERT ON public.waitlist FOR EACH ROW EXECUTE FUNCTION site56_private.guard_insert();
SQL
node --input-type=module <<'JS'
import assert from 'node:assert/strict';
import {spawn,spawnSync} from 'node:child_process';
const c=process.env.BIDU_SITE4_CONTAINER;
assert.match(c,/^bidu-site4-[0-9]+$/);
const args=['exec','-i',c,'psql','-X','-At','-v','ON_ERROR_STOP=1','-U','postgres','-d','site4'];
function sql(query,ok=true){
 const r=spawnSync('docker',[...args,'-c',query],{encoding:'utf8',timeout:15000});
 assert.ifError(r.error);
 if(ok)assert.equal(r.status,0,r.stderr);else assert.notEqual(r.status,0);
 return r;
}
const insert=(email)=>"SET ROLE service_role; INSERT INTO public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version) VALUES ('Synthetic gate','"+email+"',null,'Tutor','','','waitlist-v4')";
function count(email){return sql("select count(*) from public.waitlist where email='"+email+"'").stdout.trim();}
const rejected=sql(insert('site56-closed@example.invalid'),false);
assert.match(rejected.stderr,/collection closed/);
assert.equal(count('site56-closed@example.invalid'),'0');
console.log('SITE56 PASS 01 default closed gate rejects direct server insert');
for(const role of ['anon','authenticated','service_role']){
 const r=sql('SET ROLE '+role+'; UPDATE site56_private.gate SET opened=true;',false);
 assert.match(r.stderr,/permission denied/);
}
console.log('SITE56 PASS 02 unprivileged roles cannot reopen gate');
sql('UPDATE site56_private.gate SET opened=true');
sql(insert('site56-open@example.invalid'));
assert.equal(count('site56-open@example.invalid'),'1');
console.log('SITE56 PASS 03 authorized reopening permits insert');
// Coordinate real sessions: close holds row lock, writer waits, then sees committed closed state.
const closer=spawn('docker',args,{stdio:['pipe','pipe','pipe']});
let closeOutput='',closeErr='';
closer.stdout.on('data',b=>closeOutput+=b);closer.stderr.on('data',b=>closeErr+=b);
const closeDone=new Promise((resolve,reject)=>{closer.once('error',reject);closer.once('close',resolve);});
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
let writer;
try{
 closer.stdin.write("BEGIN; UPDATE site56_private.gate SET opened=false; SELECT 'LOCK_HELD';\n");
 for(let i=0;i<100&&!closeOutput.includes('LOCK_HELD');i++)await sleep(50);
 assert(closeOutput.includes('LOCK_HELD'),closeErr);
 writer=spawn('docker',[...args,'-c',"SET lock_timeout='8s'; "+insert('site56-race@example.invalid')],{stdio:['ignore','pipe','pipe']});
 let writerErr='';writer.stderr.on('data',b=>writerErr+=b);
 const writerDone=new Promise((resolve,reject)=>{writer.once('error',reject);writer.once('close',resolve);});
 let waiting=false;
 for(let i=0;i<60;i++){
  const r=sql("SELECT count(*) FROM pg_stat_activity WHERE datname='site4' AND pid<>pg_backend_pid() AND wait_event_type='Lock' AND query LIKE '%site56-race@example.invalid%'");
  if(Number(r.stdout.trim())>0){waiting=true;break;}
  await sleep(50);
 }
 assert(waiting,'writer did not wait on closure lock');
 closer.stdin.end('COMMIT;\n');
 assert.equal(await closeDone,0,closeErr);
 assert.notEqual(await writerDone,0);
 assert.match(writerErr,/collection closed/);
 assert.equal(count('site56-race@example.invalid'),'0');
 console.log('SITE56 PASS 04 concurrent writer waits for close and is rejected');
}finally{
 closer.stdin.destroy();closer.kill();if(writer)writer.kill();
}
sql('DELETE FROM site56_private.gate');
assert.match(sql(insert('site56-missing@example.invalid'),false).stderr,/collection closed/);
assert.equal(count('site56-missing@example.invalid'),'0');
console.log('SITE56 PASS 05 missing gate row fails closed');
console.log('SITE56_GATE_PASS: 5/5');
JS

# Reverse lock order: an insert already holding the gate lock can commit before closure.
# The administrator must not report closure until its transaction commits.
db -c "INSERT INTO site56_private.gate(id,opened) VALUES(true,true)"
node --input-type=module <<'JS'
import assert from 'node:assert/strict';
import {spawn,spawnSync} from 'node:child_process';
const c=process.env.BIDU_SITE4_CONTAINER;
assert.match(c,/^bidu-site4-[0-9]+$/);
const args=['exec','-i',c,'psql','-X','-At','-v','ON_ERROR_STOP=1','-U','postgres','-d','site4'];
function sql(query,ok=true){
 const r=spawnSync('docker',[...args,'-c',query],{encoding:'utf8',timeout:15000});
 assert.ifError(r.error);
 if(ok)assert.equal(r.status,0,r.stderr);else assert.notEqual(r.status,0);
 return r;
}
const insert=(email)=>"SET ROLE service_role; INSERT INTO public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version) VALUES ('Synthetic gate','"+email+"',null,'Tutor','','','waitlist-v4')";
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const writer=spawn('docker',args,{stdio:['pipe','pipe','pipe']});
let out='',err='';
writer.stdout.on('data',b=>out+=b);writer.stderr.on('data',b=>err+=b);
const done=new Promise((resolve,reject)=>{writer.once('error',reject);writer.once('close',resolve);});
let closer;
try{
 writer.stdin.write("BEGIN; "+insert('site57-before@example.invalid')+"; SELECT 'WRITER_LOCKED';\n");
 for(let i=0;i<100&&!out.includes('WRITER_LOCKED');i++)await sleep(50);
 assert(out.includes('WRITER_LOCKED'),err);
 const timeout=sql("SET lock_timeout='250ms'; UPDATE site56_private.gate SET opened=false",false);
 assert.match(timeout.stderr,/lock timeout/);
 assert.equal(sql("SELECT opened FROM site56_private.gate").stdout.trim(),'t');
 console.log('SITE57 PASS 01 closure timeout does not falsely report closed');
 closer=spawn('docker',[...args,'-c',"SET lock_timeout='8s'; UPDATE site56_private.gate SET opened=false /* site57_closer */"],{stdio:['ignore','pipe','pipe']});
 let cerr='';closer.stderr.on('data',b=>cerr+=b);
 const cd=new Promise((resolve,reject)=>{closer.once('error',reject);closer.once('close',resolve);});
 let waiting=false;
 for(let i=0;i<60;i++){
  if(Number(sql("SELECT count(*) FROM pg_stat_activity WHERE datname='site4' AND pid<>pg_backend_pid() AND wait_event_type='Lock' AND query LIKE '%site57_closer%'").stdout.trim())>0){waiting=true;break;}
  await sleep(50);
 }
 assert(waiting,'closure must wait for existing writer');
 writer.stdin.end('COMMIT;\n');
 assert.equal(await done,0,err);assert.equal(await cd,0,cerr);
 assert.equal(sql("SELECT count(*) FROM public.waitlist WHERE email='site57-before@example.invalid'").stdout.trim(),'1');
 assert.equal(sql("SELECT opened FROM site56_private.gate").stdout.trim(),'f');
 console.log('SITE57 PASS 02 earlier writer commits before acknowledged closure');
 assert.match(sql(insert('site57-after@example.invalid'),false).stderr,/collection closed/);
 assert.equal(sql("SELECT count(*) FROM public.waitlist WHERE email='site57-after@example.invalid'").stdout.trim(),'0');
 console.log('SITE57 PASS 03 no later insert after committed closure');
}finally{
 writer.stdin.destroy();writer.kill();if(closer)closer.kill();
}
console.log('SITE57_LOCK_PASS: 3/3');
JS
