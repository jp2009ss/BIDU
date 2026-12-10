#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
[[ ! -e supabase/.temp/project-ref ]] || { echo "Refusing linked workspace"; exit 1; }
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
{ echo 'begin;'; cat supabase/migration-src/01_schema.sql supabase/migration-src/02_security_integrity.sql supabase/migration-src/03_rpc.sql; echo 'commit;'; } > "$tmp"
cmp "$tmp" supabase/migrations/20261210011939_mvp_schema.sql
{ echo 'begin;'; cat supabase/migration-src/04_request_subject.sql; echo 'commit;'; } > "$tmp"
cmp "$tmp" supabase/migrations/20261210012837_request_subject.sql
echo "Both versioned migrations match sources byte for byte."
