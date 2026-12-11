#!/usr/bin/env bash
# Local quarantined restores only. The independent custodian provisions /run/bidu-recovery.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
umask 077
reject(){ echo 'Recovery refused; keep the target isolated.' >&2; exit 1; }
[[ $# == 3 ]] || reject
# Reject libpq overrides, including services, conninfo and remote hosts.
[[ -z ${!PG*} ]] || reject
interfaces=(/sys/class/net/*)
[[ ${#interfaces[@]} == 1 && ${interfaces[0]} == /sys/class/net/lo ]] || reject
trust=/run/bidu-recovery
protected(){ [[ ! -L $1 && $(stat -c '%u:%a' -- "$1") == "0:$2" ]]; }
protected "$trust" 700 || reject
for file in target lock; do
  [[ -f "$trust/$file" ]] && protected "$trust/$file" 600 || reject
done
# Custodian publishes latest under the same exclusive lock, outside every restored volume.
exec 9<"$trust/lock"
flock -x -w 5 9 || reject
read -r environment cluster oid extra < "$trust/target"
[[ $environment =~ ^[a-z0-9-]{1,64}$ && $cluster =~ ^[0-9]+$ && $oid =~ ^[0-9]+$ && -z $extra ]] || reject
# Fresh clients use only the pinned Unix socket and literal database name. Recheck
# cluster and database identity in BOTH mutating transactions, in the same session.
admin=(env -i PATH="$PATH" LC_ALL=C psql -X -w -q -h /var/run/postgresql -p 5432 -U postgres
       -d lifecycle_restore -v ON_ERROR_STOP=1 -v cluster="$cluster" -v oid="$oid")
identity="select 1 / ((inet_server_addr() is null and current_database()='lifecycle_restore'
  and (select system_identifier::text from pg_control_system())=:'cluster'
  and (select oid::text from pg_database where datname=current_database())=:'oid')::int);"
{
  echo 'BEGIN;'
  echo "$identity"
  echo 'SELECT bidu_private.begin_recovery(); COMMIT;'
} | "${admin[@]}" >/dev/null 2>&1 || reject
[[ -f $1 && -f $2 && -f $3 ]] || reject
for file in latest signer.pem; do
  [[ -f "$trust/$file" ]] && protected "$trust/$file" 600 || reject
done
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cp -- "$1" "$tmp/history"
cp -- "$2" "$tmp/manifest"
cp -- "$3" "$tmp/signature"
openssl pkeyutl -verify -pubin -inkey "$trust/signer.pem" -rawin -in "$tmp/manifest" \
  -sigfile "$tmp/signature" >/dev/null 2>&1 || reject
read -r version origin sequence digest archive extra < "$tmp/manifest"
[[ $version == BIDU1 && $origin == "$environment" && $sequence =~ ^[1-9][0-9]{0,17}$ &&
   $digest =~ ^[[:xdigit:]]{64}$ && $archive =~ ^[[:xdigit:]]{64}$ && -z $extra ]] || reject
hash(){ sha256sum -- "$1" | cut -d' ' -f1; }
read -r current fingerprint expires extra < "$trust/latest"
[[ -z $extra && $current == "$sequence" && $fingerprint == "$(hash "$tmp/manifest")" &&
   $expires =~ ^[1-9][0-9]{9}$ && $(hash "$tmp/history") == "$archive" ]] || reject
(( $(date +%s) < expires )) || reject

if ! (
  echo 'BEGIN;'
  echo "$identity"
  echo "SELECT bidu_private.begin_recovery();"
  echo "SELECT 1 / (NOT EXISTS (
    SELECT FROM bidu_private.recovery_receipt r
    WHERE r.cluster_id=(SELECT system_identifier FROM pg_control_system())
      AND r.database_oid=:'oid'::oid
      AND (r.sequence > :'sequence'::bigint OR (r.sequence=:'sequence'::bigint AND r.manifest_hash<>:'fingerprint')
           OR r.reconciled_history IS DISTINCT FROM bidu_private.history_digest())
  ))::int;"
  echo 'DELETE FROM bidu_history.evidence; DELETE FROM bidu_history.suppression; DELETE FROM bidu_history.campaign;'
  pg_restore --exit-on-error --data-only --no-owner --no-privileges --schema=bidu_history --file=- "$tmp/history" || exit 1
  echo "SELECT bidu_private.reconcile(decode(:'digest','hex'));"
  echo "select 1 / ((extract(epoch from clock_timestamp()) < :'expires'::bigint)::int);"
  echo "INSERT INTO bidu_private.recovery_receipt
    SELECT true,system_identifier,:'oid'::oid,:'sequence'::bigint,:'fingerprint',bidu_private.history_digest()
    FROM pg_control_system()
    ON CONFLICT(singleton) DO UPDATE SET cluster_id=excluded.cluster_id,database_oid=excluded.database_oid,
      sequence=excluded.sequence,manifest_hash=excluded.manifest_hash,reconciled_history=excluded.reconciled_history;"
  echo 'COMMIT;'
) 2>/dev/null | "${admin[@]}" -v digest="$digest" -v expires="$expires" -v sequence="$sequence" -v fingerprint="$fingerprint" >/dev/null 2>&1; then reject; fi
