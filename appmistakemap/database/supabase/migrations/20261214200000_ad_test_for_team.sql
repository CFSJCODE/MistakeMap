-- my_ad_eligibility_v2: igual à my_ad_eligibility, mais contas da equipe
-- (admin/developer) vendo o banner com o bloco de TESTE do Google (test_ad),
-- para conferir o banner no próprio celular sem clicar em anúncio real.
-- Função nova (e não troca da antiga) para que apps ainda sem o patch, que
-- não conhecem test_ad, nunca mostrem anúncio real a uma conta da equipe.
create or replace function public.my_ad_eligibility_v2()
returns jsonb
language sql stable security definer set search_path = '' as $$
  with
    cfg as (
      select c.banner_enabled, c.max_ad_content_rating
        from public.ad_config c where c.id),
    equipe as (
      select exists (
        select 1 from public.profiles p
         where p.id = (select auth.uid())
           and p.role in ('admin','developer')) as sim)
  select jsonb_build_object(
    'show_banner',
      coalesce((select banner_enabled from cfg), false)
        and ((select sim from equipe)
             or coalesce(public.ad_eligibility((select auth.uid())), false)),
    'test_ad', coalesce((select sim from equipe), false),
    'max_ad_content_rating',
      coalesce((select max_ad_content_rating from cfg), 'G'));
$$;

revoke all on function public.my_ad_eligibility_v2() from public, anon;
grant execute on function public.my_ad_eligibility_v2() to authenticated, service_role;
