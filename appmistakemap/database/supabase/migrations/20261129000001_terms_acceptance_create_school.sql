-- Altera create_school para exigir aceite dos termos vigentes.
-- Parte do mecanismo de aceite de Termos de Uso e Política de Privacidade (LGPD).
-- Item 11 da Onda 1 do plano consolidado.

-- A função create_school original está em 20261111050000_schools_and_roles.sql.
-- Substituímos por uma versão que confere o aceite dos termos antes de criar a escola.

create or replace function public.create_school(p_name text, p_cnpj text default null)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_school uuid;
  v_cnpj text := nullif(regexp_replace(coalesce(p_cnpj, ''), '[^0-9]', '', 'g'), '');
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'MM401';
  end if;

  -- Exige aceite dos termos vigentes para criar escola (perfil dono).
  if not public.user_accepted_current_terms(v_uid) then
    raise exception 'terms_not_accepted' using errcode = 'MM412',
      hint = 'É necessário aceitar os Termos de Uso e a Política de Privacidade para criar uma escola.';
  end if;

  if (select count(*) from public.schools s where s.created_by = v_uid) >= 5 then
    raise exception 'school_limit_reached' using errcode = 'MM429';
  end if;

  insert into public.schools(name, cnpj, created_by)
    values (btrim(p_name), v_cnpj, v_uid)
    returning id into v_school;

  insert into public.school_members(school_id, user_id, role)
    values (v_school, v_uid, 'owner');

  return v_school;
end;
$$;