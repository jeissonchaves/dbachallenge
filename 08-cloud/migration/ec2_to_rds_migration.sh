#!/bin/bash
# =============================================================================
# Bash Script: ec2_to_rds_migration.sh
# Description: Automates the migration process of the 'ecommerce' database
#              from the self-managed EC2 instance to the target AWS RDS instance
#              using pg_dump (custom format) and pg_restore.
# =============================================================================

set -e

# Configuration variables
SRC_HOST="32.194.43.50"
SRC_PORT="5432"
SRC_USER="db_admin"
SRC_DB="ecommerce"

# Target RDS connection parameters (these can be overridden via environment variables)
TGT_HOST="${TGT_HOST:-}"
TGT_PORT="${TGT_PORT:-5432}"
TGT_USER="${TGT_USER:-pgadmin}"
TGT_DB="${TGT_DB:-ecommerce}"
TGT_PASSWORD="${TGT_PASSWORD:-}"

DUMP_FILE="/tmp/ecommerce_migration_$(date +%Y%m%d_%H%M%S).dump"

echo "=== INICIANDO PROCESO DE MIGRACIÓN HÍBRIDA (EC2 -> RDS) ==="
echo "Fecha y hora: $(date)"

# Check target host configuration
if [ -z "$TGT_HOST" ]; then
  echo "ERROR: Debe configurar la variable TGT_HOST con el endpoint de su base de datos RDS."
  exit 1
fi

if [ -z "$TGT_PASSWORD" ]; then
  echo "ERROR: Debe configurar la variable TGT_PASSWORD con la contrasena de la RDS."
  exit 1
fi

# Check source host configuration
if [ -z "${SRC_PASSWORD:-}" ]; then
  echo "ERROR: Debe configurar la variable de entorno SRC_PASSWORD con la contrasena de la EC2 de origen."
  exit 1
fi

# Step 1: Export database from EC2 source
echo "Step 1: Exportando base de datos de origen (EC2: $SRC_HOST)..."
START_TIME=$(date +%s)

# Execute pg_dump in custom directory format (compressed)
PGPASSWORD="$SRC_PASSWORD" pg_dump -h "$SRC_HOST" -p "$SRC_PORT" -U "$SRC_USER" -d "$SRC_DB" -Fc -f "$DUMP_FILE"

echo "Exportación finalizada con éxito. Archivo de dump generado en: $DUMP_FILE"
ls -lh "$DUMP_FILE"

# Step 2: Restore dump into AWS RDS target
echo "Step 2: Restaurando esquema y datos en la RDS destino ($TGT_HOST)..."

# Ensure target database is clean (drop and create if needed, or simply restore)
# Since pg_restore needs the database to exist, we execute pg_restore directly
# using the target master credentials.
PGPASSWORD="$TGT_PASSWORD" pg_restore -h "$TGT_HOST" -p "$TGT_PORT" -U "$TGT_USER" -d "$TGT_DB" --clean --no-owner --no-privileges "$DUMP_FILE"

echo "Restauración finalizada con éxito."

# Step 3: Run row-count checks to verify integrity on both engines
echo "Step 3: Realizando auditoría de registros para validación de integridad..."

SQL_COUNT="SELECT 'customers' AS t, count(*) FROM customers UNION ALL SELECT 'orders', count(*) FROM orders UNION ALL SELECT 'order_items', count(*) FROM order_items UNION ALL SELECT 'payments', count(*) FROM payments;"

echo "--- Conteos en Origen (EC2) ---"
PGPASSWORD="$SRC_PASSWORD" psql -h "$SRC_HOST" -p "$SRC_PORT" -U "$SRC_USER" -d "$SRC_DB" -c "$SQL_COUNT"

echo "--- Conteos en Destino (RDS) ---"
PGPASSWORD="$TGT_PASSWORD" psql -h "$TGT_HOST" -p "$TGT_PORT" -U "$TGT_USER" -d "$TGT_DB" -c "$SQL_COUNT"

END_TIME=$(date +%s)
ELAPSED_TIME=$((END_TIME - START_TIME))

echo "=== MIGRACIÓN COMPLETADA EXITOSAMENTE ==="
echo "Tiempo transcurrido: $ELAPSED_TIME segundos."
echo "Limpiando archivos temporales..."
rm -f "$DUMP_FILE"
echo "Proceso finalizado."
