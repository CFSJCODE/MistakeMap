import type postgres from "postgresjs";

type Queries = postgres.Sql | postgres.TransactionSql;

/**
 * public.error_types é uma taxonomia fixa (7 linhas hoje), só mudada por
 * migration — nenhuma Edge Function grava nela. Mas é lida pelo nome a cada
 * erro de uma análise de IA e a cada decisão do estudante (confirmar/
 * corrigir), ou seja, numa das funções mais chamadas do app. Cache em
 * memória, válido enquanto a instância da função ficar viva, evita essa ida
 * ao banco por erro/decisão.
 */
const TTL_MS = 10 * 60_000;
let cache: { byName: Map<string, string>; expiresAt: number } | null = null;

async function load(sql: Queries): Promise<Map<string, string>> {
  const rows = await sql<{ id: string; name: string }[]>`
    SELECT id,name FROM public.error_types`;
  const byName = new Map(rows.map((r) => [r.name, r.id]));
  cache = { byName, expiresAt: Date.now() + TTL_MS };
  return byName;
}

/** Id da categoria de erro pelo nome, ou null se não existe na taxonomia. */
export async function errorTypeId(
  sql: Queries,
  name: string,
): Promise<string | null> {
  const byName = cache && cache.expiresAt > Date.now()
    ? cache.byName
    : await load(sql);
  return byName.get(name) ?? null;
}

/** Só para teste: força a próxima chamada a reconsultar o banco. */
export function resetErrorTypesCacheForTest(): void {
  cache = null;
}
