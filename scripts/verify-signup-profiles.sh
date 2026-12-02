#!/usr/bin/env bash
# Testes do cadastro por perfil (migration 20261111223000) num Postgres local
# descartável. Nunca toca o banco publicado.
# Uso: scripts/verify-signup-profiles.sh   (precisa de initdb/pg_ctl/psql 15+;
# rode como usuário não root)
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mig="$root/appmistakemap/database/supabase/migrations"
here="$root/scripts/signup_profiles"
bin="${PG_BIN:-$(dirname "$(command -v initdb 2>/dev/null || ls /usr/lib/postgresql/*/bin/initdb | tail -1)")}"
tmp="$(mktemp -d)"
port="${PG_TEST_PORT:-55433}"
cleanup() { "$bin/pg_ctl" -D "$tmp/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$tmp"; }
trap cleanup EXIT
"$bin/initdb" -D "$tmp/data" -U postgres -A trust --encoding=UTF8 --locale=C >/dev/null
"$bin/pg_ctl" -D "$tmp/data" -o "-p $port -c listen_addresses=127.0.0.1 -c unix_socket_directories= -c client_encoding=UTF8" -l "$tmp/log" start >/dev/null
run() { psql -h 127.0.0.1 -p "$port" -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
run -f "$root/scripts/schools_rls/supabase_stub.sql"
sed 's/^create extension if not exists "pgcrypto" with schema extensions;//I' \
  "$mig/20260901163259_create_initial_schema.sql" | run
run -c "grant select, insert, update, delete on all tables in schema public to authenticated"
run -c "insert into public.error_types(name) values ('calculo'),('conceito'),('sinal'),('interpretacao'),('procedimento'),('unidade'),('outro') on conflict do nothing"
run -f "$mig/20261102003100_catalog_exercises.sql"
run -f "$mig/20261106020000_learning_platform_commercial.sql"
run -f "$mig/20261111050000_schools_and_roles.sql"
run -f "$mig/20261111223000_signup_profiles.sql"
run -f "$mig/20261202080000_robotics_team_hub.sql"
run -o /dev/null -f "$here/tests.sql" 2>&1 | sed -e 's/^psql:[^ ]* //' -e 's/^NOTICE:  //'
[ "${PIPESTATUS[0]}" -eq 0 ] || exit 1
echo "verify-signup-profiles: todos os testes passaram"
