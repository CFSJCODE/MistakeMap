-- Reversão de appmistakemap/database/supabase/migrations/20261129000001_terms_acceptance_create_school.sql
-- Restaura create_school para a versão sem exigência de aceite dos termos
-- (estado de 20261111050000_schools_and_roles.sql). Depois disso, qualquer
-- usuário autenticado volta a criar escola sem registro de aceite -- isso
-- reabre o item 11 da Onda 1 (aceite de contrato/LGPD). Só reverta se tiver
-- certeza, e revert_20261129000_terms_acceptance.sql só depois deste.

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
