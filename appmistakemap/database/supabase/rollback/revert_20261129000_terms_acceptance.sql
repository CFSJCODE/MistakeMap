-- Reversão de appmistakemap/database/supabase/migrations/20261129000000_terms_acceptance.sql
-- Remove tabelas, funções, políticas e grants do mecanismo de aceite de
-- Termos de Uso/LGPD. Rode revert_20261129001_terms_acceptance_create_school.sql
-- ANTES deste (create_school na versão nova chama user_accepted_current_terms).
-- Depois disso não há mais registro de aceite nem bloqueio de criação de
-- escola sem aceite -- isso reabre o item 11 da Onda 1. Só reverta se tiver
-- certeza.

drop function if exists public.accept_terms(text, inet, text);
drop function if exists public.my_terms_accepted();
drop function if exists public.user_accepted_current_terms(uuid);
drop function if exists public.current_terms_version();

drop policy if exists user_terms_acceptance_owner_read on public.user_terms_acceptance;
drop policy if exists terms_versions_read on public.terms_versions;

drop table if exists public.user_terms_acceptance;
drop table if exists public.terms_versions;
