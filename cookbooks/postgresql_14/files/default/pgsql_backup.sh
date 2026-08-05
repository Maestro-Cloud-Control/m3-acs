#!/bin/bash

PG_USER="postgres"
export PGPASSWORD="postgres"

usage() {
  echo "Usage:"
  echo "  $0 backup <dir>   - Backup all databases to <dir>"
  echo "  $0 restore <dir>  - Restore all databases from <dir>"
  exit 1
}

# --- Validate arguments -------------------------------------------------------
if [[ $# -ne 2 ]]; then
  usage
fi

MODE="$1"
BACKUP_DIR="$2"

# --- BACKUP -------------------------------------------------------------------
do_backup() {
  DATE=$(date +%Y-%m-%d-%H%M%S)

  mkdir -p "${BACKUP_DIR}"
  chmod 700 "${BACKUP_DIR}"

  echo "Starting backup to: ${BACKUP_DIR}"
  echo "Timestamp: ${DATE}"
  echo "--------------------------------------------"

  echo "Backing up global objects..."
  pg_dumpall --globals-only -U ${PG_USER} > "${BACKUP_DIR}/globals-${DATE}.sql"
  chmod 600 "${BACKUP_DIR}/globals-${DATE}.sql"
  echo "Globals backed up."

  DATABASES=$(psql -U ${PG_USER} -t -c "SELECT datname FROM pg_database WHERE datistemplate = false AND datname != 'postgres';")

  for DB in $DATABASES; do
    echo "--------------------------------------------"
    echo "Backing up database: $DB"
    pg_dump -U ${PG_USER} "$DB" > "${BACKUP_DIR}/${DB}-${DATE}.sql"
    chmod 600 "${BACKUP_DIR}/${DB}-${DATE}.sql"
    echo "Done: ${DB}-${DATE}.sql"
  done

  echo "============================================"
  echo "Backup completed: $(date)"
  echo "Location: ${BACKUP_DIR}"
}

# --- RESTORE ------------------------------------------------------------------
do_restore() {
  if [[ ! -d "${BACKUP_DIR}" ]]; then
    echo "ERROR: Directory '${BACKUP_DIR}' does not exist."
    exit 1
  fi

  # Auto-detect the latest timestamp from backup files
  DATE=$(ls "${BACKUP_DIR}"/*.sql 2>/dev/null \
    | grep -v "/globals-" \
    | sed 's/.*-\([0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}-[0-9]\{6\}\)\.sql$/\1/' \
    | sort -u \
    | tail -1)

  if [[ -z "$DATE" ]]; then
    echo "ERROR: No backup files found in '${BACKUP_DIR}'."
    exit 1
  fi

  echo "Starting restore from: ${BACKUP_DIR}"
  echo "Detected timestamp: ${DATE}"
  echo "--------------------------------------------"

  # Restore globals if present
  GLOBALS_FILE="${BACKUP_DIR}/globals-${DATE}.sql"
  if [[ -f "$GLOBALS_FILE" ]]; then
    echo "Restoring global objects (roles, tablespaces)..."
    psql -U ${PG_USER} -f "$GLOBALS_FILE"
    echo "Globals restored."
  else
    echo "WARNING: No globals file found, skipping."
  fi

  # Restore each database
  for BACKUP_FILE in "${BACKUP_DIR}"/*-${DATE}.sql; do
    FILENAME=$(basename "$BACKUP_FILE")

    # Skip globals file
    if [[ "$FILENAME" == globals-* ]]; then
      continue
    fi

    # Parse DB name by stripping the trailing -DATE.sql suffix
    DB="${FILENAME%-${DATE}.sql}"

    echo "--------------------------------------------"
    echo "Restoring database: $DB"
    echo "From file: $FILENAME"

    # Check if database already exists
    DB_EXISTS=$(psql -U ${PG_USER} -tAc "SELECT 1 FROM pg_database WHERE datname = '${DB}';")
    
    if [[ "$DB_EXISTS" == "1" ]]; then
      echo "Database '${DB}' already exists -- dropping to ensure a clean slate..."
      psql -U ${PG_USER} -c "DROP DATABASE \"${DB}\" WITH (FORCE);"
    fi

    # Recreate the fresh database
    echo "Creating database '${DB}'..."
    psql -U ${PG_USER} -c "CREATE DATABASE \"${DB}\";"

    # Perform the restore
    psql -U ${PG_USER} -d "${DB}" -f "${BACKUP_FILE}"

    if [[ $? -eq 0 ]]; then
      echo "Restored successfully: $DB"
    else
      echo "ERROR: Failed to restore: $DB"
    fi
  done

  echo "============================================"
  echo "Restore completed: $(date)"
}

# --- MODE DISPATCH ------------------------------------------------------------
case "$MODE" in
  backup)
    do_backup
    ;;
  restore)
    do_restore
    ;;
  *)
    echo "ERROR: Unknown mode: '$MODE'"
    usage
    ;;
esac

unset PGPASSWORD