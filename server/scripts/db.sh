#!/usr/bin/env sh
set -eu

ACTION="${1:-}"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
SERVER_DIR="$(dirname "$SCRIPT_DIR")"
MIGRATIONS_DIR="$SERVER_DIR/db/migrations"

case "$ACTION" in
  sqlc)
    cd "$SERVER_DIR"
    sqlc generate
    exit 0
    ;;
  validate)
    goose -dir "$MIGRATIONS_DIR" validate
    exit 0
    ;;
esac

if [ -z "${DATABASE_URL:-}" ]; then
  echo "DATABASE_URL is required (do not point destructive commands at production)." >&2
  exit 1
fi

# Never print DATABASE_URL or credentials.
case "$ACTION" in
  up)
    goose -dir "$MIGRATIONS_DIR" postgres "$DATABASE_URL" up
    ;;
  down)
    goose -dir "$MIGRATIONS_DIR" postgres "$DATABASE_URL" down
    ;;
  down-to-zero)
    goose -dir "$MIGRATIONS_DIR" postgres "$DATABASE_URL" down-to 0
    ;;
  status)
    goose -dir "$MIGRATIONS_DIR" postgres "$DATABASE_URL" status
    ;;
  roundtrip)
    goose -dir "$MIGRATIONS_DIR" validate
    goose -dir "$MIGRATIONS_DIR" postgres "$DATABASE_URL" up
    goose -dir "$MIGRATIONS_DIR" postgres "$DATABASE_URL" status
    goose -dir "$MIGRATIONS_DIR" postgres "$DATABASE_URL" down-to 0
    goose -dir "$MIGRATIONS_DIR" postgres "$DATABASE_URL" up
    ;;
  *)
    echo "Usage: $0 {validate|up|down|down-to-zero|status|roundtrip|sqlc}" >&2
    exit 2
    ;;
esac
