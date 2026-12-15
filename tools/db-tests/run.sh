#!/usr/bin/env bash
# Database tests: runs 1-database/*.sql against a THROWAWAY Postgres and checks the security rules
# (who can read, add, change, delete; that hidden people never reach the game; that plot numbers
# are unique even when 20 followers are added at the same moment).
#
# NEVER point this at your real Supabase database. It creates and drops two databases (t_old, t_new)
# and creates the roles anon / authenticated / service_role plus a fake auth schema.
#
# You need psql and any Postgres 14+ server you may create databases on. For example with Docker:
#   docker run -d --name fc-pg -e POSTGRES_PASSWORD=pw -p 55432:5432 postgres:16
#   PGHOST=127.0.0.1 PGPORT=55432 PGUSER=postgres PGPASSWORD=pw bash tools/db-tests/run.sh
# (psql's usual variables PGHOST, PGPORT, PGUSER, PGPASSWORD say where the server is.)
#
# Expected: "PASS count: 81" and "no failures" twice, and "rows: N, distinct plots: N" with equal numbers.
# Exit code 0 = everything passed.

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DB="$HERE/../../1-database"
OUT="$(mktemp -d)"
PSQL="psql -X -q"
FAILED=0

run_variant () {
  db=$1; old=$2
  echo "================ variant old=$old (Supabase's $([ "$old" = true ] && echo OLD || echo NEW) default grants) ================"
  $PSQL -d postgres -c "drop database if exists $db" -c "create database $db" >/dev/null
  $PSQL -d $db -v old=$old -f "$HERE/pre.sql" 2>&1 | grep -E "ERROR"
  $PSQL -d $db -f "$DB/01-tables.sql" 2>&1 | grep -E "ERROR|Table ready"
  echo "--- 02 with NO user (expect a friendly error)"
  $PSQL -d $db -f "$DB/02-security.sql" 2>&1 | grep -E "ERROR" | head -2
  echo "--- 02 with TWO users (expect a friendly error)"
  $PSQL -d $db -c "insert into auth.users(email) values ('admin@example.com'),('other@example.com')"
  $PSQL -d $db -f "$DB/02-security.sql" 2>&1 | grep -E "ERROR" | head -2
  $PSQL -d $db -c "delete from auth.users where email='other@example.com'"
  echo "--- 02 with ONE user (expect success)"
  $PSQL -d $db -f "$DB/02-security.sql" 2>&1 | grep -E "ERROR|Security is on"
  echo "--- 03 test data"
  $PSQL -d $db -f "$DB/03-test-data.sql" 2>&1 | grep -E "ERROR|Fake followers"
  echo "--- 04 city version (expect success, then harmless a second time)"
  $PSQL -d $db -f "$DB/04-city-version.sql" 2>&1 | grep -E "ERROR|City version check"
  $PSQL -d $db -f "$DB/04-city-version.sql" 2>&1 | grep -E "ERROR"
  echo "--- run 01, 02, 03, 04 AGAIN (must be harmless)"
  for f in 01-tables 02-security 03-test-data 04-city-version; do $PSQL -d $db -f "$DB/$f.sql" 2>&1 | grep -E "ERROR"; done
  $PSQL -d $db -Atc "select 'followers after re-run: ' || count(*) from public.followers"
  echo "--- permission and behaviour tests"
  $PSQL -d $db -v ON_ERROR_STOP=0 -f "$HERE/suite.sql" 2>&1 | grep -E "PASS|FAIL|ERROR" | sed 's/^psql:[^ ]* //; s/NOTICE:  //' > "$OUT/out-$db.txt"
  $PSQL -d $db -v ON_ERROR_STOP=0 -f "$HERE/suite04.sql" 2>&1 | grep -E "PASS|FAIL|ERROR" | sed 's/^psql:[^ ]* //; s/NOTICE:  //' >> "$OUT/out-$db.txt"
  grep -c PASS "$OUT/out-$db.txt" | sed 's/^/PASS count: /'
  if grep -E "FAIL|ERROR" "$OUT/out-$db.txt"; then FAILED=1; else echo "no failures"; fi
}

run_variant t_old true
run_variant t_new false

echo "================ parallel adds (20 at once) ================"
db=t_new
admin=$($PSQL -d $db -Atc "select user_id from public.admins")
for i in $(seq 1 20); do
  $PSQL -d $db -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$admin',false)" -c "insert into public.followers(display_name) values ('par_$i')" >/dev/null 2>"$OUT/par_$i.err" &
done
wait
if cat "$OUT"/par_*.err | grep -E "ERROR" | head -3 | grep .; then FAILED=1; fi
line=$($PSQL -d $db -Atc "select 'rows: '||count(*)||', distinct plots: '||count(distinct plot_number)||', max plot: '||max(plot_number)||', min plot: '||min(plot_number) from public.followers")
echo "$line"
rows=$(echo "$line" | sed -E 's/rows: ([0-9]+),.*/\1/'); plots=$(echo "$line" | sed -E 's/.*distinct plots: ([0-9]+),.*/\1/')
[ "$rows" = "$plots" ] || { echo "FAIL: plot numbers are not unique"; FAILED=1; }

if [ "$FAILED" = 0 ]; then echo; echo "ALL GOOD"; else echo; echo "SOMETHING FAILED (see above)"; fi
exit $FAILED
