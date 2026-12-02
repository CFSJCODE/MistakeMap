// Validação da Edge Function school-admin (cadastro por perfil e escola).
// Funções puras: testadas sem banco em tests/school_admin_test.ts.
import { PublicError } from "./ai_contract.ts";
import { type Input, text } from "./platform_contract.ts";

export const SCHOOL_ADMIN_ACTIONS = [
  "context",
  "save_profile",
  "redeem_invite",
  "join_class",
  "start_free_teacher",
  "create_school",
  "terms_document",
  "accept_terms",
  "school_overview",
  "create_invite",
  "revoke_invite",
  "request_guardian_consent",
  "guardian_code",
  "revoke_guardian_consent",
  "create_team",
  "join_team",
  "leave_team",
  "robotics_dashboard",
  "robotics_save_team_profile",
  "robotics_save_competitor_profile",
  "robotics_save_event",
  "robotics_save_score",
  "robotics_save_run",
  "it_directory",
  "it_member_sessions",
  "it_revoke_sessions",
  "it_reset_password",
  "it_set_status",
  "it_remove_member",
  "it_import_invites",
  "it_renew_invite",
  "it_licenses",
  "it_audit",
] as const;
export type SchoolAdminAction = typeof SCHOOL_ADMIN_ACTIONS[number];

export const PERSONAS = [
  "student",
  "student_team",
  "teacher",
  "guardian",
  "owner",
  "coordinator",
  "it_admin",
  "finance",
] as const;
export type Persona = typeof PERSONAS[number];

export const SCHOOL_ROLES = [
  "owner",
  "coordinator",
  "it_admin",
  "finance",
  "teacher",
  "student",
  "guardian",
] as const;
export type SchoolRole = typeof SCHOOL_ROLES[number];

export const TEAM_ROLES = [
  "programacao",
  "mecanica",
  "eletronica",
  "estrategia",
] as const;
export const COMPETITIONS = [
  "obr",
  "fll",
  "ftc",
  "frc",
  "projeto",
  "outra",
] as const;
export const ROBOTICS_EVENT_KINDS = [
  "meeting",
  "mentoring",
  "event",
  "competition",
  "other",
] as const;

/** Papel de escola que cada perfil do cadastro aceita receber por convite. */
export const INVITE_ROLES_BY_PERSONA: Record<Persona, readonly SchoolRole[]> = {
  student: ["student"],
  student_team: ["student"],
  teacher: ["teacher"],
  guardian: ["guardian"],
  owner: ["owner"],
  coordinator: ["coordinator"],
  it_admin: ["it_admin"],
  finance: ["finance"],
};

const invalid = (field: string) =>
  new PublicError(400, "invalid_field", `Confira o campo ${field}.`);

export function schoolAdminAction(value: unknown): SchoolAdminAction {
  if (!SCHOOL_ADMIN_ACTIONS.includes(value as SchoolAdminAction)) {
    throw new PublicError(
      400,
      "invalid_action",
      "Escolha uma operação válida.",
    );
  }
  return value as SchoolAdminAction;
}

function oneOf<T extends string>(
  input: Input,
  key: string,
  values: readonly T[],
): T {
  const value = input[key];
  if (typeof value !== "string" || !values.includes(value as T)) {
    throw invalid(key);
  }
  return value as T;
}

export const persona = (input: Input) => oneOf(input, "persona", PERSONAS);
export const schoolRole = (input: Input) => oneOf(input, "role", SCHOOL_ROLES);
export const teamRole = (input: Input) => oneOf(input, "team_role", TEAM_ROLES);
export const competition = (input: Input) =>
  input.competition == null
    ? "projeto"
    : oneOf(input, "competition", COMPETITIONS);
export const roboticsEventKind = (input: Input) =>
  oneOf(input, "kind", ROBOTICS_EVENT_KINDS);

export function roboticsCompetition(input: Input): string | null {
  const value = input.competition;
  if (value == null || value === "") return null;
  return oneOf(input, "competition", COMPETITIONS);
}

export function roboticsNumber(input: Input, key: string, min: number): number {
  const raw = input[key];
  const value = typeof raw === "number"
    ? raw
    : typeof raw === "string" && raw.trim() !== ""
    ? Number(raw)
    : Number.NaN;
  if (!Number.isFinite(value) || value < min || value > 999999) {
    throw invalid(key);
  }
  return value;
}

export function validateRoboticsFllRubricScore(input: Input): void {
  const criterion = text(input, "criterion", 80);
  const area = criterion.trim().split("·", 1)[0].trim().toLowerCase();
  if (
    ![
      "desafio do robô",
      "core values",
      "projeto de inovação",
      "design do robô",
    ].includes(area)
  ) return;
  const score = roboticsNumber(input, "score", 0);
  const maxScore = roboticsNumber(input, "max_score", 0.01);
  if (!Number.isInteger(score) || score < 1 || score > 4) {
    throw invalid("score");
  }
  if (maxScore !== 4) throw invalid("max_score");
}

export function validateRoboticsFllScoresForCompetition(
  competitionValue: string | null,
  scores: Array<{ criterion: string; score: number; max_score: number }>,
): void {
  if (competitionValue !== "fll") return;
  for (const score of scores) {
    validateRoboticsFllRubricScore(score);
  }
}

export function roboticsTimestamp(input: Input, key: string): string {
  const value = input[key];
  if (
    typeof value !== "string" ||
    !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:\.\d{1,9})?)?(?:Z|[+-]\d{2}:\d{2})$/
      .test(value) ||
    !Number.isFinite(Date.parse(value))
  ) {
    throw invalid(key);
  }
  return new Date(value).toISOString();
}

/** Lista opcional de papéis esperados para o convite (o perfil escolhido). */
export function expectedRoles(input: Input): SchoolRole[] | null {
  const value = input.expected_roles;
  if (value == null) return null;
  if (
    !Array.isArray(value) || value.length < 1 || value.length > 7 ||
    value.some((role) => !SCHOOL_ROLES.includes(role as SchoolRole))
  ) throw invalid("expected_roles");
  return [...new Set(value as SchoolRole[])];
}

/**
 * Data de nascimento no formato AAAA-MM-DD, entre hoje e 120 anos atrás.
 * O banco confere de novo; aqui a mensagem fica mais clara.
 */
export function birthDate(input: Input, today = new Date()): string | null {
  const value = input.birth_date;
  if (value == null || value === "") return null;
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    throw invalid("birth_date");
  }
  const date = new Date(`${value}T00:00:00Z`);
  if (
    Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== value
  ) throw invalid("birth_date");
  const limit = new Date(today);
  limit.setUTCFullYear(limit.getUTCFullYear() - 120);
  if (date > today || date < limit) {
    throw new PublicError(
      400,
      "invalid_birth_date",
      "Confira a data de nascimento.",
    );
  }
  return value;
}

/** Código curto (convite da escola, equipe ou consentimento). */
export function shortCode(input: Input, key = "code"): string {
  const value = text(input, key, 40).replace(/[\s-]/g, "").toUpperCase();
  if (!/^[A-Z0-9]{6,32}$/.test(value)) {
    throw new PublicError(400, "invalid_code", "Confira o código.");
  }
  return value;
}

/** Código de turma (32 hexadecimais) ou convite da escola (curto). */
export function classOrInviteCode(
  input: Input,
): { kind: "class" | "invite"; code: string } {
  const raw = text(input, "code", 40).replace(/[\s-]/g, "");
  if (/^[a-f0-9]{32}$/i.test(raw)) {
    return { kind: "class", code: raw.toLowerCase() };
  }
  return { kind: "invite", code: shortCode({ code: raw }) };
}

/** CNPJ com 14 dígitos e dígitos verificadores válidos (pontuação ignorada). */
export function cnpj(input: Input): string | null {
  const value = input.cnpj;
  if (value == null || value === "") return null;
  if (typeof value !== "string") throw invalid("cnpj");
  const digits = value.replace(/\D/g, "");
  if (!cnpjValid(digits)) {
    throw new PublicError(400, "invalid_cnpj", "Confira o CNPJ da escola.");
  }
  return digits;
}

export function cnpjValid(digits: string): boolean {
  if (!/^\d{14}$/.test(digits) || /^(\d)\1{13}$/.test(digits)) return false;
  const check = (length: number) => {
    const weights = length === 12
      ? [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]
      : [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2];
    const sum = weights.reduce(
      (total, weight, index) => total + weight * Number(digits[index]),
      0,
    );
    const rest = sum % 11;
    return rest < 2 ? 0 : 11 - rest;
  };
  return check(12) === Number(digits[12]) && check(13) === Number(digits[13]);
}

export function optionalEmail(input: Input): string | null {
  const value = input.email;
  if (value == null || value === "") return null;
  if (
    typeof value !== "string" || value.length > 254 ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value.trim())
  ) throw invalid("email");
  return value.trim().toLowerCase();
}

export function boundedInteger(
  input: Input,
  key: string,
  min: number,
  max: number,
  fallback: number,
): number {
  const value = input[key] ?? fallback;
  if (
    typeof value !== "number" || !Number.isInteger(value) || value < min ||
    value > max
  ) throw invalid(key);
  return value;
}

const ERRORS: Record<string, [number, string, string]> = {
  MM401: [401, "unauthorized", "Entre na sua conta para continuar."],
  MM403: [403, "access_denied", "Você não tem permissão para esta operação."],
  MM402: [
    402,
    "plan_limit",
    "O plano atual da escola chegou ao limite. Fale com o dono da escola.",
  ],
  MM404: [404, "code_invalid", "Código inválido, vencido ou já usado."],
  MM409: [409, "not_needed", "Esta etapa não é necessária para a sua conta."],
  MM412: [
    403,
    "terms_not_accepted",
    "É necessário aceitar os Termos de Uso e a Política de Privacidade para continuar.",
  ],
  MM429: [429, "limit_reached", "Limite atingido. Tente de novo mais tarde."],
  "22023": [400, "invalid_field", "Confira os dados informados."],
  "23514": [400, "invalid_field", "Confira os dados informados."],
  "23505": [409, "already_exists", "Já existe um cadastro com esses dados."],
  "42501": [403, "access_denied", "Você não tem permissão para esta operação."],
};

/** Mensagens específicas para alguns erros levantados pelas funções do banco. */
const MESSAGES: Record<string, string> = {
  school_invite_invalid:
    "Convite inválido, vencido, já usado ou de outro e-mail.",
  consent_code_invalid: "Código do responsável inválido, vencido ou já usado.",
  team_code_invalid: "Código da equipe inválido.",
  guardian_is_student:
    "O consentimento precisa ser dado na conta do responsável, não na sua.",
  guardian_minor: "O responsável precisa ser maior de idade.",
  consent_not_required:
    "Sua conta não precisa do consentimento do responsável.",
  school_limit_reached: "Cada conta pode criar até 5 escolas.",
  team_limit_reached: "A escola atingiu o limite de 50 equipes.",
  team_full: "Esta equipe atingiu o limite de participantes.",
  too_many_requests: "Muitos códigos gerados hoje. Tente amanhã.",
  birth_date_required: "Informe a data de nascimento.",
  invalid_birth_date: "Confira a data de nascimento.",
  class_teacher_not_in_school: "Você não dá aula nesta escola.",
  payer_owner_only: "Só o dono da escola troca quem paga.",
  finance_member_required:
    "Convide primeiro o Financeiro/Compras da escola; depois escolha quem paga.",
  invoice_canceled: "Esta fatura foi cancelada.",
  invalid_students: "Confira o número de alunos.",
  invalid_plan: "Escolha um plano válido.",
  password_reset_recent:
    "Um e-mail de redefinição já foi enviado para esta pessoa há menos de 10 minutos.",
  invalid_rows: "A planilha precisa ter de 1 a 500 linhas com e-mail e papel.",
  invite_not_open:
    "Este convite já foi revogado ou usado. Atualize a lista e gere um novo.",
  not_found: "Não encontrado. Atualize a lista e tente de novo.",
  school_member_immutable: "Troca de papel exige um convite novo.",
  school_role_conflict:
    "Financeiro e aluno não podem ser a mesma conta. Use outro e-mail para este convite.",
  school_role_other_unit:
    "Esta conta já tem este papel em outra escola fora da mesma rede. Use outro e-mail para este convite.",
  terms_not_accepted:
    "Para criar uma escola, você precisa aceitar os Termos de Uso e a Política de Privacidade. Leia os termos e marque a caixa de aceite antes de continuar.",
  invalid_terms_version:
    "Os Termos de Uso e a Política de Privacidade foram atualizados. Leia a nova versão e confirme de novo.",
};

/** Papéis que a TI convida em lote (gestão continua só com o dono, um a um). */
export const IMPORT_ROLES = ["teacher", "student", "guardian"] as const;

export const memberStatus = (input: Input) =>
  oneOf(input, "status", ["active", "suspended"] as const);

/**
 * Linhas da planilha de convites: 1 a 500 objetos {email, role}. A conferência
 * de cada e-mail e papel fica no banco, que devolve o motivo linha a linha.
 */
export function importRows(input: Input): { email: string; role: string }[] {
  const rows = input.rows;
  if (!Array.isArray(rows) || rows.length < 1 || rows.length > 500) {
    throw new PublicError(
      400,
      "invalid_rows",
      "A planilha precisa ter de 1 a 500 linhas com e-mail e papel.",
    );
  }
  return rows.map((row) => {
    const value = row && typeof row === "object" && !Array.isArray(row)
      ? row as Record<string, unknown>
      : {};
    const email = typeof value.email === "string" ? value.email.trim() : "";
    const role = typeof value.role === "string" ? value.role.trim() : "";
    return { email: email.slice(0, 254), role: role.slice(0, 20) };
  });
}

/** Converte erro do Postgres (SQLSTATE MMxxx das funções) em erro público. */
export function databaseError(error: unknown): unknown {
  if (error instanceof PublicError) return error;
  const code = (error as { code?: unknown })?.code;
  if (typeof code !== "string" || !(code in ERRORS)) return error;
  const [status, publicCode, fallback] = ERRORS[code];
  const message = (error as { message?: unknown }).message;
  const specific = typeof message === "string" ? MESSAGES[message] : undefined;
  // Limite de plano: a dica do banco já diz o limite e o que fazer.
  const hint = (error as { hint?: unknown }).hint;
  const planHint = code === "MM402" && typeof hint === "string"
    ? hint
    : undefined;
  return new PublicError(status, publicCode, specific ?? planHint ?? fallback);
}
