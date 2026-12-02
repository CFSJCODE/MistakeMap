-- Casos das redes de escolas e das regras de papel por conta
-- (migration 20261202070000). Convites criados e resgatados como no app.
\set dono  '''d0000000-0000-4000-8000-000000000001'''
\set fin   '''d0000000-0000-4000-8000-000000000002'''
\set al    '''d0000000-0000-4000-8000-000000000003'''
\set prof  '''d0000000-0000-4000-8000-000000000004'''
\set ti    '''d0000000-0000-4000-8000-000000000005'''
\set sede  '''d0000000-0000-4000-8000-000000000006'''
\set dev   '''d0000000-0000-4000-8000-000000000007'''
\set resp  '''d0000000-0000-4000-8000-000000000008'''
\set outro '''d0000000-0000-4000-8000-000000000009'''

insert into auth.users(id, email) values
  (:dono, 'dono@r.dev'), (:fin, 'fin@r.dev'), (:al, 'al@r.dev'), (:prof, 'prof@r.dev'),
  (:ti, 'ti@r.dev'), (:sede, 'sede@r.dev'), (:dev, 'dev@r.dev'), (:resp, 'resp@r.dev'),
  (:outro, 'outro@r.dev');
insert into public.profiles(id, role) values (:dev, 'developer')
  on conflict (id) do update set role = excluded.role;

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
create function pg_temp.as_user(u text) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u, false) $$;
-- Dono da escola k convida u para o papel r; u resgata.
create function pg_temp.join(p_k text, u text, r text) returns void language plpgsql as $$
declare c text;
begin
  perform pg_temp.as_user((select v from t where t.k = 'dono'));
  select code into c from public.create_school_invite((select v::uuid from t where t.k = p_k), r, null, 1, 7);
  perform pg_temp.as_user(u);
  perform public.redeem_school_invite(c);
end $$;
insert into t values ('dono', :dono);

-- ------------------------------------------------------------- montagem
-- O mesmo dono cria três escolas: A e B serão da mesma rede, C fica solta.
-- Dono fundador de várias escolas continua valendo (limite de 5 por conta).
set role authenticated;
select pg_temp.as_user(:dono);
insert into t values ('A', public.create_school('Unidade A (teste)')::text);
insert into t values ('B', public.create_school('Unidade B (teste)')::text);
insert into t values ('C', public.create_school('Escola C (teste)')::text);
reset role;
select pg_temp.ok((select count(*) from public.school_members where user_id = :dono and role = 'owner') = 3,
  'dono fundador de três escolas, sem rede');
update public.schools set plan = 'escola' where created_by = :dono;
with x as (insert into public.school_networks(name) values ('Rede Teste') returning id)
insert into t select 'rede', id::text from x;
update public.schools set network_id = (select v::uuid from t where k = 'rede')
 where id in ((select v::uuid from t where k = 'A'), (select v::uuid from t where k = 'B'));

set role authenticated;
-- ------------------------------------------------------------- financeiro x aluno
select pg_temp.join('A', :fin, 'finance');
select pg_temp.fails($$select pg_temp.join('A', 'd0000000-0000-4000-8000-000000000002', 'student')$$,
  'MM409', 'financeiro não vira aluno na mesma escola');
select pg_temp.fails($$select pg_temp.join('C', 'd0000000-0000-4000-8000-000000000002', 'student')$$,
  'MM409', 'financeiro não vira aluno em outra escola');
select pg_temp.join('A', :al, 'student');
select pg_temp.fails($$select pg_temp.join('C', 'd0000000-0000-4000-8000-000000000003', 'finance')$$,
  'MM409', 'aluno não vira financeiro');

-- ------------------------------------------------------------- outra unidade
select pg_temp.fails($$select pg_temp.join('C', 'd0000000-0000-4000-8000-000000000002', 'finance')$$,
  'MM409', 'financeiro não repete o papel em escola fora da rede');
select pg_temp.join('B', :fin, 'finance');
reset role;
select pg_temp.ok((select count(*) from public.school_members where user_id = :fin and role = 'finance') = 2,
  'financeiro da sede atende as duas unidades da mesma rede');
set role authenticated;
select pg_temp.join('A', :ti, 'it_admin');
select pg_temp.fails($$select pg_temp.join('C', 'd0000000-0000-4000-8000-000000000005', 'it_admin')$$,
  'MM409', 'TI não repete o papel em escola fora da rede');
select pg_temp.join('A', :sede, 'coordinator');
select pg_temp.join('B', :sede, 'coordinator');
select pg_temp.fails($$select pg_temp.join('C', 'd0000000-0000-4000-8000-000000000006', 'coordinator')$$,
  'MM409', 'coordenação de rede não entra em escola de fora');
-- Papel de gestão diferente em outra escola continua valendo (a regra é por papel).
select pg_temp.join('C', :ti, 'coordinator');
-- Dono convidado (não fundador) também segue a regra.
select pg_temp.join('A', :outro, 'owner');
select pg_temp.fails($$select pg_temp.join('C', 'd0000000-0000-4000-8000-000000000009', 'owner')$$,
  'MM409', 'dono convidado não repete o papel fora da rede');

-- ------------------------------------------------------------- papéis de sala
select pg_temp.join('A', :prof, 'teacher');
select pg_temp.join('C', :prof, 'teacher');
select pg_temp.join('A', :resp, 'guardian');
select pg_temp.join('C', :resp, 'guardian');
select pg_temp.join('C', :dono, 'teacher');
reset role;
select pg_temp.ok((select count(*) from public.school_members where user_id = :prof) = 2,
  'professor dá aula em duas escolas sem rede');
select pg_temp.ok((select count(*) from public.school_members where user_id = :resp) = 2,
  'responsável em duas escolas sem rede');
select pg_temp.ok(exists(select 1 from public.school_members where user_id = :dono and role = 'teacher'),
  'dono também professor na mesma escola');

-- ------------------------------------------------------------- equipe
set role authenticated;
select pg_temp.join('A', :dev, 'finance');
select pg_temp.join('C', :dev, 'finance');
select pg_temp.join('C', :dev, 'student');
reset role;
select pg_temp.ok((select count(*) from public.school_members where user_id = :dev) = 3,
  'conta da equipe fica fora da regra');

-- ------------------------------------------------------------- convite intacto
set role authenticated;
select pg_temp.as_user(:dono);
insert into t select 'conv', code from public.create_school_invite((select v::uuid from t where k = 'C'), 'student', null, 1, 7);
select pg_temp.as_user(:fin);
select pg_temp.fails($$select public.redeem_school_invite((select v from t where k = 'conv'))$$,
  'MM409', 'resgate recusado pela regra');
reset role;
select pg_temp.ok((select count(*) from public.school_invites
                   where school_id = (select v::uuid from t where k = 'C') and role = 'student' and uses = 0) = 1,
  'convite recusado pela regra não é consumido');

-- ------------------------------------------------------------- leitura da rede
set role authenticated;
select pg_temp.as_user(:fin);
select pg_temp.ok((select count(*) from public.school_networks) = 1, 'quem é da rede lê o nome dela');
select pg_temp.as_user(:prof);
select pg_temp.ok((select count(*) from public.school_networks) = 1, 'professor de uma unidade também lê');
select pg_temp.fails($$insert into public.school_networks(name) values ('Rede nova')$$,
  '42501', 'cliente não cria rede');
select pg_temp.fails($$update public.schools set network_id = null$$,
  '42501', 'cliente não troca a rede da escola');
reset role;
insert into auth.users(id, email) values ('d0000000-0000-4000-8000-00000000000a', 'fora@r.dev');
set role authenticated;
select pg_temp.as_user('d0000000-0000-4000-8000-00000000000a');
select pg_temp.ok((select count(*) from public.school_networks) = 0, 'conta de fora não vê a rede');
reset role;
