#!/usr/bin/env bash
set -euo pipefail
# Dedicated CI container, no host networking, no published port, no external DB credentials.
name="bidu-privacy-v4-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$"
cleanup(){ docker rm -f "$name" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker run -d --name "$name" --network none -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=bidu_privacy_test postgres:17-alpine >/dev/null
for i in {1..40}; do
  if docker exec "$name" pg_isready -U postgres -d bidu_privacy_test >/dev/null 2>&1; then break; fi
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
# Execute actual production purge function and grants/index, excluding only pg_cron installation and scheduling.
# Cron integration is explicitly not covered in this vanilla PostgreSQL fixture.
sed -e '/^create extension if not exists pg_cron /d' -e '/^select cron.schedule(/d' supabase/waitlist-retention.sql | db
db < tests/privacy-v4-after.sql
echo 'PRIVACY_V4_SQL_PASS: 12/12'
