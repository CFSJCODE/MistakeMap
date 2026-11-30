# Scripts de reversão

As migrations do Supabase são imutáveis (ver `../README.md`): corrigir é sempre
nova migration, nunca reescrita do histórico. Os arquivos desta pasta **não são
migrations** — não ficam em `supabase/migrations/` e a CLI (`supabase db push`)
não os lê nem os executa. Servem só como script manual, para desfazer uma
migration específica em caso de problema, rodado à mão (SQL Editor ou `psql`)
depois de uma decisão humana.

Convenção: `revert_<versão da migration>_<nome>.sql`, com um comentário no topo
dizendo qual migration desfaz e o que isso reabre ou perde.

## Aceite de contrato/LGPD (20261129000000 e 20261129000001)

- `revert_20261129001_terms_acceptance_create_school.sql` — restaura
  `create_school` para a versão sem a exigência de aceite dos termos
  (estado de `20261111050000_schools_and_roles.sql`). Reverta esta primeiro.
- `revert_20261129000_terms_acceptance.sql` — remove as tabelas, funções e
  políticas do mecanismo de aceite. Reverta depois da anterior, porque
  `create_school` (na versão nova) chama `user_accepted_current_terms`.

Reverter os dois volta a permitir criar escola sem nenhum registro de aceite —
ou seja, reabre o item 11 da Onda 1. Só reverta se tiver certeza.

O app e a Edge Function `school-admin` publicados continuam pedindo o aceite
depois da reversão: a tela "Quem é você?" lê o documento pela ação
`terms_document`, que passa a falhar sem a tabela. Enquanto o código do aceite
não for revertido também (ou as migrations reaplicadas), dono e professor sem
convite veem o aviso de erro e não criam escola pelo app. O resto do app não
depende destas tabelas.

Conferido num PostgreSQL descartável (30/11/2026): as duas reversões, nesta
ordem, removem as 2 tabelas e as 4 funções e `create_school` volta a funcionar
sem aceite; reaplicar as duas migrations restaura a exigência.
