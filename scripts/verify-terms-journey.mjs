// Jornada do aceite de Termos de Uso/LGPD pela Edge Function school-admin, num
// PostgreSQL embutido (ver verify-study-review.mjs para o PGLITE_MODULE).
// Roda as mesmas operações que o app chama, na ordem da tela "Quem é você?":
// terms_document, accept_terms, start_free_teacher (professor sem convite) e
// create_school (dono), incluindo troca de versão e conta sem aceite.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { resolve } from "node:path";
import { randomUUID } from "node:crypto";
import { bridge, createFixture, projectRoot } from "./verify-study-review.mjs";
import { PublicError } from "../supabase/functions/_shared/ai_contract.ts";
import { schoolAdminOperation } from "../supabase/functions/_shared/school_admin_service.ts";

const db = await createFixture();
const sql = bridge(db);
const migration = (name) =>
  readFile(
    resolve(projectRoot, "appmistakemap/database/supabase/migrations", name),
    "utf8",
  );
// Mesma cadeia mínima de verify-terms-acceptance.sh até as escolas.
await db.exec(
  `INSERT INTO error_types(name) VALUES('calculo'),('conceito'),('sinal'),('interpretacao'),('procedimento'),('unidade'),('outro') ON CONFLICT DO NOTHING;
  CREATE TABLE attempt_analyses(attempt_id uuid PRIMARY KEY REFERENCES attempts(id) ON DELETE CASCADE,
    user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    subject_id uuid NOT NULL REFERENCES subjects(id) ON DELETE CASCADE,
    analysis jsonb NOT NULL DEFAULT '{}');
  ALTER TABLE auth.users ADD COLUMN email text;`,
);
for (
  const name of [
    "20261102003100_catalog_exercises.sql",
    "20261106020000_learning_platform_commercial.sql",
    "20261111050000_schools_and_roles.sql",
    "20261129000000_terms_acceptance.sql",
    "20261129000001_terms_acceptance_create_school.sql",
  ]
) await db.exec(await migration(name));

const teacher = randomUUID(), owner = randomUUID(), newcomer = randomUUID();
for (const uid of [teacher, owner, newcomer]) {
  await db.query("INSERT INTO auth.users(id, email) VALUES($1, $2)", [
    uid,
    `${uid}@example.test`,
  ]);
}
const op = (user, action, input = {}) =>
  schoolAdminOperation(sql, user, { action, ...input });
const refused = (promise, code, message) =>
  assert.rejects(
    promise,
    (error) =>
      error instanceof PublicError && error.code === code &&
      (!message || message.test(error.publicMessage)),
    `esperava ${code}`,
  );
const count = async (query, params = []) =>
  (await db.query(`SELECT count(*)::int AS n FROM ${query}`, params)).rows[0].n;

// 1. O app lê o documento em vigor: é o texto exato da versão a aceitar.
const first = await op(teacher, "terms_document");
const [published] = (await db.query(
  "SELECT version, title, content FROM public.terms_versions WHERE is_current",
)).rows;
assert.deepEqual(first, { ...published, accepted: false });
assert.ok(first.content.length > 0);

// 2. Professor sem convite e sem aceite: o plano Grátis não começa e nada
//    fica criado pela metade.
await refused(
  op(teacher, "start_free_teacher", { name: "Robótica com a Prof.ª Ana" }),
  "terms_not_accepted",
);
assert.equal(await count("public.schools WHERE created_by=$1", [teacher]), 0);

// 3. O aceite precisa da caixa marcada e da versão em vigor.
await refused(
  op(teacher, "accept_terms", { version: first.version, accepted: false }),
  "invalid_consent",
);
await refused(
  op(teacher, "accept_terms", { version: "versao-antiga", accepted: true }),
  "invalid_field",
  /foram atualizados/,
);
assert.equal(
  await count("public.user_terms_acceptance WHERE user_id=$1", [teacher]),
  0,
);
assert.deepEqual(
  await op(teacher, "accept_terms", { version: first.version, accepted: true }),
  { version: first.version, accepted: true },
);
assert.equal((await op(teacher, "terms_document")).accepted, true);
assert.equal(
  await count(
    "public.user_terms_acceptance WHERE user_id=$1 AND terms_version=$2 AND accepted_at<=now()",
    [teacher, first.version],
  ),
  1,
);

// 4. Com o aceite, o professor cria o espaço Grátis e entra como professor.
const space = await op(teacher, "start_free_teacher", {
  name: "Robótica com a Prof.ª Ana",
});
assert.equal(space.role, "teacher");
assert.deepEqual(
  (await db.query(
    "SELECT role FROM public.school_members WHERE school_id=$1 AND user_id=$2 ORDER BY role",
    [space.school_id, teacher],
  )).rows.map((row) => row.role),
  ["owner", "teacher"],
);

// 5. O aceite é de cada conta: o dono ainda não aceitou.
assert.equal((await op(owner, "terms_document")).accepted, false);
await refused(
  op(owner, "create_school", { name: "Escola Nova" }),
  "terms_not_accepted",
);
await op(owner, "accept_terms", { version: first.version, accepted: true });
assert.equal(
  (await op(owner, "create_school", { name: "Escola Nova" })).role,
  "owner",
);

// 6. Publicada outra versão, quem aceitou a anterior volta a precisar do
//    aceite, e o aceite da versão que estava na tela é recusado.
await db.exec(
  `UPDATE public.terms_versions SET is_current=false WHERE is_current;
  INSERT INTO public.terms_versions(version,title,content,is_current)
    VALUES('v2-teste','Termos — versão 2','Texto revisado.',true);`,
);
assert.deepEqual(await op(owner, "terms_document"), {
  version: "v2-teste",
  title: "Termos — versão 2",
  content: "Texto revisado.",
  accepted: false,
});
await refused(
  op(owner, "create_school", { name: "Segunda escola" }),
  "terms_not_accepted",
);
await refused(
  op(teacher, "start_free_teacher", { name: "Outro espaço" }),
  "terms_not_accepted",
);
await refused(
  op(owner, "accept_terms", { version: first.version, accepted: true }),
  "invalid_field",
  /foram atualizados/,
);
await op(owner, "accept_terms", { version: "v2-teste", accepted: true });
assert.equal(
  (await op(owner, "create_school", { name: "Segunda escola" })).role,
  "owner",
);
// O histórico fica: um registro por versão aceita.
assert.equal(
  await count("public.user_terms_acceptance WHERE user_id=$1", [owner]),
  2,
);

// 7. Sem versão em vigor não há o que aceitar, e a criação continua fechada.
await db.exec("UPDATE public.terms_versions SET is_current=false");
assert.deepEqual(await op(newcomer, "terms_document"), {
  version: null,
  title: null,
  content: null,
  accepted: false,
});
await refused(
  op(newcomer, "create_school", { name: "Sem termos" }),
  "terms_not_accepted",
);
assert.equal(await count("public.schools WHERE created_by=$1", [newcomer]), 0);

console.log(
  "Terms journey: document, consent, free teacher space, school creation, version change and missing version passed.",
);
