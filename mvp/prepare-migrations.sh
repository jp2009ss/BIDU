#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
[[ ! -e supabase/.temp/project-ref ]] || { echo "Refusing linked workspace"; exit 1; }
# The exact initial migration generated in passing run 48447413601 is now committed.
# Prevent source drift; subsequent changes belong in separate numbered migrations.
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
{ echo 'begin;'; cat supabase/migration-src/01_schema.sql supabase/migration-src/02_security_integrity.sql supabase/migration-src/03_rpc.sql; echo 'commit;'; } > "$tmp"
cmp "$tmp" "supabase/migrations/20261210011939_mvp_schema.sql"
echo "Baseline migration matches original sources."

# Use CLI to create the corrective migration in the disposable workspace.
# Baseline remains immutable; correction is versioned as source until CI confirms it.
command -v supabase >/dev/null
supabase migration new request_subject
file=$(find supabase/migrations -maxdepth 1 -name '*_request_subject.sql')
[[ -n "$file" && -f "$file" ]]
{ echo 'begin;'; cat supabase/migration-src/04_request_subject.sql; echo 'commit;'; } > "$file"
echo "Prepared incremental correction: $file"
