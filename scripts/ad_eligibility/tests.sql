-- Quem pode ver o banner AdMob (migration 20261214150000). Regra: só adulto,
-- estudante individual, plano grátis, sem escola; banner começa desligado.
\set adulto '''a0000000-0000-4000-8000-000000000001'''
\set menor  '''a0000000-0000-4000-8000-000000000002'''
\set alunoe '''a0000000-0000-4000-8000-000000000003'''
\set pro    '''a0000000-0000-4000-8000-000000000004'''
\set dev    '''a0000000-0000-4000-8000-000000000005'''
\set prof   '''a0000000-0000-4000-8000-000000000006'''
\set semidd '''a0000000-0000-4000-8000-000000000007'''
\set expir  '''a0000000-0000-4000-8000-000000000008'''
\set profp  '''a0000000-0000-4000-8000-000000000009'''

insert into auth.users(id, email) values
  (:adulto,'a@x.dev'),(:menor,'m@x.dev'),(:alunoe,'e@x.dev'),(:pro,'p@x.dev'),
  (:dev,'d@x.dev'),(:prof,'t@x.dev'),(:semidd,'s@x.dev'),(:expir,'x@x.dev'),
  (:profp,'pp@x.dev');
insert into public.user_signups(user_id, persona, birth_date) values
  (:adulto,'student', current_date - interval '25 years'),
  (:menor,'student_team', current_date - interval '15 years'),
  (:alunoe,'student', current_date - interval '19 years'),
  (:pro,'student', current_date - interval '30 years'),
  (:dev,'student', current_date - interval '30 years'),
  (:prof,'teacher', null),
  (:expir,'student', current_date - interval '22 years'),
  (:profp,'student', current_date - interval '35 years');
insert into public.platform_teachers(user_id) values (:profp);
insert into public.profiles(id, role) values (:dev,'developer')
  on conflict (id) do update set role = excluded.role;
insert into public.platform_entitlements(user_id, plan) values (:pro,'pro');
insert into public.platform_entitlements(user_id, plan, expires_at)
  values (:expir,'pro', now() - interval '1 day');
insert into public.schools(id, name, plan) values
  ('b0000000-0000-4000-8000-000000000001','Escola Teste','escola');
-- Atalho de teste: pula o gatilho que exige convite.
set session_replication_role = replica;
insert into public.school_members(school_id, user_id, role) values
  ('b0000000-0000-4000-8000-000000000001', :alunoe, 'student');
set session_replication_role = origin;

create function pg_temp.ok(cond boolean, msg text) returns void language plpgsql as $$
begin
  if cond is not true then raise exception 'FALHOU: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;

select pg_temp.ok(not public.ad_eligibility(:adulto), 'banner desligado: ninguém vê');
update public.ad_config set banner_enabled = true;
select pg_temp.ok(public.ad_eligibility(:adulto), 'adulto grátis sem escola vê');
select pg_temp.ok(not public.ad_eligibility(:menor), 'menor de 18 não vê');
select pg_temp.ok(not public.ad_eligibility(:alunoe), 'aluno de escola (adulto) não vê');
select pg_temp.ok(not public.ad_eligibility(:pro), 'Pro vigente não vê');
select pg_temp.ok(public.ad_eligibility(:expir), 'Pro vencido volta ao grátis e vê');
select pg_temp.ok(not public.ad_eligibility(:dev), 'conta developer não vê');
select pg_temp.ok(not public.ad_eligibility(:prof), 'professor não vê');
select pg_temp.ok(not public.ad_eligibility(:semidd), 'sem cadastro de idade não vê');
select pg_temp.ok(not public.ad_eligibility(:profp), 'professor aprovado na plataforma (cadastrado como estudante) não vê');

set role authenticated;
select set_config('request.jwt.claim.sub', :adulto, false);
select pg_temp.ok((public.my_ad_eligibility() ->> 'show_banner')::boolean,
  'my_ad_eligibility devolve show_banner=true ao adulto');
select pg_temp.ok(public.my_ad_eligibility() ->> 'max_ad_content_rating' = 'G',
  'classificação padrão G');
select set_config('request.jwt.claim.sub', :menor, false);
select pg_temp.ok(not (public.my_ad_eligibility() ->> 'show_banner')::boolean,
  'my_ad_eligibility devolve false ao menor');
do $$ begin
  perform 1 from public.ad_config;
  raise exception 'FALHOU: authenticated leu ad_config';
exception when insufficient_privilege then raise notice 'ok: ad_config fechado ao app';
end $$;
reset role;
set role anon;
do $$ begin
  perform public.my_ad_eligibility();
  raise exception 'FALHOU: anon chamou my_ad_eligibility';
exception when insufficient_privilege then raise notice 'ok: anon não consulta';
end $$;
reset role;
