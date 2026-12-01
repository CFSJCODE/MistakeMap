#!/usr/bin/env bash
# Testes de cobrança da escola (migration 20261112170000) num
# Postgres local descartável. Nunca toca o banco publicado.
# Uso: scripts/verify-school-billing.sh   (precisa de initdb/pg_ctl/psql 15+,
# rodando como usuário que não seja root)
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mig="$root/appmistakemap/database/supabase/migrations"
here="$root/scripts/school_billing"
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
run <<'SQL'
create table public.attempt_analyses (
  attempt_id uuid primary key references public.attempts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete cascade,
  analysis jsonb not null default '{}'
);
alter table public.attempt_analyses enable row level security;
revoke all on public.attempt_analyses from anon,authenticated;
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
run -f "$mig/20261112190000_school_billing_demo_guard.sql"
run -f "$mig/20261112210000_school_reports.sql"
run -o /dev/null -f "$here/tests.sql" 2>&1 | sed -e 's/^psql:[^ ]* //' -e 's/^NOTICE:  //'
[ "${PIPESTATUS[0]}" -eq 0 ] || exit 1
run -o /dev/null -f "$here/reports_tests.sql" 2>&1 | sed -e 's/^psql:[^ ]* //' -e 's/^NOTICE:  //'
[ "${PIPESTATUS[0]}" -eq 0 ] || exit 1
# Cobrança de teste (kind 'test') e escola de teste real do dono demo.
run -c "insert into auth.users(id, email) values ('d0000000-0000-4000-8000-0000000000aa', 'dono.demo@mistakemap.dev')"
run -f "$mig/20261112230000_school_billing_test_school.sql"
run -f "$mig/20261112230000_school_billing_test_school.sql"
run -At <<'SQL' | grep -qx 't'
with s as (select id from public.schools where cnpj = '54497959000103'),
inv as (
  insert into public.school_invoices(school_id, kind, reference_month, plan, cycle,
    students, price_per_student, gross, total, method, due_date)
  select id, 'test', date_trunc('month', now())::date, 'escola', 'monthly', 0, 0, 5, 5,
    'pix', current_date + 1 from s
  returning id)
select (select count(*) from s) = 1
   and exists (select 1 from public.school_members m, s
               where m.school_id = s.id and m.role = 'owner'
                 and m.user_id = 'd0000000-0000-4000-8000-0000000000aa')
   and (select count(*) from inv) = 1
SQL
run -At <<'SQL' | grep -qx 't'
select public.school_invoice_paid(i.id) is not null from public.school_invoices i
where i.kind = 'test';
select s.plan = 'free'
   and not coalesce((select demo from public.school_billing_settings b where b.school_id = s.id), false)
   and (select status from public.school_invoices i where i.school_id = s.id and i.kind = 'test') = 'paid'
from public.schools s where s.cnpj = '54497959000103'
SQL
echo "ok: escola de teste real (sem demo) e cobrança de teste paga sem mudar o plano"
# Edge Function de cobrança contra o mesmo banco (precisa de deno).
if command -v deno >/dev/null; then
  SUPABASE_DB_URL="postgres://postgres@127.0.0.1:$port/postgres" \
    deno run --config "$root/supabase/functions/deno.json" --allow-env --allow-net \
    "$root/scripts/school_billing/service_test.ts"
fi
# Escola de demonstração: o seed roda duas vezes (idempotente) e nunca cobra.
run -o /dev/null -v owner_email=dono@b.dev -f "$here/seed_demo_nexo.sql"
run -o /dev/null -v owner_email=dono@b.dev -f "$here/seed_demo_nexo.sql"
run -At <<'SQL' | grep -qx 't'
select count(*) = 13
   and max(active_students) = 1935
   and not exists (select 1 from public.school_invoices i where i.school_id = s.id)
   and (select demo from public.school_billing_settings b where b.school_id = s.id)
from public.schools s join public.school_usage_months u on u.school_id = s.id
where s.name like 'Colégio Nexo — Unidade Vale do Ferro%'
group by s.id
SQL
echo "ok: seed da escola de demonstração (13 meses, sem fatura)"
# Relatório da escola demo: uso real do seed + amostra marcada (sample).
run -At <<'SQL' | grep -qx 't'
select set_config('request.jwt.claim.sub', (select id::text from auth.users where email = 'dono@b.dev'), false);
set role authenticated;
select (r#>>'{school,demo}')::boolean
   and (r#>>'{pedagogical,sample}')::boolean
   and (r#>>'{financial,sample}')::boolean
   and jsonb_array_length(r#>'{pedagogical,usage}') = 12
   and jsonb_array_length(r#>'{pedagogical,concepts}') > 0
   and jsonb_array_length(r#>'{financial,by_method}') = 3
from (select public.school_reports(id) as r from public.schools
      where name like 'Colégio Nexo — Unidade Vale do Ferro%') x;
SQL
echo "ok: relatório da escola demo com amostra marcada"
echo "verify-school-billing: todos os testes passaram"
