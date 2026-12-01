#!/usr/bin/env bash
# Linux, usuário sem privilégios de root. Requer PostgreSQL 15+, Deno e Node.js 24+.
# Opcional: informe PG_BIN e PGLITE_MODULE para reutilizar instalações locais.
set -euo pipefail

scripts_dir="$(cd "$(dirname "$0")" && pwd)"
if [[ -z "${PG_BIN:-}" ]]; then
  PG_BIN="$(pg_config --bindir)"
fi
export PG_BIN
export PATH="$PG_BIN:$PATH"
for tool in initdb pg_ctl psql deno node; do
  if ! command -v "$tool" >/dev/null; then
    echo "Dependência ausente: $tool" >&2
    exit 1
  fi
done

deps="$(mktemp -d)"
trap 'rm -rf -- "$deps" "$scripts_dir/../node_modules"' EXIT

if [[ -z "${PGLITE_MODULE:-}" ]]; then
  npm install --prefix "$deps" --no-audit --no-fund --ignore-scripts @electric-sql/pglite@0.6.1
  export PGLITE_MODULE="$deps/node_modules/@electric-sql/pglite/dist/index.js"
fi

# postgres/aws4fetch: as Edge Functions os resolvem via import map do Deno
# (supabase/functions/deno.json), que o Node não lê. Instala as mesmas
# versões e um pacote "postgresjs" que só reexporta "postgres", para os
# scripts .mjs que importam módulos de _shared/ que dependem delas (sem
# precisar conectar de verdade: database() nunca é chamado nesses testes).
npm install --prefix "$deps" --no-audit --no-fund --ignore-scripts postgres@3.4.7 aws4fetch@1.0.20
mkdir -p "$deps/node_modules/postgresjs"
cat > "$deps/node_modules/postgresjs/package.json" <<'PKGJSON'
{"name":"postgresjs","version":"0.0.0","type":"module","main":"index.js"}
PKGJSON
printf 'export { default } from "postgres";\n' > "$deps/node_modules/postgresjs/index.js"
# Node resolve módulos de node_modules subindo a partir do arquivo que
# importa; o alvo precisa estar na raiz do repositório para valer para
# qualquer script em scripts/.
ln -sfn "$deps/node_modules" "$scripts_dir/../node_modules"

status=0
for check in "$scripts_dir"/verify-*.sh "$scripts_dir"/verify-*.mjs; do
  echo "==> ${check##*/}"
  case "$check" in
    *.sh) bash "$check" || status=1 ;;
    *.mjs) node --experimental-transform-types "$check" || status=1 ;;
  esac
done
exit "$status"
