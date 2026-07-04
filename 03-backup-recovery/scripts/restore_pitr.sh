#!/bin/bash
# ==============================================================================
# PostgreSQL Point-in-Time Recovery (PITR) Automation Script
# ==============================================================================
# Section: 03 - Backup, Recovery and Operational Continuity
# Purpose: Automates restoring a base backup tarball and configuring PostgreSQL
#          to replay archived WAL segments up to a specific target timestamp.
# Warning: This script must be run directly on the database host server.
# ==============================================================================

set -euo pipefail

# Check for root/postgres user execution
if [ "$(id -u)" -ne 26 ] && [ "$(id -u)" -ne 0 ]; then
    echo "Error: This script must be run as root or the postgres user (uid 26)."
    exit 1
fi

# Variables
DATA_DIR="/var/lib/pgsql/data"
BACKUPS_DIR="/var/lib/pgsql/backups"
WAL_ARCHIVE_DIR="/var/lib/pgsql/wal_archive"

# Input Arguments
BACKUP_TARBALL="${1:-}" # Example: base_20260703_120000.tar.gz
TARGET_TIME="${2:-}"    # Example: '2026-07-03 12:05:00 America/Bogota'

if [ -z "${BACKUP_TARBALL}" ] || [ -z "${TARGET_TIME}" ]; then
    echo "Usage: $0 <backup_tarball_filename> <target_timestamp>"
    echo "Example: $0 base_20260703_120000.tar.gz '2026-07-03 12:05:00 America/Bogota'"
    exit 1
fi

FULL_BACKUP_PATH="${BACKUPS_DIR}/${BACKUP_TARBALL}"

if [ ! -f "${FULL_BACKUP_PATH}" ]; then
    echo "Error: Backup file not found at ${FULL_BACKUP_PATH}"
    exit 1
fi

echo "======================================================================"
echo "Starting Point-in-Time Recovery (PITR) Process"
echo "Target Backup: ${BACKUP_TARBALL}"
echo "Target Time:   ${TARGET_TIME}"
echo "======================================================================"

# 1. Stop PostgreSQL service
echo "Stopping PostgreSQL service..."
systemctl stop postgresql

# 2. Backup current logs/configuration before clearing
echo "Backing up current configuration files..."
cp "${DATA_DIR}/postgresql.conf" /tmp/postgresql.conf.bak
cp "${DATA_DIR}/pg_hba.conf" /tmp/pg_hba.conf.bak

# 3. Clear data directory
echo "Clearing data directory: ${DATA_DIR}..."
rm -rf "${DATA_DIR:?}"/*

# 4. Extract base backup
echo "Extracting base backup..."
tar -xzf "${FULL_BACKUP_PATH}" --strip-components=1 -C "${DATA_DIR}"
chown -R postgres:postgres "${DATA_DIR}"

# 5. Restore configuration files
echo "Restoring configuration files..."
cp /tmp/postgresql.conf.bak "${DATA_DIR}/postgresql.conf"
cp /tmp/pg_hba.conf.bak "${DATA_DIR}/pg_hba.conf"
chown postgres:postgres "${DATA_DIR}/postgresql.conf" "${DATA_DIR}/pg_hba.conf"

# 6. Create recovery signal file (Required for PostgreSQL 12+)
# Instructs PostgreSQL to enter recovery mode upon startup rather than normal mode.
echo "Creating recovery signal file..."
touch "${DATA_DIR}/recovery.signal"
chown postgres:postgres "${DATA_DIR}/recovery.signal"

# 7. Configure recovery parameters in postgresql.auto.conf
# restore_command tells PG how to retrieve archived WAL segments.
# recovery_target_time tells PG when to stop replaying WAL logs.
echo "Configuring recovery target parameters..."
cat <<EOF >> "${DATA_DIR}/postgresql.auto.conf"
restore_command = 'cp ${WAL_ARCHIVE_DIR}/%f %p'
recovery_target_time = '${TARGET_TIME}'
recovery_target_action = 'promote'
EOF
chown postgres:postgres "${DATA_DIR}/postgresql.auto.conf"

# 8. Start PostgreSQL service
echo "Starting PostgreSQL in recovery mode..."
systemctl start postgresql

echo "======================================================================"
echo "Recovery initiated. Check database logs to monitor progress."
echo "Command to view logs: journalctl -u postgresql -n 50"
echo "======================================================================"
