-- Registro de aceite de Termos de Uso e Política de Privacidade (LGPD).
-- Item 11 da Onda 1 do plano consolidado: não há registro de aceite nem versão do termo.
--
-- Tabela para registrar quem aceitou qual versão do termo e quando.
-- O app bloqueia a criação de escola (perfil "dono") sem aceite válido.
-- Trocar a versão do termo exige novo aceite de quem já tinha aceitado a versão anterior.

create table public.terms_versions (
  version text primary key check (char_length(version) between 1 and 40),
  title text not null check (char_length(title) between 1 and 200),
  content text not null,
  effective_at timestamptz not null default now(),
  is_current boolean not null default false,
  created_at timestamptz not null default now()
);

-- Garante que só exista uma versão "current" por vez.
create unique index terms_versions_current_unique on public.terms_versions(is_current)
  where is_current = true;

create table public.user_terms_acceptance (
  user_id uuid not null references auth.users(id) on delete cascade,
  terms_version text not null references public.terms_versions(version),
  accepted_at timestamptz not null default now(),
  ip_address inet, -- opcional, para auditoria
  user_agent text, -- opcional, para auditoria
  primary key (user_id, terms_version)
);

create index user_terms_acceptance_user on public.user_terms_acceptance(user_id);

-- Função para obter a versão atual dos termos.
create or replace function public.current_terms_version()
returns text
language sql stable security definer set search_path = '' as $$
  select version from public.terms_versions where is_current = true
$$;

-- Função para verificar se o usuário aceitou a versão atual dos termos.
create or replace function public.user_accepted_current_terms(p_user uuid default auth.uid())
returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(
    select 1 from public.user_terms_acceptance uta
    join public.terms_versions tv on tv.version = uta.terms_version
    where uta.user_id = p_user
      and tv.is_current = true
  )
$$;

-- Função para registrar o aceite dos termos pelo usuário.
create or replace function public.accept_terms(
  p_version text,
  p_ip_address inet default null,
  p_user_agent text default null
)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'MM401';
  end if;
  if not exists(select 1 from public.terms_versions where version = p_version and is_current = true) then
    raise exception 'invalid_terms_version' using errcode = '22023',
      hint = 'Versão de termos inválida ou não vigente.';
  end if;
  insert into public.user_terms_acceptance(user_id, terms_version, ip_address, user_agent)
    values (v_uid, p_version, p_ip_address, p_user_agent)
  on conflict (user_id, terms_version) do nothing;
end;
$$;

-- Função para o próprio usuário consultar o aceite, sem expor o aceite de terceiros.
create or replace function public.my_terms_accepted()
returns boolean
language sql stable security definer set search_path = '' as $$
  select public.user_accepted_current_terms(auth.uid())
$$;

revoke all on function public.current_terms_version() from public, anon;
grant execute on function public.current_terms_version() to authenticated, service_role;

revoke all on function public.user_accepted_current_terms(uuid) from public, anon, authenticated;
grant execute on function public.user_accepted_current_terms(uuid) to service_role;

revoke all on function public.my_terms_accepted() from public, anon;
grant execute on function public.my_terms_accepted() to authenticated, service_role;

revoke all on function public.accept_terms(text, inet, text) from public, anon;
grant execute on function public.accept_terms(text, inet, text) to authenticated, service_role;

-- RLS: usuário vê apenas os próprios aceites; service_role vê tudo.
alter table public.terms_versions enable row level security;
alter table public.user_terms_acceptance enable row level security;

revoke all on public.terms_versions, public.user_terms_acceptance from public, anon, authenticated;
grant all on public.terms_versions, public.user_terms_acceptance to service_role;

-- Leitura: a versão em vigor (o app mostra este texto antes de pedir o aceite)
-- e as versões que a própria pessoa aceitou, para reler o que aceitou. Uma
-- versão ainda não publicada não aparece para ninguém.
create policy terms_versions_read on public.terms_versions for select to authenticated
  using (
    is_current
    or exists (
      select 1 from public.user_terms_acceptance a
      where a.terms_version = terms_versions.version
        and a.user_id = (select auth.uid())
    )
  );
grant select on public.terms_versions to authenticated;

create policy user_terms_acceptance_owner_read on public.user_terms_acceptance
  for select to authenticated using (user_id = (select auth.uid()));
grant select on public.user_terms_acceptance to authenticated;

-- Insere a versão placeholder inicial (RASCUNHO - NÃO APROVADO PELO CLÁUDIO).
-- O texto final será definido após aprovação do Cláudio.
insert into public.terms_versions(version, title, content, is_current)
values (
  'placeholder-2026-11-29',
  'Termos de Uso e Política de Privacidade — RASCUNHO',
  '⚠️ ESTE É UM TEXTO PLACEHOLDER (RASCUNHO) — NÃO APROVADO PELO RESPONSÁVEL LEGAL ⚠️

Este documento é um RASCUNHO temporário usado apenas para validar o mecanismo de aceite.
O texto definitivo dos Termos de Uso e da Política de Privacidade será definido e aprovado
pelo responsável legal (Cláudio) antes de entrar em vigor.

Ao aceitar este termo placeholder, você confirma apenas que:
1. Entende que este NÃO é o termo final.
2. O termo final será apresentado para leitura e aceite antes de qualquer uso em produção.
3. Seu aceite a esta versão placeholder será substituído pelo aceite à versão final aprovada.

Por favor, não use este texto como base para decisões legais.',
  true
);