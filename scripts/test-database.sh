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

if [[ -z "${PGLITE_MODULE:-}" ]]; then
  deps="$(mktemp -d)"
  trap 'rm -rf -- "$deps"' EXIT
  npm install --prefix "$deps" --no-audit --no-fund --ignore-scripts @electric-sql/pglite@0.6.1
  export PGLITE_MODULE="$deps/node_modules/@electric-sql/pglite/dist/index.js"
fi

status=0
for check in "$scripts_dir"/verify-*.sh "$scripts_dir"/verify-*.mjs; do
  echo "==> ${check##*/}"
  case "$check" in
    *.sh) bash "$check" || status=1 ;;
    *.mjs) node --experimental-transform-types "$check" || status=1 ;;
  esac
done
exit "$status"
