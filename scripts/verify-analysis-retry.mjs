// Cobre o caminho de concorrência/idempotência da análise (claim/busy/
// retry_limit/dead_letter) apontado como sem teste automatizado pela QA
// independente de 30/11/2026. Roda com os outros `.mjs` via
// scripts/test-database.sh (PGlite). Run com Node >=24
// --experimental-transform-types e PGLITE_MODULE apontando para uma
// instalação isolada de @electric-sql/pglite. Sem acesso a produção.
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { readFile } from "node:fs/promises";
import { resolve } from "node:path";
import { bridge, createFixture, projectRoot } from "./verify-study-review.mjs";
import { claim } from "../supabase/functions/_shared/ai_service.ts";
import { PIPELINE_VERSION } from "../supabase/functions/_shared/ai_contract.ts";

// claim() lê variáveis de ambiente via Deno.env (ex.: AI_ANALYSES_PER_DAY em
// dailyLimit()); sob Node, nenhuma está definida e os valores padrão valem.
globalThis.Deno ??= { env: { get: () => undefined } };

async function loadMigration(name) {
  return await readFile(
    resolve(projectRoot, "appmistakemap/database/supabase/migrations", name),
    "utf8",
  );
}

const db = await createFixture(), sql = bridge(db);
// attempt_assets não é usado aqui (claim() nunca o toca); o gatilho depende
// de enforce_rate_limit(), de outra migration que este fixture não carrega.
const ingestionPipeline = (
  await loadMigration("20260910023647_create_ingestion_pipeline_tables.sql")
).replace(
  /create trigger enforce_rate_limit[\s\S]*?enforce_rate_limit\(\);/,
  "",
);
await db.exec(ingestionPipeline);
await db.exec(
  await loadMigration("20260929052429_openai_error_analysis.sql"),
);

const user = randomUUID(), subject = randomUUID(), exercise = randomUUID();
await db.query("INSERT INTO auth.users VALUES($1)", [user]);
await db.query(
  "INSERT INTO subjects(id,user_id,name) VALUES($1,$2,'Eletrônica')",
  [subject, user],
);
await db.query(
  "INSERT INTO exercises(id,subject_id,prompt_text) VALUES($1,$2,'2x - 6 = 10')",
  [exercise, subject],
);

/** Cria uma tentativa nova, com status 'pending' (claim recusa 'uploading'). */
async function freshAttempt() {
  const id = randomUUID();
  await db.query(
    "INSERT INTO attempts(id,exercise_id,user_id,status,version) VALUES($1,$2,$3,'pending',1)",
    [id, exercise, user],
  );
  return { id, user_id: user, version: 1 };
}

/** Replica o que analyzeAttempt() faz no catch ao falhar, para montar cada cenário. */
async function markFailed(attempt, run, code) {
  await db.query(
    "UPDATE processing_runs SET status='retryable_failed',error_code=$1,lease_until=NULL,updated_at=now() WHERE id=$2",
    [code, run.id],
  );
  const [row] = await db.query(
    "UPDATE attempts SET status='retryable_failed',version=version+1 WHERE id=$1 RETURNING version",
    [attempt.id],
  ).then((r) => r.rows);
  attempt.version = Number(row.version);
}

async function runId(attemptId) {
  const [row] = await db.query(
    "SELECT id,retry_count,status,error_code FROM processing_runs WHERE attempt_id=$1 AND pipeline_version=$2",
    [attemptId, PIPELINE_VERSION],
  ).then((r) => r.rows);
  return row;
}

// 1. Primeira reivindicação: cria processing_runs, avança attempts para 'processing'.
{
  const a = await freshAttempt();
  const result = await claim(sql, a);
  assert.ok(result.trace, "primeira claim deve reservar um trace novo");
  assert.equal(result.version, 2);
  const run = await runId(a.id);
  assert.equal(run.status, "processing");
  assert.equal(run.retry_count, 1);
  const [attemptRow] = await db.query(
    "SELECT status,version FROM attempts WHERE id=$1",
    [a.id],
  ).then((r) => r.rows);
  assert.equal(attemptRow.status, "processing");
  assert.equal(attemptRow.version, 2);
  console.log("ok: primeira claim cria processing_runs e avança attempts");
}

// 2. Reivindicação concorrente enquanto a reserva (lease) está ativa: devolve busy,
//    sem tocar na linha nem duplicar processo.
{
  const a = await freshAttempt();
  await claim(sql, a);
  const before = await runId(a.id);
  a.version = 2; // mesma versão que a 1ª claim deixou
  const second = await claim(sql, a);
  assert.deepEqual(second, { busy: true });
  const after = await runId(a.id);
  assert.deepEqual(before, after, "claim concorrente não deve alterar o processing_runs");
  console.log("ok: segunda claim com lease ativo devolve busy sem duplicar");
}

// 3. Erro transitório (ai_unavailable): retry_count sobe e a tentativa pode ser
//    reivindicada de novo, mesmo depois de exceder 3 tentativas (não esgota).
{
  const a = await freshAttempt();
  await claim(sql, a);
  for (let i = 0; i < 4; i++) {
    const run = await runId(a.id);
    await markFailed(a, run, "ai_unavailable");
    const result = await claim(sql, a);
    assert.ok(result.trace, `retentativa ${i + 1} de erro transitório deve ser aceita`);
  }
  const run = await runId(a.id);
  assert.equal(run.retry_count, 5);
  assert.equal(run.status, "processing");
  console.log(
    "ok: erro transitório nunca esgota (retry_count sobe, claim continua aceitando)",
  );
}

// 4. Erro não transitório (invalid_ai_output) após 3 tentativas: esgota, vira
//    dead_letter dos dois lados e recusa novas claims.
{
  const a = await freshAttempt();
  await claim(sql, a);
  for (let i = 0; i < 2; i++) {
    const run = await runId(a.id);
    await markFailed(a, run, "invalid_ai_output");
    await claim(sql, a);
  }
  const run = await runId(a.id);
  await markFailed(a, run, "invalid_ai_output");
  assert.equal(run.retry_count, 3);
  const result = await claim(sql, a);
  assert.deepEqual(result, { exhausted: true });
  const [attemptRow] = await db.query(
    "SELECT status FROM attempts WHERE id=$1",
    [a.id],
  ).then((r) => r.rows);
  assert.equal(attemptRow.status, "dead_letter");
  const finalRun = await runId(a.id);
  assert.equal(finalRun.status, "dead_letter");
  console.log(
    "ok: erro não transitório esgota em 3 tentativas e vira dead_letter",
  );
}

// 5. Tentativa já analisada: claim devolve o cache, sem reabrir processing_runs.
{
  const a = await freshAttempt();
  await db.query(
    "INSERT INTO attempt_analyses(attempt_id,user_id,subject_id,analysis,model,pipeline_version) VALUES($1,$2,$3,$4,'fixture',$5)",
    [a.id, user, subject, JSON.stringify({ is_correct: true }), PIPELINE_VERSION],
  );
  const result = await claim(sql, a);
  assert.ok(result.cached, "tentativa com análise salva deve devolver o cache");
  assert.equal(result.cached.attempt_id, a.id);
  const run = await runId(a.id);
  assert.equal(run, undefined, "não deve criar processing_runs para uma análise já em cache");
  console.log("ok: tentativa já analisada devolve o cache, sem novo processamento");
}

// 6. Versão desatualizada: concorrência otimista recusa a claim.
{
  const a = await freshAttempt();
  const stale = { ...a, version: 999 };
  await assert.rejects(
    () => claim(sql, stale),
    (e) => e?.code === "attempt_changed",
  );
  console.log("ok: versão desatualizada é recusada (concorrência otimista)");
}

console.log("verify-analysis-retry: todos os cenários passaram");
