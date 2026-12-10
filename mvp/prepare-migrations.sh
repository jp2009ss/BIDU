#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
command -v supabase >/dev/null || { echo "Supabase CLI required"; exit 1; }
[[ ! -e supabase/.temp/project-ref ]] || { echo "Refusing linked workspace"; exit 1; }
mkdir -p supabase/migrations
if compgen -G 'supabase/migrations/*.sql' >/dev/null; then echo "Existing migrations: review manually; no overwrite"; exit 1; fi
supabase migration new mvp_schema
file=$(find supabase/migrations -maxdepth 1 -name '*_mvp_schema.sql')
[[ -n "$file" && -f "$file" ]]
# One transaction, deterministic source order; avoids CLI timestamp collisions.
{ echo 'begin;'; cat supabase/migration-src/01_schema.sql supabase/migration-src/02_security_integrity.sql supabase/migration-src/03_rpc.sql; echo 'commit;'; } > "$file"
printf 'Generated local candidate: %s\n' "$file"
