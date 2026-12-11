#!/usr/bin/env bash
set -euo pipefail
# Dedicated CI container, no host networking, no published port, no external DB credentials.
name="bidu-privacy-v4-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$"
cleanup(){ docker rm -f "$name" >/dev/null 2>&1 || true; }
trap cleanup EXIT
# Build a disposable PostgreSQL image with the actual pg_cron extension.
docker build -t bidu-privacy-cron:ci - <<'DOCKER'
FROM postgres:17-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-17-cron && rm -rf /var/lib/apt/lists/*
DOCKER
docker run -d --name "$name" --network none -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=bidu_privacy_test bidu-privacy-cron:ci -c shared_preload_libraries=pg_cron -c cron.database_name=bidu_privacy_test -c cron.use_background_workers=on -c cron.timezone=UTC >/dev/null
for i in {1..40}; do
  if docker exec "$name" pg_isready -h 127.0.0.1 -U postgres -d bidu_privacy_test >/dev/null 2>&1; then break; fi
  sleep 1
done
db(){ docker exec -i "$name" psql -X -v ON_ERROR_STOP=1 -U postgres -d bidu_privacy_test "$@"; }
db <<'SQL'
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
SQL
db < supabase/waitlist-schema.sql
db < supabase/waitlist-hardening.sql
db < tests/privacy-v4-before.sql
db < supabase/waitlist-privacy-v4.sql
# Apply the full production SQL, including the actual scheduler.
db < supabase/waitlist-retention.sql
db < tests/privacy-v4-after.sql
db <<'SQL'
DO $test$
DECLARE r text;
BEGIN
 IF (SELECT count(*) FROM cron.job WHERE jobname='bidu-waitlist-retention' AND schedule='0 6 * * *' AND command='select bidu_private.purge_waitlist();' AND active AND database=current_database() AND username=current_user) <> 1 THEN
 RAISE EXCEPTION 'daily cron registration incorrect'; END IF;
 RAISE NOTICE 'PASS 13 actual daily cron registration';
 FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
  EXECUTE format('SET LOCAL ROLE %I',r);
  BEGIN
   PERFORM bidu_private.purge_waitlist();
   RAISE EXCEPTION 'unauthorized purge allowed for %',r;
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  RESET ROLE;
 END LOOP;
 RAISE NOTICE 'PASS 14 all unprivileged roles denied purge';
END $test$;
INSERT INTO public.waitlist(nome,email,whatsapp,perfil,source,campaign,consent_version,created_at,consent_at) VALUES
 ('Old Legacy','old@example.invalid','5511900000003','Tutor','old','old','waitlist-v2',now()-interval '181 days',now()-interval '181 days'),
 ('New Legacy','new@example.invalid','5511900000004','Tutor','old','old','waitlist-v3',now()-interval '179 days',now()-interval '179 days');
SELECT cron.schedule('bidu-ci-retention','5 seconds','select bidu_private.purge_waitlist();');
SQL
# Verify actual background execution rather than invoking the purge manually.
for i in {1..30}; do
  if [[ "$(db -Atc "select count(*) from cron.job_run_details d join cron.job j using(jobid) where j.jobname='bidu-ci-retention' and d.status='succeeded'")" -gt 0 ]]; then break; fi
  sleep 1
done
db <<'SQL'
DO $test$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM cron.job_run_details d JOIN cron.job j USING(jobid) WHERE j.jobname='bidu-ci-retention' AND d.status='succeeded') THEN RAISE EXCEPTION 'cron worker did not succeed'; END IF;
 IF EXISTS (SELECT 1 FROM public.waitlist WHERE email='old@example.invalid') OR NOT EXISTS (SELECT 1 FROM public.waitlist WHERE email='new@example.invalid' AND consent_version='waitlist-v3' AND source='old' AND campaign='old') OR (SELECT count(*) FROM public.waitlist)<>3 THEN RAISE EXCEPTION 'scheduled legacy retention incorrect'; END IF;
 RAISE NOTICE 'PASS 15 actual scheduled purge preserves recent legacy records';
END $test$;
SELECT cron.unschedule('bidu-ci-retention');
SQL
echo 'PRIVACY_V4_SQL_PASS: 15/15'
bash tests/waitlist-lifecycle.sh "$name"
