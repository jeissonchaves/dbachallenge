#!/bin/bash
# Purpose: Automates client-side CSV imports to remote PostgreSQL using \copy.

set -euo pipefail

# Resolve directories
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
DATA_DIR="$REPO_ROOT/data"

# Database Configuration
export PGHOST="${DB_HOST:-32.194.43.50}"
export PGPORT="${DB_PORT:-5432}"
export PGDATABASE="${DB_NAME:-ecommerce}"
export PGUSER="${DB_USER:-db_admin}"
if [ -z "${DB_PASSWORD:-}" ]; then
    echo "ERROR: La variable de entorno DB_PASSWORD no esta configurada."
    exit 1
fi
export PGPASSWORD="${DB_PASSWORD}"

echo "======================================================================"
echo "Starting CSV Import"
echo "======================================================================"
echo "Target Host: ${PGHOST}:${PGPORT}"
echo "Database:    ${PGDATABASE}"
echo "User:        ${PGUSER}"
echo "Source Dir:  ${DATA_DIR}"
echo "======================================================================"

# Function to run import
import_csv() {
    local table_name="$1"
    local csv_file="$2"
    local prefix_sql="${3:-}"

    echo -n "Importing ${csv_file} into table '${table_name}'... "
    
    local start_time
    start_time=$(date +%s.%N)
    psql -q <<EOF
${prefix_sql}
\copy ${table_name} FROM '${DATA_DIR}/${csv_file}' DELIMITER ',' CSV HEADER
EOF

    local end_time
    local duration
    end_time=$(date +%s.%N)
    duration=$(echo "${end_time} - ${start_time}" | bc 2>/dev/null || echo "N/A")

    # Fetch total rows in table for verification
    local row_count
    row_count=$(psql -t -A -c "SELECT COUNT(*) FROM ${table_name};")

    echo "Done! (Rows: ${row_count} | Time: ${duration:0:4}s)"
}

# Clean existing data to avoid PK conflicts if re-running
echo "Truncating existing tables before load..."
psql -c "TRUNCATE TABLE order_items, payments, orders, products, customers CASCADE;" > /dev/null

# Execute imports
import_csv "customers"   "customers.csv" ""
import_csv "products"    "products.csv"        ""
import_csv "orders"      "orders.csv"          "SET datestyle = 'ISO, MDY';"
import_csv "order_items" "order_items.csv"     ""
import_csv "payments"    "payments.csv"        ""
