// Operações da Edge Function school-admin: cadastro por perfil, convites,
// escola, equipe e consentimento do responsável.
//
// Toda operação em nome do usuário roda com `role authenticated` e o `sub`
// do JWT na transação, como uma chamada do app pelo PostgREST: as políticas
// RLS e as funções security definer da migration valem aqui do mesmo jeito,
// e o trigger school_members_guard confere o convite em qualquer caminho.
import type postgres from "postgresjs";
import { PublicError } from "./ai_contract.ts";
import type { Database } from "./ai_service.ts";
import { GUARDIAN_CONSENT_VERSION } from "./guardian_consent.ts";
import {
  flag,
  id,
  optionalId,
  type Input,
  text,
} from "./platform_contract.ts";
import { platformOperation } from "./platform_service.ts";
import {
  birthDate,
  boundedInteger,
  classOrInviteCode,
  cnpj,
  competition,
  databaseError,
  expectedRoles,
  INVITE_ROLES_BY_PERSONA,
  optionalEmail,
  persona,
  type SchoolAdminAction,
  schoolAdminAction,
  type SchoolRole,
  schoolRole,
  shortCode,
  teamRole,
  roboticsCompetition,
  roboticsEventKind,
  roboticsNumber,
  roboticsTimestamp,
  validateRoboticsFllRubricScore,
  validateRoboticsFllScoresForCompetition,
} from "./school_admin_contract.ts";
import { isSchoolItAction, schoolItOperation } from "./school_it_service.ts";

type Tx = postgres.TransactionSql;

/** Executa `run` como o usuário autenticado (RLS e auth.uid() valem). */
export async function asUser<T>(
  sql: Database,
  user: string,
  run: (tx: Tx) => Promise<T>,
): Promise<T> {
  try {
    return await sql.begin(async (tx) => {
      const claims = JSON.stringify({ sub: user, role: "authenticated" });
      await tx`SELECT set_config('request.jwt.claims', ${claims}, true),
        set_config('request.jwt.claim.sub', ${user}, true)`;
      await tx`SET LOCAL ROLE authenticated`;
      return await run(tx);
    }) as T;
  } catch (error) {
    throw databaseError(error);
  }
}

const wrongRole = (role: string) =>
  new PublicError(
    409,
    "invite_role_mismatch",
    `Este convite é para ${
      ROLE_LABELS[role] ?? role
    }. Volte e escolha esse perfil, ou peça outro convite.`,
  );
const ROLE_LABELS: Record<string, string> = {
  owner: "dono da escola",
  coordinator: "coordenação",
  it_admin: "TI da escola",
  finance: "Financeiro/Compras",
  teacher: "professor",
  student: "estudante",
  guardian: "responsável",
};

/** Papel do convite, lido com privilégio só para conferir antes de resgatar. */
async function inviteRole(sql: Database, code: string): Promise<string> {
  const [row] = await sql`SELECT role FROM public.school_invites
    WHERE code_hash=public.code_digest(${code})`;
  if (!row) {
    throw new PublicError(
      404,
      "code_invalid",
      "Convite inválido, vencido, já usado ou de outro e-mail.",
    );
  }
  return String(row.role);
}

async function redeem(
  sql: Database,
  user: string,
  code: string,
  expected: readonly SchoolRole[] | null,
) {
  if (expected) {
    const role = await inviteRole(sql, code);
    if (!expected.includes(role as SchoolRole)) throw wrongRole(role);
  }
  const [row] = await asUser(
    sql,
    user,
    (tx) => tx`SELECT * FROM public.redeem_school_invite(${code})`,
  );
  return { school_id: row.school_id, role: row.role };
}

async function context(sql: Database, user: string) {
  return await asUser(sql, user, async (tx) => {
    const [signup] = await tx`SELECT persona, birth_date::text AS birth_date
      FROM public.user_signups WHERE user_id=${user}`;
    const roles = await tx`SELECT m.school_id, s.name AS school_name, s.plan,
        s.status AS school_status, m.role, m.status, m.job_title, m.department
      FROM public.school_members m
      LEFT JOIN public.schools s ON s.id = m.school_id
      WHERE m.user_id=${user} ORDER BY m.joined_at`;
    const teams = await tx`SELECT t.id, t.name, t.competition, t.school_id,
        tm.team_role
      FROM public.school_team_members tm
      JOIN public.school_teams t ON t.id = tm.team_id
      WHERE tm.user_id=${user} AND t.archived_at IS NULL ORDER BY tm.joined_at`;
    const [pending] =
      await tx`SELECT public.my_guardian_consent_pending() AS pending`;
    const children = await tx`SELECT * FROM public.my_guardian_children()`;
    return {
      signup: signup ?? null,
      roles,
      teams,
      guardian_consent_pending: pending?.pending === true,
      children,
      consent_version: GUARDIAN_CONSENT_VERSION,
    };
  });
}

async function schoolOverview(sql: Database, user: string, school: string) {
  return await asUser(sql, user, async (tx) => {
    const [row] =
      await tx`SELECT id, name, plan, status, billing_cycle FROM public.schools
      WHERE id=${school}`;
    if (!row) {
      throw new PublicError(
        404,
        "not_found",
        "Escola não encontrada na sua conta.",
      );
    }
    const [mine] = await tx`SELECT array_agg(role) AS roles
      FROM public.school_members WHERE school_id=${school} AND user_id=${user}
        AND status='active'`;
    // Contagem por papel: a RLS só mostra todos para dono, coordenação e TI.
    const members = await tx`SELECT role, count(*)::int AS total
      FROM public.school_members WHERE school_id=${school} AND status='active'
      GROUP BY role`;
    const invites = await tx`SELECT id, role, email, max_uses, uses,
        created_at, expires_at, revoked_at
      FROM public.school_invites WHERE school_id=${school}
        AND revoked_at IS NULL AND expires_at > now() AND uses < max_uses
      ORDER BY created_at DESC LIMIT 50`;
    const teams = await tx`SELECT id, name, competition, created_at
      FROM public.school_teams WHERE school_id=${school} AND archived_at IS NULL
      ORDER BY created_at DESC LIMIT 50`;
    // Equipe com cargo e área: a função só devolve linhas para gestão e
    // financeiro; para os outros papéis volta vazia.
    const staff = await tx`SELECT user_id, full_name, email, roles, job_title,
        department FROM public.school_staff(${school})`;
    return {
      school: row,
      my_roles: mine?.roles ?? [],
      members,
      invites,
      teams,
      staff,
    };
  });
}

async function roboticsDashboard(
  sql: Database,
  user: string,
  teamId: string,
) {
  return await asUser(sql, user, async (tx) => {
    const [team] = await tx`SELECT id, name, competition
      FROM public.school_teams WHERE id=${teamId} AND archived_at IS NULL`;
    if (!team) {
      throw new PublicError(404, "not_found", "Equipe não encontrada.");
    }
    const [access] = await tx`SELECT
      public.is_team_member(${teamId}::uuid) AS member,
      public.can_manage_robotics_team(${teamId}::uuid) AS manager`;
    if (access?.member !== true && access?.manager !== true) {
      throw new PublicError(403, "forbidden", "Você não participa desta equipe.");
    }
    const [profile] = await tx`SELECT description, robot_name, season, goals,
      equipment, updated_at FROM public.robotics_team_profiles
      WHERE team_id=${teamId}`;
    const members = await tx`SELECT m.team_role,
        coalesce(p.display_name, '') AS display_name,
        coalesce(p.interests, '') AS interests,
        coalesce(p.skills, '') AS skills,
        coalesce(p.learning_goal, '') AS learning_goal,
        (m.user_id=${user}::uuid) AS is_me
      FROM public.school_team_members m
      LEFT JOIN public.robotics_competitor_profiles p
        ON p.team_id=m.team_id AND p.user_id=m.user_id
      WHERE m.team_id=${teamId}
      ORDER BY lower(coalesce(p.display_name, '')), m.joined_at`;
    const events = await tx`SELECT id, kind, title, summary, details, starts_at,
        ends_at, location, competition, cancelled
      FROM public.robotics_events WHERE team_id=${teamId}
      ORDER BY starts_at DESC, id DESC LIMIT 201`;
    const eventsTruncated = events.length > 200;
    const visibleEvents = events.slice(0, 200);
    const scores = await tx`SELECT s.event_id, s.criterion, s.score::float8 AS score,
        s.max_score::float8 AS max_score, s.notes
      FROM public.robotics_event_scores s
      JOIN public.robotics_events e ON e.id=s.event_id
      WHERE e.team_id=${teamId} AND e.id IN (
        SELECT id FROM public.robotics_events
        WHERE team_id=${teamId}
        ORDER BY starts_at DESC, id DESC LIMIT 200
      )
      ORDER BY e.starts_at DESC, lower(s.criterion)`;
    const runs = await tx`SELECT id, duration_seconds, score::float8 AS score,
        notes, created_at FROM public.robotics_robot_runs
      WHERE team_id=${teamId}
      ORDER BY created_at DESC, id DESC LIMIT 101`;
    const runsTruncated = runs.length > 100;
    const visibleRuns = runs.slice(0, 100);
    const [eventStatistics] = await tx`SELECT
        count(*) FILTER (WHERE e.kind='competition')::int AS competition_events,
        count(*) FILTER (
          WHERE e.kind='competition' AND s.maximum > 0
        )::int AS scored_events,
        round(avg(100.0 * s.total / nullif(s.maximum, 0)) FILTER (
          WHERE e.kind='competition' AND s.maximum > 0
        ), 1)::float8 AS average_event_percent,
        max(100.0 * s.total / nullif(s.maximum, 0)) FILTER (
          WHERE e.kind='competition' AND s.maximum > 0
        )::float8 AS best_event_percent
      FROM public.robotics_events e
      LEFT JOIN LATERAL (
        SELECT coalesce(sum(score), 0) AS total,
          coalesce(sum(max_score), 0) AS maximum
        FROM public.robotics_event_scores WHERE event_id=e.id
      ) s ON true
      WHERE e.team_id=${teamId}`;
    const [runStatistics] = await tx`SELECT count(*)::int AS runs,
        round(avg(score), 1)::float8 AS average_run_score,
        max(score)::float8 AS best_run_score
      FROM public.robotics_robot_runs WHERE team_id=${teamId}`;

    const byEvent = new Map<string, Record<string, unknown>[]>();
    for (const score of scores) {
      const eventId = String(score.event_id);
      const group = byEvent.get(eventId) ?? [];
      group.push({
        criterion: score.criterion,
        score: Number(score.score),
        max_score: Number(score.max_score),
        notes: score.notes,
      });
      byEvent.set(eventId, group);
    }
    const eventRows = visibleEvents.map((event) => {
      const eventScores = byEvent.get(String(event.id)) ?? [];
      const total = eventScores.reduce(
        (sum, item) => sum + Number(item.score),
        0,
      );
      const maximum = eventScores.reduce(
        (sum, item) => sum + Number(item.max_score),
        0,
      );
      return {
        ...event,
        scores: eventScores,
        score_total: total,
        score_maximum: maximum,
        score_percent: maximum > 0
          ? Math.round((total / maximum) * 1000) / 10
          : null,
      };
    });
    return {
      team,
      manager: access?.manager === true,
      member: access?.member === true,
      profile: profile ?? {
        description: "",
        robot_name: "",
        season: "",
        goals: "",
        equipment: "",
      },
      me: members.find((item) => item.is_me) ?? null,
      members,
      events: eventRows,
      events_truncated: eventsTruncated,
      runs: visibleRuns,
      runs_truncated: runsTruncated,
      statistics: {
        competition_events: Number(eventStatistics.competition_events),
        scored_events: Number(eventStatistics.scored_events),
        average_event_percent: eventStatistics.average_event_percent == null
          ? null
          : Number(eventStatistics.average_event_percent),
        best_event_percent: eventStatistics.best_event_percent == null
          ? null
          : Number(eventStatistics.best_event_percent),
        runs: Number(runStatistics.runs),
        average_run_score: runStatistics.average_run_score == null
          ? null
          : Number(runStatistics.average_run_score),
        best_run_score: runStatistics.best_run_score == null
          ? null
          : Number(runStatistics.best_run_score),
      },
    };
  });
}

async function requireRoboticsManager(
  tx: Tx,
  teamId: string,
): Promise<void> {
  const [row] = await tx`SELECT
    public.can_manage_robotics_team(${teamId}::uuid) AS allowed`;
  if (row?.allowed !== true) {
    throw new PublicError(
      403,
      "forbidden",
      "Somente o professor ou técnico responsável pode alterar esses dados.",
    );
  }
}

async function requireRoboticsMember(
  tx: Tx,
  teamId: string,
): Promise<void> {
  const [row] = await tx`SELECT
    public.is_team_member(${teamId}::uuid) AS allowed`;
  if (row?.allowed !== true) {
    throw new PublicError(403, "forbidden", "Você não participa desta equipe.");
  }
}

export async function schoolAdminOperation(
  sql: Database,
  user: string,
  input: Input,
): Promise<unknown> {
  const action: SchoolAdminAction = schoolAdminAction(input.action);
  if (isSchoolItAction(action)) {
    return await schoolItOperation(sql, user, action, input);
  }
  switch (action) {
    case "context":
      return await context(sql, user);
    case "save_profile": {
      const chosen = persona(input);
      const born = birthDate(input);
      if ((chosen === "student" || chosen === "student_team") && !born) {
        throw new PublicError(
          400,
          "birth_date_required",
          "Informe a data de nascimento.",
        );
      }
      await asUser(
        sql,
        user,
        (tx) => tx`SELECT public.save_signup_profile(${chosen}, ${born}::date)`,
      );
      return await context(sql, user);
    }
    case "redeem_invite": {
      const expected = expectedRoles(input) ??
        (input.persona == null
          ? null
          : INVITE_ROLES_BY_PERSONA[persona(input)]);
      return await redeem(sql, user, shortCode(input), expected);
    }
    case "join_class": {
      const code = classOrInviteCode(input);
      if (code.kind === "class") {
        return await platformOperation(sql, user, {
          action: "join_class",
          code: code.code,
        });
      }
      return await redeem(sql, user, code.code, ["student"]);
    }
    case "start_free_teacher": {
      // Plano Grátis: o professor cria o próprio espaço (escola Grátis) e se
      // convida como professor. Passa pelos mesmos convites e triggers.
      const name = text(input, "name", 160);
      return await asUser(sql, user, async (tx) => {
        const [school] = await tx`SELECT public.create_school(${name}) AS id`;
        const [invite] = await tx`SELECT code FROM public.create_school_invite(
          ${school.id}::uuid, 'teacher', null, 1, 1)`;
        await tx`SELECT * FROM public.redeem_school_invite(${invite.code})`;
        return { school_id: school.id, role: "teacher" };
      });
    }
    case "create_school": {
      const name = text(input, "name", 160);
      const document = cnpj(input);
      return await asUser(sql, user, async (tx) => {
        const [school] =
          await tx`SELECT public.create_school(${name}, ${document}) AS id`;
        return { school_id: school.id, role: "owner" };
      });
    }
    case "terms_document":
      // Documento vigente e a situação desta conta, lidos como o usuário: a
      // política de terms_versions libera a leitura a quem está logado. O
      // app mostra exatamente este texto antes de pedir o aceite.
      return await asUser(sql, user, async (tx) => {
        const [document] = await tx`SELECT version, title, content
          FROM public.terms_versions WHERE is_current`;
        const [mine] = await tx`SELECT public.my_terms_accepted() AS accepted`;
        return {
          version: document?.version ?? null,
          title: document?.title ?? null,
          content: document?.content ?? null,
          accepted: mine?.accepted === true,
        };
      });
    case "accept_terms": {
      const version = text(input, "version", 40);
      if (!flag(input, "accepted")) {
        throw new PublicError(
          400,
          "invalid_consent",
          "Confirme a leitura e o aceite dos Termos de Uso e da Política de Privacidade.",
        );
      }
      await asUser(
        sql,
        user,
        (tx) => tx`SELECT public.accept_terms(${version})`,
      );
      return { version, accepted: true };
    }
    case "school_overview":
      return await schoolOverview(sql, user, id(input, "school_id"));
    case "create_invite": {
      const school = id(input, "school_id");
      const role = schoolRole(input);
      const email = optionalEmail(input);
      const management = ["owner", "coordinator", "it_admin", "finance"]
        .includes(role);
      const uses = management
        ? 1
        : boundedInteger(input, "max_uses", 1, 1000, 1);
      const days = boundedInteger(input, "valid_days", 1, 90, 7);
      const [row] = await asUser(
        sql,
        user,
        (tx) =>
          tx`SELECT * FROM public.create_school_invite(${school}::uuid, ${role},
            ${email}, ${uses}, ${days})`,
      );
      return {
        invite_id: row.invite_id,
        code: row.code,
        expires_at: row.expires_at,
        role,
      };
    }
    case "revoke_invite": {
      const invite = id(input, "invite_id");
      await asUser(
        sql,
        user,
        (tx) => tx`SELECT public.revoke_school_invite(${invite}::uuid)`,
      );
      return { revoked: true };
    }
    case "request_guardian_consent": {
      const [row] = await asUser(
        sql,
        user,
        (tx) => tx`SELECT * FROM public.request_guardian_consent()`,
      );
      return { code: row.code, expires_at: row.expires_at };
    }
    case "guardian_code": {
      // O responsável digita um código só: do filho (consentimento) ou da
      // escola (convite de responsável).
      const code = shortCode(input);
      const [consent] = await sql`SELECT 1 FROM public.guardian_consent_requests
        WHERE code_hash=public.code_digest(${code})`;
      if (consent) {
        if (input.accepted !== true) {
          throw new PublicError(
            400,
            "consent_required",
            "Leia e aceite o termo de consentimento para continuar.",
          );
        }
        const [row] = await asUser(
          sql,
          user,
          (tx) =>
            tx`SELECT public.grant_guardian_consent(${code}, ${GUARDIAN_CONSENT_VERSION}) AS student_id`,
        );
        return {
          kind: "consent",
          student_id: row.student_id,
          consent_version: GUARDIAN_CONSENT_VERSION,
        };
      }
      return { kind: "invite", ...await redeem(sql, user, code, ["guardian"]) };
    }
    case "revoke_guardian_consent": {
      const student = id(input, "student_id");
      await asUser(
        sql,
        user,
        (tx) => tx`SELECT public.revoke_guardian_consent(${student}::uuid)`,
      );
      return { revoked: true };
    }
    case "create_team": {
      const school = id(input, "school_id");
      const name = text(input, "name", 120);
      const kind = competition(input);
      const [row] = await asUser(
        sql,
        user,
        (tx) =>
          tx`SELECT * FROM public.create_school_team(${school}::uuid, ${name}, ${kind})`,
      );
      return { team_id: row.team_id, code: row.code };
    }
    case "join_team": {
      const code = shortCode(input);
      const role = teamRole(input);
      const [row] = await asUser(
        sql,
        user,
        (tx) => tx`SELECT * FROM public.join_school_team(${code}, ${role})`,
      );
      return {
        team_id: row.team_id,
        team_name: row.team_name,
        team_role: role,
      };
    }
    case "leave_team": {
      const team = id(input, "team_id");
      await asUser(
        sql,
        user,
        (tx) => tx`SELECT public.leave_school_team(${team}::uuid)`,
      );
      return { left: true };
    }
    case "robotics_dashboard": {
      return await roboticsDashboard(sql, user, id(input, "team_id"));
    }
    case "robotics_save_team_profile": {
      const teamId = id(input, "team_id");
      const description = text(input, "description", 1600, true);
      const robotName = text(input, "robot_name", 120, true);
      const season = text(input, "season", 60, true);
      const goals = text(input, "goals", 2000, true);
      const equipment = text(input, "equipment", 2000, true);
      await asUser(sql, user, async (tx) => {
        await requireRoboticsManager(tx, teamId);
        await tx`INSERT INTO public.robotics_team_profiles
          (team_id, description, robot_name, season, goals, equipment)
          VALUES (${teamId}::uuid, ${description}, ${robotName}, ${season},
            ${goals}, ${equipment})
          ON CONFLICT (team_id) DO UPDATE SET
            description=excluded.description, robot_name=excluded.robot_name,
            season=excluded.season, goals=excluded.goals,
            equipment=excluded.equipment, updated_at=now()`;
      });
      return { saved: true };
    }
    case "robotics_save_competitor_profile": {
      const teamId = id(input, "team_id");
      const displayName = text(input, "display_name", 80, true);
      const interests = text(input, "interests", 800, true);
      const skills = text(input, "skills", 800, true);
      const learningGoal = text(input, "learning_goal", 800, true);
      await asUser(sql, user, async (tx) => {
        await requireRoboticsMember(tx, teamId);
        await tx`INSERT INTO public.robotics_competitor_profiles
          (team_id, user_id, display_name, interests, skills, learning_goal)
          VALUES (${teamId}::uuid, ${user}::uuid, ${displayName}, ${interests},
            ${skills}, ${learningGoal})
          ON CONFLICT (team_id, user_id) DO UPDATE SET
            display_name=excluded.display_name, interests=excluded.interests,
            skills=excluded.skills, learning_goal=excluded.learning_goal,
            updated_at=now()`;
      });
      return { saved: true };
    }
    case "robotics_save_event": {
      const teamId = id(input, "team_id");
      const eventId = optionalId(input, "event_id");
      const kind = roboticsEventKind(input);
      const title = text(input, "title", 160);
      const summary = text(input, "summary", 240, true);
      const details = text(input, "details", 4000, true);
      const startsAt = roboticsTimestamp(input, "starts_at");
      const endsAt = roboticsTimestamp(input, "ends_at");
      const location = text(input, "location", 160, true);
      const competitionValue = roboticsCompetition(input);
      const cancelled = flag(input, "cancelled");
      if (Date.parse(endsAt) <= Date.parse(startsAt)) {
        throw new PublicError(
          400,
          "invalid_field",
          "O término precisa ser depois do início.",
        );
      }
      if (kind === "competition" && competitionValue == null) {
        throw new PublicError(
          400,
          "invalid_field",
          "Escolha a competição deste evento.",
        );
      }
      await asUser(sql, user, async (tx) => {
        await requireRoboticsManager(tx, teamId);
        if (eventId) {
          const [existingEvent] = await tx`SELECT id FROM public.robotics_events
            WHERE id=${eventId}::uuid AND team_id=${teamId}::uuid
            FOR UPDATE`;
          if (!existingEvent) {
            throw new PublicError(404, "not_found", "Evento não encontrado.");
          }
          if (kind === "competition" && competitionValue === "fll") {
            const existingScores = await tx`SELECT criterion,
                score::float8 AS score, max_score::float8 AS max_score
              FROM public.robotics_event_scores
              WHERE event_id=${eventId}::uuid`;
            validateRoboticsFllScoresForCompetition(
              competitionValue,
              existingScores.map((score) => ({
                criterion: String(score.criterion),
                score: Number(score.score),
                max_score: Number(score.max_score),
              })),
            );
          }
          const updated = await tx`UPDATE public.robotics_events SET
            kind=${kind}, title=${title}, summary=${summary}, details=${details},
            starts_at=${startsAt}::timestamptz, ends_at=${endsAt}::timestamptz,
            location=${location}, competition=${competitionValue},
            cancelled=${cancelled}, updated_at=now()
            WHERE id=${eventId}::uuid AND team_id=${teamId}::uuid
            RETURNING id`;
          if (updated.length === 0) {
            throw new PublicError(404, "not_found", "Evento não encontrado.");
          }
        } else {
          await tx`INSERT INTO public.robotics_events
            (team_id, kind, title, summary, details, starts_at, ends_at,
             location, competition, cancelled, created_by)
            VALUES (${teamId}::uuid, ${kind}, ${title}, ${summary}, ${details},
              ${startsAt}::timestamptz, ${endsAt}::timestamptz, ${location},
              ${competitionValue}, ${cancelled}, ${user}::uuid)`;
        }
      });
      return { saved: true };
    }
    case "robotics_save_score": {
      const teamId = id(input, "team_id");
      const eventId = id(input, "event_id");
      const criterion = text(input, "criterion", 80);
      const score = roboticsNumber(input, "score", 0);
      const maxScore = roboticsNumber(input, "max_score", 0.01);
      const notes = text(input, "notes", 500, true);
      if (score > maxScore) {
        throw new PublicError(400, "invalid_field", "A nota excede o máximo.");
      }
      await asUser(sql, user, async (tx) => {
        await requireRoboticsManager(tx, teamId);
        const [event] = await tx`SELECT id, competition FROM public.robotics_events
          WHERE id=${eventId}::uuid AND team_id=${teamId}::uuid
            AND kind='competition'`;
        if (!event) {
          throw new PublicError(
            404,
            "not_found",
            "Avaliações só podem ser registradas em uma competição da equipe.",
          );
        }
        if (event.competition === "fll") {
          validateRoboticsFllRubricScore({
            criterion,
            score,
            max_score: maxScore,
          });
        }
        await tx`INSERT INTO public.robotics_event_scores
          (event_id, criterion, score, max_score, notes, updated_by)
          VALUES (${eventId}::uuid, ${criterion}, ${score}, ${maxScore},
            ${notes}, ${user}::uuid)
          ON CONFLICT (event_id, criterion_key) DO UPDATE SET
            criterion=excluded.criterion, score=excluded.score,
            max_score=excluded.max_score, notes=excluded.notes,
            updated_by=excluded.updated_by, updated_at=now()`;
      });
      return { saved: true };
    }
    case "robotics_save_run": {
      const teamId = id(input, "team_id");
      const score = roboticsNumber(input, "score", 0);
      const notes = text(input, "notes", 500, true);
      await asUser(sql, user, async (tx) => {
        await requireRoboticsMember(tx, teamId);
        await tx`INSERT INTO public.robotics_robot_runs
          (team_id, performed_by, duration_seconds, score, notes)
          VALUES (${teamId}::uuid, ${user}::uuid, 150, ${score}, ${notes})`;
      });
      return { saved: true, duration_seconds: 150 };
    }
  }
}
