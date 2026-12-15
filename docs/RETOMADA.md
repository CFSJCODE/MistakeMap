# Retomada do MistakeMap

Este guia diz como religar o MistakeMap depois da pausa de dezembro de 2026.
Ele lista o que existe, onde cada coisa mora e o que precisa ser recriado.
Nenhum segredo aparece aqui: só os **nomes** das variáveis e onde guardar os
valores.

## Estado em 14/12/2026

| Peça | Estado na pausa |
|---|---|
| Código | Tudo no `main` do GitHub (app Flutter, 70 migrations, 13 Edge Functions, workflows, scripts) |
| Banco Supabase `bmdjicshcjpknuaywaph` (MistakeMap, sa-east-1, Postgres 17) | **Pausado** no plano grátis para liberar a vaga de projeto |
| Backup do banco | Feito com `pg_dump` antes da pausa, guardado fora do Git (ver abaixo) |
| Web (Vercel, `mistakemap-tau.vercel.app`) | Continua no ar, mas sem backend enquanto o Supabase estiver pausado |
| Android (Play / APK no GitHub Releases) e Shorebird | Os apps instalados abrem, mas login e dados falham até o banco voltar |
| Arquivos (Cloudflare R2, bucket `mistakemap`) | Não depende do Supabase; continua como está |
| Crons de cobrança Asaas | Desligados antes da pausa (ver "Religar a cobrança") |

## Caminho 1: despausar o mesmo projeto (o normal)

Enquanto o painel permitir, este é o caminho certo: tudo volta como estava, com
as mesmas chaves, a mesma URL, os mesmos secrets das funções e do Vault.

1. Abra o [painel do Supabase](https://supabase.com/dashboard/project/bmdjicshcjpknuaywaph)
   e clique em **Restore project**. Leva alguns minutos.
   - No plano grátis só cabem 2 projetos ativos. Se a vaga estiver ocupada,
     pause o outro projeto antes.
2. Religue a cobrança, se ainda fizer sentido (SQL Editor):
   ```sql
   select cron.alter_job(jobid, active := true)
   from cron.job
   where jobname in ('school-billing-close-month', 'school-billing-retry');
   ```
3. Abra `https://mistakemap-tau.vercel.app`, entre com a conta de teste e
   confira o Mapa. O workflow `ci.yml` também valida o backend.

Nada no app precisa mudar: a URL e a chave pública do Supabase estão em
`appmistakemap/lib/main.dart` e continuam válidas.

> O Supabase avisa que projetos grátis pausados há mais de 90 dias podem não
> poder ser restaurados pelo painel. Nesse caso o painel ainda oferece baixar o
> backup, e o caminho 2 abaixo serve de reserva.

## Caminho 2: recriar em um projeto novo a partir do backup

Use só se o caminho 1 falhar.

### 2.1 Criar o projeto e restaurar o banco

1. Crie um projeto novo no Supabase (região `sa-east-1`, Postgres 17).
2. Restaure o dump completo com `pg_restore` 17 ou mais novo, usando a
   connection string de sessão (porta 5432) do projeto novo:
   ```powershell
   pg_restore --no-owner --no-privileges --clean --if-exists `
     -d "postgresql://postgres.<novo-ref>:<senha>@aws-0-sa-east-1.pooler.supabase.com:5432/postgres" `
     D:\MistakeMap\backup-banco\2026-12-14\mistakemap_completo.dump
   ```
   Erros em objetos internos do Supabase (`auth`, `storage`, `realtime`,
   extensões) são esperados: o projeto novo já os traz. O que importa são as
   tabelas de `public` e os usuários de `auth.users`.
   - Alternativa sem o dump completo: aplique as migrations de
     `appmistakemap/database/supabase/migrations/` (workflow
     `supabase-deploy.yml` ou `supabase db push`) e depois carregue só os dados
     com `psql -f mistakemap_dados.sql`.
3. Recrie os segredos do Vault (os valores antigos ficam cifrados com a chave
   do projeto pausado e não viajam no dump). Nomes usados pelos crons:
   `mistakemap_project_url`, `process_batch_cron_secret`,
   `account_deletion_cron_secret`, `school_billing_cron_secret`,
   `resend_api_key`, `cloudflare_analytics_token`.

### 2.2 Edge Functions

Publique as 13 funções de `supabase/functions/` (workflow
`supabase-functions-deploy.yml`) e grave os secrets abaixo em
**Project Settings → Edge Functions → Secrets**. Os `*_CRON_SECRET` precisam ter
o mesmo valor do segredo correspondente no Vault.

| Grupo | Secrets |
|---|---|
| IA | `GEMINI_API_KEY`, `GEMINI_MODEL`, `GEMINI_FALLBACK_MODEL`, `GEMINI_LITE_MODEL`, `ANTHROPIC_API_KEY`, `ANTHROPIC_MODEL`, `ANTHROPIC_WORKSPACE_ID`, `OPENROUTER_API_KEY`, `OPENROUTER_MODEL`, `AI_PROVIDER`, `AI_CLAUDE_FALLBACK_ENABLED`, `AI_ANALYSES_PER_DAY`, `AI_PRACTICE_PER_DAY` |
| Cobrança Asaas | `ASAAS_API_KEY`, `ASAAS_WEBHOOK_TOKEN`, `ASAAS_NFSE_SERVICE_CODE`, `ASAAS_NFSE_SERVICE_NAME`, `ASAAS_NFSE_SERVICE_ID`, `ASAAS_NFSE_ISS`, `ASAAS_NFSE_RETAIN_ISS` |
| Crons | `WORKER_CRON_SECRET`, `ACCOUNT_DELETION_CRON_SECRET`, `SCHOOL_BILLING_CRON_SECRET` |
| Cloudflare R2 | `CLOUDFLARE_R2_S3_ENDPOINT`, `CLOUDFLARE_R2_BUCKET`, `CLOUDFLARE_R2_ACCESS_KEY_ID`, `CLOUDFLARE_R2_SECRET_ACCESS_KEY` |
| Web | `ALLOWED_ORIGINS` |

`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` e
`SUPABASE_DB_URL` o Supabase injeta sozinho.

No painel do Asaas, aponte o webhook para
`https://<novo-ref>.supabase.co/functions/v1/billing-webhook` com o mesmo
`ASAAS_WEBHOOK_TOKEN`.

### 2.3 Trocar o projeto no código

O ref `bmdjicshcjpknuaywaph` aparece em `appmistakemap/lib/main.dart` (URL e
chave pública), na migration `20260928120000_worker_keepalive_cron.sql`, em
`scripts/school_billing/ativar-cobranca.ps1`, `scripts/demo_escolas/criar_contas.ps1`
e nos docs. Troque pela URL e chave publicável do projeto novo e faça um PR.
Mudar `lib/` dispara patch do Shorebird no `main`.

Também precisam do projeto novo: o login com Google (Authentication →
Providers, ver `appmistakemap/GOOGLE_AUTH.md`) e as URLs de redirecionamento
(`https://mistakemap-tau.vercel.app`).

## Secrets fora do Supabase

### GitHub (Settings → Secrets and variables → Actions)

Continuam gravados no repositório; só mudam se o projeto Supabase mudar.

| Nome | Para quê |
|---|---|
| `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_ID`, `SUPABASE_DB_PASSWORD` | Deploy de migrations e funções |
| `VERCEL_TOKEN` + variáveis `VERCEL_ORG_ID`, `VERCEL_PROJECT_ID` | Deploy web |
| `SHOREBIRD_TOKEN` + variável `SHOREBIRD_AUTO_PATCH` | Releases e patches |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Assinar o APK/AAB |

### Arquivos só no PC do Cláudio (nunca no Git)

Faça cópia destes arquivos **fora do PC** (pendrive ou gerenciador de senhas).
A keystore é a peça mais crítica: sem ela não dá para publicar atualização do
app na Play Store com a mesma assinatura.

| Arquivo | Conteúdo |
|---|---|
| `C:\Users\claud\mistakemap-release.jks` | Keystore de upload do Android |
| `D:\MistakeMap\appmistakemap\android\key.properties` | Senhas e alias da keystore |
| `D:\MistakeMap\appmistakemap\.env.asaas.local` | `ASAAS_API_KEY`, `ASAAS_WEBHOOK_TOKEN`, `SCHOOL_BILLING_CRON_SECRET` |
| `D:\MistakeMap\appmistakemap\.env.team.local` | Contas de teste e admin do app da equipe |
| `D:\MistakeMap\appmistakemap\.env.test.local` | Conta de teste de desenvolvimento |
| `D:\MistakeMap\appmistakemap\.env.contas-demo.local` (+ `.md`) | Contas das escolas demo (Oficina Volt, Rede Nexo) |
| `D:\MistakeMap\backup-banco\2026-12-14\` | Backup do banco, patches locais e bundle Git |

Chaves que não estão em arquivo local (Gemini, Anthropic, OpenRouter, Resend,
Cloudflare, Shorebird, Vercel) se recuperam no painel de cada serviço.

### Serviços externos que continuam ligados

| Serviço | O que existe |
|---|---|
| Vercel | Projeto da web, compila o Flutter a cada push no `main` |
| Shorebird | App dos alunos (`shorebird.yaml`) e app da equipe (`shorebird.equipe.yaml`) |
| AdMob | App `ca-app-pub-7345797857421736~7415621747`, banner em `lib/anuncios/anuncio_config.dart` |
| Asaas | Conta de cobrança das escolas (webhook aponta para `billing-webhook`) |
| Cloudflare R2 | Bucket `mistakemap` com as imagens das tentativas |
| Resend | Alertas de armazenamento |

## O backup de 14/12/2026

Pasta `D:\MistakeMap\backup-banco\2026-12-14\` (ignorada pelo Git):

| Arquivo | O que é |
|---|---|
| `mistakemap_completo.dump` | `pg_dump -Fc` de todo o banco (esquemas e dados), para `pg_restore` |
| `mistakemap_schema.sql` | Só a estrutura, em SQL legível |
| `mistakemap_dados.sql` | Só os dados de `public`, `auth` e `storage`, em SQL |
| `todas-as-branches-locais.bundle` | `git bundle --all` com as branches e stashes locais que nunca foram ao GitHub |
| `wip-local-remocao-perfil.patch` | Rascunho local de "remover a seleção de perfil", feito sobre um `main` antigo; o PR #160 já resolveu o mesmo problema |
| `stash0.patch`, `stash1.patch` | Conteúdo dos dois stashes locais |

Na data do backup o banco tinha 103 MB, 41 usuários, 90 tabelas em `public` e
nenhum arquivo no Storage do Supabase (os arquivos ficam no R2).
