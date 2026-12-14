-- Banner AdMob (Sprint 5, monetização): quem pode ver anúncio é decidido aqui,
-- nunca no app. Regra da proposta: anúncio só para ADULTO no plano GRÁTIS,
-- sem vínculo com escola. Nunca para menor de 18 anos, idade desconhecida,
-- aluno de escola (qualquer plano), turma de escola, equipe de robótica da
-- escola, Pro/piloto ativo, professor/gestão (inclusive professor aprovado
-- na plataforma) ou contas admin/developer.
--
-- O banner começa DESLIGADO (ad_config.banner_enabled = false). Para ligar,
-- depois de criar a conta AdMob e publicar o release nativo com os IDs reais:
--   update public.ad_config set banner_enabled = true, updated_at = now();

create table public.ad_config (
  id boolean primary key default true check (id),
  banner_enabled boolean not null default false,
  -- Classificação máxima do conteúdo do anúncio (AdMob): G = livre.
  max_ad_content_rating text not null default 'G'
    check (max_ad_content_rating in ('G','PG')),
  updated_at timestamptz not null default now()
);
insert into public.ad_config(id) values (true);

alter table public.ad_config enable row level security;
-- Sem políticas: só funções security definer e service_role leem.
revoke all on public.ad_config from public, anon, authenticated;
grant all on public.ad_config to service_role;

-- Elegibilidade de uma pessoa (uso interno e testes).
create or replace function public.ad_eligibility(p_user uuid)
returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select c.banner_enabled from public.ad_config c where c.id), false)
    -- Estudante individual que informou nascimento e tem 18 anos ou mais.
    and exists(
      select 1 from public.user_signups s
      where s.user_id = p_user
        and s.persona in ('student','student_team')
        and s.birth_date is not null
        and s.birth_date <= (current_date - interval '18 years')::date)
    -- Nenhum vínculo ativo com escola, em qualquer papel.
    and not exists(
      select 1 from public.school_members m
      where m.user_id = p_user and m.status = 'active')
    and not exists(
      select 1 from public.platform_memberships pm
      join public.platform_classes c on c.id = pm.class_id
      where pm.user_id = p_user and c.school_id is not null)
    and not exists(
      select 1 from public.school_team_members t where t.user_id = p_user)
    -- Professor aprovado na plataforma (mesmo sem escola) não vê anúncio.
    and not exists(
      select 1 from public.platform_teachers pt where pt.user_id = p_user)
    -- Pro ou piloto vigente não vê anúncio.
    and not exists(
      select 1 from public.platform_entitlements e
      where e.user_id = p_user and e.plan in ('pilot','pro')
        and (e.expires_at is null or e.expires_at > now()))
    -- Contas da equipe MistakeMap não veem anúncio.
    and not exists(
      select 1 from public.profiles p
      where p.id = p_user and p.role in ('admin','developer'));
$$;
revoke all on function public.ad_eligibility(uuid) from public, anon, authenticated;
grant execute on function public.ad_eligibility(uuid) to service_role;

-- O que o app consulta: se mostra o banner e com qual classificação.
create or replace function public.my_ad_eligibility()
returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'show_banner', coalesce(public.ad_eligibility((select auth.uid())), false),
    'max_ad_content_rating',
      coalesce((select c.max_ad_content_rating from public.ad_config c where c.id), 'G'));
$$;
revoke all on function public.my_ad_eligibility() from public, anon;
grant execute on function public.my_ad_eligibility() to authenticated, service_role;
