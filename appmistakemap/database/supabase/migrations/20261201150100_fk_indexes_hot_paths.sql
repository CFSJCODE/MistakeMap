-- Database linter 0001 (unindexed_foreign_keys): adiciona índice só nas
-- chaves estrangeiras usadas nas telas de uso diário do aluno (Mapa, Caderno
-- de Erros, Estudar, Praticar, Explorar conteúdos). Sem índice, o Postgres
-- varre a tabela inteira a cada junção/filtro por essas colunas, o que pesa
-- conforme a tabela cresce. Fora de escopo aqui: chaves de telas de escola/
-- cobrança/TI, usadas raramente, para manter esta migration focada.

create index if not exists attempt_analyses_subject_id_idx
  on public.attempt_analyses (subject_id);

create index if not exists error_events_error_type_id_idx
  on public.error_events (error_type_id);

create index if not exists error_types_concept_id_idx
  on public.error_types (concept_id);

create index if not exists review_items_category_idx
  on public.review_items (category);

create index if not exists review_items_concept_id_idx
  on public.review_items (concept_id);

create index if not exists review_items_error_event_id_idx
  on public.review_items (error_event_id);

create index if not exists review_items_subject_id_idx
  on public.review_items (subject_id);

create index if not exists study_session_items_category_idx
  on public.study_session_items (category);

create index if not exists study_session_items_item_id_user_id_idx
  on public.study_session_items (item_id, user_id);

create index if not exists study_session_items_session_id_user_id_idx
  on public.study_session_items (session_id, user_id);

create index if not exists study_session_items_source_attempt_id_idx
  on public.study_session_items (source_attempt_id);

create index if not exists study_session_items_source_error_event_id_idx
  on public.study_session_items (source_error_event_id);

create index if not exists study_session_items_user_id_idx
  on public.study_session_items (user_id);

create index if not exists catalog_exercises_error_category_idx
  on public.catalog_exercises (error_category);
