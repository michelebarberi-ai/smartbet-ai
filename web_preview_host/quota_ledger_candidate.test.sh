#!/usr/bin/env bash
# Start a completely isolated local PostgreSQL cluster on the CI runner.
# No Neon URL, cloud credentials, provider requests, or persistent resources.
set -euo pipefail
unset DATABASE_URL PGDATABASE PGUSER PGPASSWORD PGPORT PGHOST PGHOSTADDR PGSERVICE PGOPTIONS PGSSLMODE PGSERVICEFILE PGAPPNAME
work="$(mktemp -d)"
chmod 700 "$work"
pgbin="$(pg_config --bindir)"
cleanup() {
  "$pgbin/pg_ctl" -D "$work/data" -m immediate stop >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT
mkdir "$work/socket"
"$pgbin/initdb" -D "$work/data" -A trust --no-locale >/dev/null
"$pgbin/pg_ctl" -D "$work/data" -l "$work/log" -o "-h '' -k $work/socket -p 55439" -w start >/dev/null
export PGHOST="$work/socket" PGPORT=55439 PGDATABASE=postgres
psql="$pgbin/psql"
"$psql" -X -v ON_ERROR_STOP=1 -f web_preview_host/quota_ledger_candidate.sql
"$psql" -X -v ON_ERROR_STOP=1 -f web_preview_host/quota_ledger_candidate.test.sql
# Competing sessions, one remaining slot across both consumers.
"$psql" -X -v ON_ERROR_STOP=1 -Atc "SELECT web_quota_candidate.reserve('web')" >"$work/a" &
a=$!
"$psql" -X -v ON_ERROR_STOP=1 -Atc "SELECT web_quota_candidate.reserve('ios')" >"$work/b" &
b=$!
wait "$a"
wait "$b"
test "$(cat "$work/a" "$work/b" | grep -cE '^[0-9]+$')" -eq 1
test "$("$psql" -X -v ON_ERROR_STOP=1 -Atc 'SELECT count(*) FROM web_quota_candidate.attempt')" -eq 1
# A fresh connection must still see the consumed quota.
test -z "$("$psql" -X -v ON_ERROR_STOP=1 -Atc "SELECT web_quota_candidate.reserve('web')")"
echo 'W29C PostgreSQL atomic quota race passed'

# W29E: exercise the Node proxy against this same disposable database.
export W29_DISPOSABLE_TEST=yes W29_PSQL="$psql"
node --test web_preview_host/quota_ledger_hooks_candidate.test.js

# W29F: conservative observation and crash accounting checks.
"$psql" -X -v ON_ERROR_STOP=1 -f web_preview_host/quota_reconciliation_candidate.test.sql
