-- Corrige o aviso "Auth RLS Initialization Plan" (database linter 0003) nas 14
-- políticas que chamavam auth.uid()/auth.role()/is_admin()/current_user_role()
-- direto na condição: o Postgres reavalia a chamada linha a linha. Envolver em
-- "(select ...)" faz o planejador resolver uma vez por consulta (InitPlan), em
-- vez de uma vez por linha — mesma regra de segurança, consulta mais rápida em
-- toda tela que lista exercícios, conceitos, sessões de estudo e revisão.
-- Mesmo padrão já usado em create_school (20261129000001).

alter policy subjects_owner_all on public.subjects
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

alter policy concepts_owner_all on public.concepts
  using (exists (
    select 1 from public.subjects s
    where s.id = concepts.subject_id and s.user_id = (select auth.uid())
  ))
  with check (exists (
    select 1 from public.subjects s
    where s.id = concepts.subject_id and s.user_id = (select auth.uid())
  ));

alter policy exercises_owner_all on public.exercises
  using (exists (
    select 1 from public.subjects s
    where s.id = exercises.subject_id and s.user_id = (select auth.uid())
  ))
  with check (exists (
    select 1 from public.subjects s
    where s.id = exercises.subject_id and s.user_id = (select auth.uid())
  ));

alter policy error_types_read_all on public.error_types
  using ((select auth.role()) = 'authenticated');

alter policy attempt_assets_owner_select on public.attempt_assets
  using (exists (
    select 1 from public.attempts a
    where a.id = attempt_assets.attempt_id and a.user_id = (select auth.uid())
  ));

alter policy study_sessions_read on public.study_sessions
  using (user_id = (select auth.uid()));

alter policy study_session_items_read on public.study_session_items
  using (user_id = (select auth.uid()));

alter policy review_events_read on public.review_events
  using (user_id = (select auth.uid()));

alter policy error_event_decisions_read on public.error_event_decisions
  using (user_id = (select auth.uid()));

alter policy review_items_read on public.review_items
  using (user_id = (select auth.uid()));

alter policy study_profiles_read on public.study_profiles
  using (user_id = (select auth.uid()));

alter policy admins_view_all_profiles on public.profiles
  using (id = (select auth.uid()) or (select public.is_admin()));

alter policy user_manage_own_profile on public.profiles
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()) and role = (select public.current_user_role()));

alter policy knowledge_insert on public.knowledge_posts
  with check ((select public.is_admin()) and author_id = (select auth.uid()));
