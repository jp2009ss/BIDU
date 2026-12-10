#!/usr/bin/env bash
# Run only inside an offline recovery environment, against a quarantined logical restore.
# PGDATABASE/PGSERVICE identify the isolated target. Authentication belongs in libpq config.
set -euo pipefail
: "${PGDATABASE:?select the quarantined database}"
admin=(psql -X -q -v ON_ERROR_STOP=1)
# Commit quarantine separately so a failed import can never roll it back.
"${admin[@]}" -c 'SELECT bidu_private.begin_recovery()' >/dev/null
[[ $# == 2 && $2 =~ ^[0-9a-f]{64}$ ]] || { echo 'Expected current history archive and independent SHA-256 checkpoint' >&2; exit 2; }
# Stream the authenticated, trusted pg_dump archive. Never commit a partial decode.
# Keep COPY errors, row contents and libpq diagnostics out of operational logs.
if ! (
  set -e
  echo 'BEGIN;'
  echo 'TRUNCATE bidu_history.evidence, bidu_history.suppression, bidu_history.campaign;'
  pg_restore --exit-on-error --data-only --no-owner --no-privileges --schema=bidu_history --file=- "$1" || exit 1
  echo "SELECT bidu_private.reconcile(decode(:'checkpoint','hex'));"
  echo 'COMMIT;'
) 2>/dev/null | "${admin[@]}" -v checkpoint="$2" >/dev/null 2>/dev/null; then
  echo 'Recovery incomplete. Target remains quarantined.' >&2
  exit 1
fi
