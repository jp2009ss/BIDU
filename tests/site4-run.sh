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
