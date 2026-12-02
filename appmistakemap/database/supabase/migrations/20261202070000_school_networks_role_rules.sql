-- Redes de escolas e regras de papel por conta.
--
-- Pedido do Cláudio (01/12/2026): cada pessoa tem o próprio perfil; o
-- financeiro não pode trocar para estudante nem para o financeiro de outra
-- unidade. A tela já escondia a troca (PR #160); aqui o banco passa a recusar
-- o vínculo, por qualquer caminho de inserção (convite, Edge Function, SQL).
--
-- * Tabela nova school_networks e coluna schools.network_id: uma rede agrupa
--   unidades (ex.: Rede Nexo com Vale do Ferro e Centro). Só o backend grava;
--   quem é de alguma unidade da rede pode ler o nome dela.
-- * Trigger school_members_role_rules, antes de inserir em school_members:
--   1. 'finance' e 'student' nunca na mesma conta (em escola nenhuma).
--   2. Papel de gestão (owner, coordinator, it_admin, finance) repetido em
--      outra escola só vale se as duas escolas forem da mesma rede. Assim a
--      sede de uma rede (diretoria, superintendência, suprimentos) segue
--      atendendo as unidades, e o financeiro de uma unidade não acumula outra.
--   O dono fundador (quem cria a escola, sem convite) fica fora da regra 2:
--   cada conta pode criar até 5 escolas, e cada uma nasce com ele de dono.
--   Papéis de sala (teacher, guardian, student) seguem livres entre escolas:
--   professor que dá aula em duas escolas e responsável com filhos em escolas
--   diferentes são casos reais. Dono+professor na mesma escola também segue.
-- * Contas da equipe (profiles.role admin/developer) ficam fora da regra:
--   elas recebem todos os papéis nas escolas demo para testar o app.
-- * Vale só para vínculos novos. Os que já existem não são apagados aqui; o
--   ajuste das contas demo fica em scripts/demo_escolas/seed_escolas.sql.

create table public.school_networks (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 2 and 120),
  created_at timestamptz not null default now()
);
alter table public.school_networks enable row level security;
revoke all on public.school_networks from anon, authenticated;
grant select on public.school_networks to authenticated;
grant all on public.school_networks to service_role;

alter table public.schools
  add column network_id uuid references public.school_networks(id) on delete set null;
create index schools_network on public.schools(network_id) where network_id is not null;

create policy school_networks_member_read on public.school_networks
  for select to authenticated
  using (exists(select 1 from public.schools s
                where s.network_id = school_networks.id
                  and public.is_school_member(s.id)));

create or replace function public.school_members_role_rules()
returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_network uuid;
begin
  if exists(select 1 from public.profiles p
            where p.id = new.user_id and p.role in ('admin','developer')) then
    return new;
  end if;

  -- Duas inserções simultâneas da mesma conta não passam juntas pela regra.
  perform pg_advisory_xact_lock(hashtext('school_members_role_rules:' || new.user_id::text));

  if (new.role = 'finance' and exists(
        select 1 from public.school_members m
        where m.user_id = new.user_id and m.role = 'student'))
     or (new.role = 'student' and exists(
        select 1 from public.school_members m
        where m.user_id = new.user_id and m.role = 'finance')) then
    raise exception 'school_role_conflict' using errcode = 'MM409',
      hint = 'Financeiro e aluno não podem ser a mesma conta.';
  end if;

  if new.role in ('owner','coordinator','it_admin','finance')
     and not (new.role = 'owner' and new.invite_id is null) then
    select s.network_id into v_network from public.schools s where s.id = new.school_id;
    if exists(
         select 1 from public.school_members m
         join public.schools s on s.id = m.school_id
         where m.user_id = new.user_id
           and m.role = new.role
           and m.school_id <> new.school_id
           and (v_network is null or s.network_id is distinct from v_network)) then
      raise exception 'school_role_other_unit' using errcode = 'MM409',
        hint = 'Este papel já existe nesta conta em outra escola fora da mesma rede.';
    end if;
  end if;

  return new;
end;
$$;
revoke all on function public.school_members_role_rules() from public, anon, authenticated;

create trigger school_members_role_rules
  before insert on public.school_members
  for each row execute function public.school_members_role_rules();
