-- Liga o banner AdMob (Sprint 5) depois do release 1.2.1+6, que traz o
-- App ID e o bloco de anúncios reais. A regra de quem vê continua em
-- public.ad_eligibility (adulto grátis, sem escola, sem Pro/piloto).
update public.ad_config
   set banner_enabled = true,
       updated_at = now()
 where id;
