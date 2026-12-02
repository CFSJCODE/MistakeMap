import { strict as assert } from "node:assert";
import { PublicError } from "../_shared/ai_contract.ts";
import {
  birthDate,
  classOrInviteCode,
  cnpj,
  cnpjValid,
  databaseError,
  expectedRoles,
  importRows,
  INVITE_ROLES_BY_PERSONA,
  memberStatus,
  persona,
  roboticsCompetition,
  roboticsEventKind,
  roboticsNumber,
  roboticsTimestamp,
  shortCode,
  validateRoboticsFllRubricScore,
  validateRoboticsFllScoresForCompetition,
} from "../_shared/school_admin_contract.ts";
import {
  authRecovery,
  isSchoolItAction,
} from "../_shared/school_it_service.ts";
import {
  createSchoolAdminHandler,
  type SchoolAdminServices,
} from "../school-admin/handler.ts";

const USER = "00000000-0000-4000-8000-000000000001";
function setup(overrides: Partial<SchoolAdminServices> = {}) {
  const calls: { user: string; input: unknown }[] = [];
  const handler = createSchoolAdminHandler({
    authenticate: () => Promise.resolve(USER),
    run: (user, input) => {
      calls.push({ user, input });
      return Promise.resolve({ ok: true });
    },
    ...overrides,
  });
  return { handler, calls };
}
const request = (value: unknown) =>
  new Request("http://localhost/school-admin", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: typeof value === "string" ? value : JSON.stringify(value),
  });

Deno.test("school-admin usa o usuário da sessão, nunca o do corpo", async () => {
  const { handler, calls } = setup();
  const response = await handler(request({ action: "context", user_id: "x" }));
  assert.equal(response.status, 200);
  assert.equal(calls[0].user, USER);
});

Deno.test("school-admin recusa sem login antes de tocar o banco", async () => {
  const { handler, calls } = setup({
    authenticate: () =>
      Promise.reject(new PublicError(401, "unauthorized", "Entre.")),
  });
  const response = await handler(request({ action: "context" }));
  assert.equal(response.status, 401);
  assert.equal(calls.length, 0);
});

Deno.test("school-admin recusa corpo inválido e ação desconhecida", async () => {
  const { handler, calls } = setup();
  for (const body of ["{", "[]", "null", { action: "grant_role" }, {}]) {
    const response = await handler(request(body));
    assert.equal(response.status, 400);
  }
  assert.equal(calls.length, 0);
});

Deno.test("perfil escolhido: só os 8 perfis do cadastro", () => {
  assert.equal(persona({ persona: "student_team" }), "student_team");
  assert.throws(() => persona({ persona: "admin" }), PublicError);
  assert.deepEqual(INVITE_ROLES_BY_PERSONA.coordinator, ["coordinator"]);
  assert.deepEqual(INVITE_ROLES_BY_PERSONA.finance, ["finance"]);
  assert.deepEqual(INVITE_ROLES_BY_PERSONA.student_team, ["student"]);
  assert.deepEqual(expectedRoles({ expected_roles: ["teacher", "teacher"] }), [
    "teacher",
  ]);
  assert.throws(
    () => expectedRoles({ expected_roles: ["admin"] }),
    PublicError,
  );
});

Deno.test("data de nascimento: formato, futuro e limite de 120 anos", () => {
  const today = new Date("2026-11-11T12:00:00Z");
  assert.equal(birthDate({ birth_date: "2012-02-29" }, today), "2012-02-29");
  assert.equal(birthDate({}, today), null);
  for (
    const value of [
      "2013-02-29",
      "11/11/2012",
      "2027-01-01",
      "1900-01-01",
      2012,
    ]
  ) {
    assert.throws(() => birthDate({ birth_date: value }, today), PublicError);
  }
});

Deno.test("códigos: convite curto e código de turma", () => {
  assert.equal(shortCode({ code: " ab12-cd34 ef56 " }), "AB12CD34EF56");
  assert.throws(() => shortCode({ code: "a;b" }), PublicError);
  assert.deepEqual(classOrInviteCode({ code: "A".repeat(32) }), {
    kind: "class",
    code: "a".repeat(32),
  });
  assert.equal(classOrInviteCode({ code: "XK7P2M9QRT4W" }).kind, "invite");
});

Deno.test("dados de robótica: tipos, nota e data têm validação estrita", () => {
  assert.equal(roboticsEventKind({ kind: "competition" }), "competition");
  assert.equal(roboticsCompetition({ competition: "fll" }), "fll");
  assert.equal(roboticsCompetition({}), null);
  assert.equal(roboticsNumber({ score: "42.5" }, "score", 0), 42.5);
  assert.equal(
    roboticsTimestamp({ starts_at: "2026-12-10T18:00:00-03:00" }, "starts_at"),
    "2026-12-10T21:00:00.000Z",
  );
  for (const action of [
    () => roboticsEventKind({ kind: "exam" }),
    () => roboticsCompetition({ competition: "unknown" }),
    () => roboticsNumber({ score: Number.NaN }, "score", 0),
    () => roboticsNumber({ score: -1 }, "score", 0),
    () => roboticsTimestamp({ starts_at: "10/12/2026" }, "starts_at"),
  ]) {
    assert.throws(action, PublicError);
  }
});

Deno.test("rubrica FLL: níveis de 1 a 4 com máximo 4", () => {
  for (const score of [1, 2, 3, 4]) {
    assert.doesNotThrow(() =>
      validateRoboticsFllRubricScore({
        criterion: "Design do Robô · Estratégia",
        score,
        max_score: 4,
      })
    );
  }
  for (const criterion of [
    "Desafio do Robô · Execução das missões",
    "Core Values · Descoberta",
    "Projeto de Inovação · Impacto",
    "Design do Robô · Estratégia",
  ]) {
    assert.doesNotThrow(() =>
      validateRoboticsFllRubricScore({ criterion, score: 1, max_score: 4 })
    );
    assert.throws(() =>
      validateRoboticsFllRubricScore({ criterion, score: 0, max_score: 4 }),
      PublicError,
    );
  }
  for (
    const invalid of [
      { score: 0, max_score: 4 },
      { score: 5, max_score: 4 },
      { score: 2.5, max_score: 4 },
      { score: 3, max_score: 5 },
    ]
  ) {
    assert.throws(() =>
      validateRoboticsFllRubricScore({
        criterion: "Core Values · Descoberta",
        ...invalid,
      }), PublicError);
  }
  assert.doesNotThrow(() =>
    validateRoboticsFllRubricScore({
      criterion: "Pontuação manual",
      score: 18,
      max_score: 20,
    })
  );
});

Deno.test("evento não pode virar FLL com níveis incompatíveis já gravados", () => {
  const scores = [{
    criterion: "Desafio do Robô · Execução das missões",
    score: 0,
    max_score: 4,
  }];
  assert.doesNotThrow(() =>
    validateRoboticsFllScoresForCompetition("obr", scores)
  );
  assert.throws(() =>
    validateRoboticsFllScoresForCompetition("fll", scores), PublicError
  );
  assert.doesNotThrow(() =>
    validateRoboticsFllScoresForCompetition("fll", [{
      criterion: "Desafio do Robô · Execução das missões",
      score: 1,
      max_score: 4,
    }])
  );
});

Deno.test("CNPJ: dígitos verificadores", () => {
  assert.equal(cnpjValid("11222333000181"), true);
  assert.equal(cnpj({ cnpj: "11.222.333/0001-81" }), "11222333000181");
  assert.equal(cnpj({}), null);
  assert.equal(cnpjValid("11222333000182"), false);
  assert.equal(cnpjValid("00000000000000"), false);
  assert.throws(() => cnpj({ cnpj: "123" }), PublicError);
});

Deno.test("erros do banco viram mensagens públicas", () => {
  const invite = databaseError({
    code: "MM404",
    message: "school_invite_invalid",
  });
  assert.ok(invite instanceof PublicError);
  assert.equal(invite.status, 404);
  assert.match(invite.publicMessage, /Convite/);
  const minor = databaseError({ code: "MM403", message: "guardian_minor" });
  assert.ok(minor instanceof PublicError);
  assert.match(minor.publicMessage, /maior de idade/);
  const conflict = databaseError({
    code: "MM409",
    message: "school_role_conflict",
  });
  assert.ok(conflict instanceof PublicError);
  assert.equal(conflict.status, 409);
  assert.match(conflict.publicMessage, /Financeiro e aluno/);
  const otherUnit = databaseError({
    code: "MM409",
    message: "school_role_other_unit",
  });
  assert.ok(otherUnit instanceof PublicError);
  assert.match(otherUnit.publicMessage, /fora da mesma rede/);
  const other = new Error("boom");
  assert.equal(databaseError(other), other);
});

Deno.test("aceite de contrato/LGPD: criar escola sem aceite vira MM412", () => {
  const recusado = databaseError({
    code: "MM412",
    message: "terms_not_accepted",
  });
  assert.ok(recusado instanceof PublicError);
  assert.equal(recusado.status, 403);
  assert.equal(recusado.code, "terms_not_accepted");
  assert.match(recusado.publicMessage, /Termos de Uso/);
});

Deno.test("aceite de contrato/LGPD: ler o documento vigente é uma ação aceita", async () => {
  const { handler, calls } = setup();
  const response = await handler(
    request({ action: "terms_document", user_id: "x" }),
  );
  assert.equal(response.status, 200);
  assert.equal(calls[0].user, USER);
});

Deno.test("aceite de contrato/LGPD: versão trocada pede nova leitura", () => {
  const trocada = databaseError({
    code: "22023",
    message: "invalid_terms_version",
  });
  assert.ok(trocada instanceof PublicError);
  assert.equal(trocada.status, 400);
  assert.match(trocada.publicMessage, /foram atualizados/);
});

// ─── Perfil TI ──────────────────────────────────────────────────────────────

Deno.test("school-admin aceita as ações da TI e planilha maior", async () => {
  const { handler, calls } = setup();
  const rows = Array.from({ length: 500 }, (_, i) => ({
    email: `aluno${i}@escola.dev`,
    role: "student",
  }));
  const response = await handler(request({
    action: "it_import_invites",
    school_id: USER,
    rows,
  }));
  assert.equal(response.status, 200);
  assert.equal(calls.length, 1);
});

Deno.test("school-admin aceita ações da área de equipes de robótica", async () => {
  const { handler, calls } = setup();
  for (const action of [
    "robotics_dashboard",
    "robotics_save_team_profile",
    "robotics_save_competitor_profile",
    "robotics_save_event",
    "robotics_save_score",
    "robotics_save_run",
  ]) {
    const response = await handler(request({ action }));
    assert.equal(response.status, 200);
  }
  assert.equal(calls.length, 6);
});

Deno.test("planilha de convites: 1 a 500 linhas, campos aparados", () => {
  assert.deepEqual(
    importRows({ rows: [{ email: " A@B.dev ", role: " student " }, 3] }),
    [{ email: "A@B.dev", role: "student" }, { email: "", role: "" }],
  );
  for (const rows of [[], null, "x", Array(501).fill({})]) {
    assert.throws(
      () => importRows({ rows }),
      (e: unknown) => e instanceof PublicError && e.code === "invalid_rows",
    );
  }
});

Deno.test("situação do membro só ativo ou suspenso", () => {
  assert.equal(memberStatus({ status: "suspended" }), "suspended");
  assert.throws(() => memberStatus({ status: "banido" }));
});

Deno.test("ações da TI são reconhecidas pelo prefixo", () => {
  assert.equal(isSchoolItAction("it_directory"), true);
  assert.equal(isSchoolItAction("school_overview"), false);
});

Deno.test("redefinição de senha chama o recover do Auth com a chave anon", async () => {
  const seen: { url: string; init?: RequestInit }[] = [];
  const send = authRecovery(
    (name) =>
      ({ SUPABASE_URL: "https://x.supabase.co/", SUPABASE_ANON_KEY: "anon" })[
        name
      ],
    (url, init) => {
      seen.push({ url: String(url), init });
      return Promise.resolve(new Response("{}", { status: 200 }));
    },
  );
  await send("al@b.dev");
  assert.equal(seen[0].url, "https://x.supabase.co/auth/v1/recover");
  assert.equal(
    (seen[0].init?.headers as Record<string, string>).apikey,
    "anon",
  );
  assert.equal(seen[0].init?.body, JSON.stringify({ email: "al@b.dev" }));
});

Deno.test("redefinição de senha traduz limite e falha do Auth", async () => {
  const get = (name: string) =>
    ({ SUPABASE_URL: "https://x", SUPABASE_ANON_KEY: "k" })[name];
  for (const [status, code] of [[429, "limit_reached"], [500, "auth_failed"]]) {
    const send = authRecovery(
      get,
      () => Promise.resolve(new Response("", { status: status as number })),
    );
    await assert.rejects(
      send("a@b.dev"),
      (e: unknown) => e instanceof PublicError && e.code === code,
    );
  }
});

Deno.test("erros do banco da TI viram mensagens claras", () => {
  const recent = databaseError({
    code: "MM429",
    message: "password_reset_recent",
  });
  assert.ok(recent instanceof PublicError && recent.status === 429);
  assert.match((recent as PublicError).publicMessage, /10 minutos/);
  const limit = databaseError({
    code: "MM402",
    message: "school_plan_user_limit",
    hint: "O plano Grátis vai até 5 usuários. Mude para o plano Escola.",
  });
  assert.match((limit as PublicError).publicMessage, /até 5 usuários/);
});
