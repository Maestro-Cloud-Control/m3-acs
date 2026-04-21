#!/bin/bash
# PostgreSQL backup and restore utility
# Must be executed with sudo privileges or as root.
# Connects to PostgreSQL via Unix socket (peer authentication) as the postgres user.
#
# Usage:
#   pgsql_backup_restore <backup|restore> <pattern> <backup_dir>
#
# IMPORTANT: Always quote the pattern to prevent shell glob expansion.
#
# Pattern:
#   '*'       — all databases (excluding template0, template1)
#   'mydb*'   — databases whose names start with "mydb"
#   'mydb'    — exact database name
#
# Examples:
#   pgsql_backup_restore backup '*' /opt/bareos/pgsql_dumps
#   pgsql_backup_restore backup 'dev1*' /opt/bareos/pgsql_dumps
#   pgsql_backup_restore restore '*' /tmp/bareos/opt/bareos/pgsql_dumps
#   pgsql_backup_restore restore 'app_db*' /tmp/bareos/opt/bareos/pgsql_dumps

set -e

if [ "$#" -ne 3 ]; then
  echo "Usage: $0 <backup|restore> <pattern> <backup_dir>"
  echo "  IMPORTANT: Quote the pattern to prevent shell glob expansion."
  echo "  Example: $0 backup '*' /opt/bareos/pgsql_dumps"
  echo "  Example: $0 restore 'dev1*' /tmp/bareos/opt/bareos/pgsql_dumps"
  exit 1
fi

MODE="$1"
PATTERN="$2"
BACKUP_DIR="$3"

PGUSER="postgres"
export PGPASSWORD="postgres"

# Convert shell glob wildcard to SQL LIKE wildcard for backup mode
SQL_PATTERN=$(echo "$PATTERN" | sed 's/\*/%/g')

case "$MODE" in
  backup)
    mkdir -p "$BACKUP_DIR"
    chown postgres "$BACKUP_DIR"
    DB_LIST=$(sudo -u postgres psql -d postgres -t -c \
      "SELECT datname FROM pg_database WHERE datname NOT IN ('template0','template1') AND datname LIKE '$SQL_PATTERN';")

    if [ -z "$(echo "$DB_LIST" | tr -d '[:space:]')" ]; then
      echo "No databases found matching pattern '$PATTERN'"
      exit 1
    fi

    for DB in $DB_LIST; do
      DB=$(echo "$DB" | xargs)
      [ -z "$DB" ] && continue
      BACKUP_FILE="${BACKUP_DIR}/${DB}.backup"
      echo "Backing up database '$DB' -> $BACKUP_FILE"
      sudo -u postgres pg_dump -F c -b -v -f "$BACKUP_FILE" "$DB"
    done
    ;;

  restore)
    BACKUP_FILES=$(ls ${BACKUP_DIR}/${PATTERN}.backup 2>/dev/null || true)

    if [ -z "$BACKUP_FILES" ]; then
      echo "No backup files found matching '${BACKUP_DIR}/${PATTERN}.backup'"
      exit 1
    fi

    for BACKUP_FILE in $BACKUP_FILES; do
      DB=$(basename "$BACKUP_FILE" .backup)

      DB_EXISTS=$(sudo -u postgres PGPASSWORD=postgres psql -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$DB'")
      if [ "$DB_EXISTS" != "1" ]; then
        echo "Creating database '$DB'..."
        sudo -u postgres createdb "$DB"
      else
        echo "Database '$DB' already exists."
      fi

      echo "Restoring '$DB' from $BACKUP_FILE..."
      sudo -u postgres PGPASSWORD=postgres pg_restore -d "$DB" -c -v "$BACKUP_FILE"
    done
    ;;

  *)
    echo "Unknown mode: '$MODE'. Use 'backup' or 'restore'."
    exit 1
    ;;
esac