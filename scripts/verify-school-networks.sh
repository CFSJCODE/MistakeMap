#!/usr/bin/env bash
# Testes das redes de escolas e das regras de papel (migration 20261202070000) num Postgres
# local descartável. Nunca toca o banco publicado.
# Uso: scripts/verify-school-networks.sh   (precisa de initdb/pg_ctl/psql 15+,
# rodando como usuário que não seja root)
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mig="$root/appmistakemap/database/supabase/migrations"
here="$root/scripts/school_networks"
initdb_bin="$(command -v initdb 2>/dev/null || true)"
if [ -z "$initdb_bin" ]; then
  # O glob vem em ordem: fica a versão mais nova do Postgres instalada.
  for f in /usr/lib/postgresql/*/bin/initdb; do initdb_bin="$f"; done
fi
bin="${PG_BIN:-$(dirname "$initdb_bin")}"
tmp="$(mktemp -d)"
port="${PG_TEST_PORT:-55436}"
cleanup() { "$bin/pg_ctl" -D "$tmp/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$tmp"; }
trap cleanup EXIT
"$bin/initdb" -D "$tmp/data" -U postgres -A trust --encoding=UTF8 --locale=C >/dev/null
"$bin/pg_ctl" -D "$tmp/data" -o "-p $port -c listen_addresses=127.0.0.1 -c unix_socket_directories= -c client_encoding=UTF8" -l "$tmp/log" start >/dev/null
run() { psql -h 127.0.0.1 -p "$port" -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
run -f "$root/scripts/schools_rls/supabase_stub.sql"
# Colunas do Auth que as funções da TI leem (o Supabase real já tem).
run <<'SQL'
alter table auth.users add column raw_user_meta_data jsonb, add column last_sign_in_at timestamptz;
create table auth.sessions(
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz default now(), updated_at timestamptz default now(),
  refreshed_at timestamp, not_after timestamptz, user_agent text, ip inet);
SQL
sed 's/^create extension if not exists "pgcrypto" with schema extensions;//I' \
  "$mig/20260901163259_create_initial_schema.sql" | run
run -c "grant select, insert, update, delete on all tables in schema public to authenticated"
run <<'SQL'
create table public.attempt_analyses (
  attempt_id uuid primary key references public.attempts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete cascade,
  analysis jsonb not null default '{}'
);
alter table public.attempt_analyses enable row level security;
revoke all on public.attempt_analyses from anon,authenticated;
create table if not exists public.profiles(id uuid primary key references auth.users(id) on delete cascade, role text not null default 'user');
SQL
run -c "insert into public.error_types(name) values ('calculo'),('conceito'),('sinal'),('interpretacao'),('procedimento'),('unidade'),('outro') on conflict do nothing"
run -f "$mig/20261102003100_catalog_exercises.sql"
run -f "$mig/20261106020000_learning_platform_commercial.sql"
run -o /dev/null -f "$mig/20261108030000_question_bank.sql"
run -f "$mig/20261111050000_schools_and_roles.sql"
run -f "$mig/20261111200000_class_map_assignments.sql"
run -f "$mig/20261111210000_school_plans_quota.sql"
run -f "$mig/20261111223000_signup_profiles.sql"
run -f "$mig/20261112170000_school_billing.sql"
run -f "$mig/20261202070000_school_networks_role_rules.sql"
run -o /dev/null -f "$here/tests.sql" 2>&1 | sed -e 's/^psql:[^ ]* //' -e 's/^NOTICE:  //'
[ "${PIPESTATUS[0]}" -eq 0 ] || exit 1
echo "verify-school-networks: todos os testes passaram"
