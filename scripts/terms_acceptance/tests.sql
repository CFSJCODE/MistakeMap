-- Casos do mecanismo de aceite de contrato/LGPD (migrations 20261129000000 e
-- 20261129000001). Cada trecho roda como um usuário: role authenticated +
-- request.jwt.claim.sub, como o PostgREST faz no Supabase.
\set dona   '''a0000000-0000-4000-8000-000000000001'''
\set dono2  '''a0000000-0000-4000-8000-000000000002'''
\set fora   '''c0000000-0000-4000-8000-000000000001'''

insert into auth.users(id, email) values
  (:dona, 'dona@escola-a.dev'), (:dono2, 'dono2@escola-b.dev'), (:fora, 'intruso@fora.dev');

create temporary table t(k text primary key, v text);
grant all on t to authenticated, service_role;

create function pg_temp.ok(cond boolean, msg text) returns void language plpgsql as $$
begin
  if cond is not true then raise exception 'FALHOU: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;

create function pg_temp.fails(stmt text, state text, msg text) returns void language plpgsql as $$
begin
  begin
    execute stmt;
  exception when others then
    if sqlstate = state then raise notice 'ok: %', msg; return; end if;
    raise exception 'FALHOU: % (esperava %, veio % %)', msg, state, sqlstate, sqlerrm;
  end;
  raise exception 'FALHOU: % (não deu erro)', msg;
end $$;

set role authenticated;

-- ---------------------------------------------------------- aceite obrigatório
select set_config('request.jwt.claim.sub', :dona, false);
select pg_temp.ok(public.current_terms_version() = 'placeholder-2026-11-29',
  'seed inicial é a versão vigente');
select pg_temp.ok(public.my_terms_accepted() is false,
  'quem não aceitou nada começa sem aceite');
select pg_temp.fails($s$select public.create_school('Escola da Dona')$s$,
  'MM412', 'criar escola sem aceite dos termos é recusado');

-- ---------------------------------------------------- registro correto do aceite
select public.accept_terms('placeholder-2026-11-29');
select pg_temp.ok(public.my_terms_accepted() is true,
  'depois do accept_terms, my_terms_accepted() é true');
select pg_temp.ok(
  (select count(*) from public.user_terms_acceptance
    where user_id = :dona and terms_version = 'placeholder-2026-11-29') = 1,
  'ficou exatamente um registro para esta conta e versão');
select pg_temp.ok(
  (select accepted_at is not null and accepted_at <= now()
    from public.user_terms_acceptance
    where user_id = :dona and terms_version = 'placeholder-2026-11-29'),
  'o registro tem data/hora do aceite');
select public.accept_terms('placeholder-2026-11-29');
select pg_temp.ok(
  (select count(*) from public.user_terms_acceptance
    where user_id = :dona and terms_version = 'placeholder-2026-11-29') = 1,
  'aceitar a mesma versão de novo não duplica o registro');

select pg_temp.fails($s$select public.accept_terms('versao-que-nao-existe')$s$,
  '22023', 'aceitar uma versão que não é a vigente é recusado');

-- ------------------------------------------------- bloqueio deixa de valer
insert into t values ('escola_a', public.create_school('Escola da Dona')::text);
select pg_temp.ok((select v from t where k='escola_a') is not null,
  'depois do aceite, create_school funciona');
select pg_temp.ok(
  (select created_by from public.schools where id = (select v::uuid from t where k='escola_a')) = :dona,
  'a escola criada pertence a quem aceitou e criou');

-- ------------------------------------------------- RLS: só vê o próprio aceite
select pg_temp.ok(
  (select count(*) from public.user_terms_acceptance where user_id = :dona) = 1,
  'dona vê o próprio aceite');
select set_config('request.jwt.claim.sub', :fora, false);
select pg_temp.ok(
  (select count(*) from public.user_terms_acceptance where user_id = :dona) = 0,
  'outra conta não vê o aceite da dona (RLS)');
select pg_temp.fails($s$select public.create_school('Escola do Intruso')$s$,
  'MM412', 'intruso sem aceite também é recusado ao criar escola');

-- --------------------------------- trocar a versão exige novo aceite de quem
-- --------------------------------- já tinha aceitado a anterior
reset role;
set role service_role;
update public.terms_versions set is_current = false where version = 'placeholder-2026-11-29';
insert into public.terms_versions(version, title, content, is_current)
  values ('placeholder-2026-12-10', 'Termos — RASCUNHO v2', 'novo rascunho', true);
reset role;
set role authenticated;

select set_config('request.jwt.claim.sub', :dona, false);
select pg_temp.ok(public.current_terms_version() = 'placeholder-2026-12-10',
  'a versão vigente trocou');
select pg_temp.ok(public.my_terms_accepted() is false,
  'quem tinha aceitado a versão anterior volta a não ter aceite da vigente');
select pg_temp.fails($s$select public.create_school('Escola da Dona 2')$s$,
  'MM412', 'troca de versão bloqueia quem só aceitou a versão antiga');

select public.accept_terms('placeholder-2026-12-10');
select pg_temp.ok(public.my_terms_accepted() is true,
  'aceitando a nova versão, my_terms_accepted() volta a true');
select pg_temp.ok(
  (select count(*) from public.user_terms_acceptance where user_id = :dona) = 2,
  'fica um registro por versão aceita (histórico preservado, não sobrescrito)');
insert into t values ('escola_a2', public.create_school('Escola da Dona 2')::text);
select pg_temp.ok((select v from t where k='escola_a2') is not null,
  'depois do novo aceite, create_school volta a funcionar');

-- ------------------------------- o documento que o app mostra antes do aceite
-- (ação terms_document da school-admin: leitura da tabela como o usuário)
select set_config('request.jwt.claim.sub', :dona, false);
select pg_temp.ok(
  (select content from public.terms_versions where is_current) = 'novo rascunho',
  'quem está logado lê o texto da versão em vigor');
select pg_temp.ok(
  (select count(*) from public.terms_versions where version = 'placeholder-2026-11-29') = 1,
  'quem aceitou uma versão anterior continua podendo relê-la');
select set_config('request.jwt.claim.sub', :fora, false);
select pg_temp.ok(
  (select count(*) from public.terms_versions) = 1
  and (select version from public.terms_versions) = 'placeholder-2026-12-10',
  'quem não aceitou a versão anterior só enxerga a que está em vigor');
select pg_temp.fails(
  $s$insert into public.terms_versions(version, title, content) values ('x', 'x', 'x')$s$,
  '42501', 'conta comum não publica versão de termos');
select pg_temp.fails(
  $s$update public.terms_versions set content = 'adulterado'$s$,
  '42501', 'conta comum não altera o texto dos termos');
select pg_temp.fails(
  $s$insert into public.user_terms_acceptance(user_id, terms_version)
     values ('a0000000-0000-4000-8000-000000000002', 'placeholder-2026-12-10')$s$,
  '42501', 'ninguém grava aceite em nome de outra conta (só por accept_terms)');

-- ------------------------------------------------------- sem login é recusado
reset role;
select set_config('request.jwt.claim.sub', '', false);
set role authenticated;
select pg_temp.fails($s$select public.accept_terms('placeholder-2026-12-10')$s$,
  'MM401', 'aceitar termos sem login é recusado');
reset role;
