#!/usr/bin/env python3
import os
import json
import logging
import urllib.request
import urllib.parse
import psycopg2

# Configuration
DB_HOST = "127.0.0.1"
DB_PORT = 5432
DB_NAME = "ecommerce"
DB_USER = "db_admin"
DB_PASS = os.getenv("DB_PASSWORD")
SLACK_WEBHOOK_URL = os.getenv("SLACK_WEBHOOK_URL", "")

# Logging setup
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[
        logging.StreamHandler(),
        logging.FileHandler("/var/lib/pgsql/dba_toolkit.log")
    ]
)

def get_connection():
    return psycopg2.connect(
        host=DB_HOST,
        port=DB_PORT,
        database=DB_NAME,
        user=DB_USER,
        password=DB_PASS
    )

def run_integrity_check(conn):
    logging.info("Starting database integrity checks...")
    cursor = conn.cursor()
    query = """
    SELECT 
        indrelid::regclass::text AS table_name,
        indexrelid::regclass::text AS index_name
    FROM pg_index 
    WHERE indisvalid = false;
    """
    cursor.execute(query)
    invalid_indexes = cursor.fetchall()
    cursor.close()
    return invalid_indexes

def run_table_sizes_report(conn):
    logging.info("Starting table sizes reporting...")
    cursor = conn.cursor()
    query = """
    SELECT
        relname AS table_name,
        pg_size_pretty(pg_total_relation_size(c.oid)) AS total_size,
        pg_total_relation_size(c.oid) AS size_bytes
    FROM pg_class c
    LEFT JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
    ORDER BY pg_total_relation_size(c.oid) DESC
    LIMIT 10;
    """
    cursor.execute(query)
    table_sizes = cursor.fetchall()
    
    cursor.execute("SELECT pg_size_pretty(pg_database_size(%s));", (DB_NAME,))
    db_size = cursor.fetchone()[0]
    
    cursor.close()
    return db_size, table_sizes

def run_unused_indexes_detection(conn):
    logging.info("Starting unused indexes detection...")
    cursor = conn.cursor()
    query = """
    SELECT
        relname AS table_name,
        indexrelname AS index_name,
        idx_scan
    FROM pg_stat_user_indexes
    WHERE idx_scan = 0
      AND indexrelname NOT IN (
          SELECT conname FROM pg_constraint WHERE contype IN ('p', 'u')
      )
    ORDER BY relname, indexrelname;
    """
    cursor.execute(query)
    unused_indexes = cursor.fetchall()
    cursor.close()
    return unused_indexes

def post_to_slack(message):
    logging.info("Posting summary report to Slack...")
    payload = {"text": message}
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        SLACK_WEBHOOK_URL,
        data=data,
        headers={"Content-Type": "application/json"}
    )
    try:
        with urllib.request.urlopen(req) as response:
            if response.status == 200:
                logging.info("Slack notification delivered successfully.")
            else:
                logging.error(f"Slack delivery failed with status: {response.status}")
    except Exception as e:
        logging.error(f"Error executing HTTP POST to Slack: {str(e)}")

def main():
    logging.info("DBA Toolkit started.")
    slack_summary = []
    slack_summary.append("*PostgreSQL DBA Toolkit Execution Report*")
    slack_summary.append(f"Target Database: `{DB_NAME}` on `{DB_HOST}`")
    
    try:
        conn = get_connection()
    except Exception as e:
        error_msg = f"FATAL: Database connection failed: {str(e)}"
        logging.error(error_msg)
        post_to_slack(f"*CRITICAL ALERT - DBA Toolkit Failure*\n{error_msg}")
        return
        
    try:
        # 1. Integrity check
        invalid_indexes = run_integrity_check(conn)
        if invalid_indexes:
            slack_summary.append("\n*1. Integrity Check: WARNING*")
            slack_summary.append("Found invalid/corrupt indexes that need rebuild:")
            for row in invalid_indexes:
                slack_summary.append(f"- Table: `{row[0]}`, Index: `{row[1]}`")
        else:
            slack_summary.append("\n*1. Integrity Check: OK*")
            slack_summary.append("No invalid or corrupt indexes detected.")
            
        # 2. Table Sizing Report
        db_size, table_sizes = run_table_sizes_report(conn)
        slack_summary.append(f"\n*2. Database Utilization: {db_size} total*")
        slack_summary.append("Top Tables by Size (including indexes):")
        for i, row in enumerate(table_sizes, 1):
            slack_summary.append(f"{i}. `{row[0]}`: {row[1]}")
            
        # 3. Unused Indexes Detection
        unused_indexes = run_unused_indexes_detection(conn)
        slack_summary.append("\n*3. Unused Indexes Scan*")
        if unused_indexes:
            slack_summary.append(f"Found {len(unused_indexes)} unused indexes (0 scans):")
            for row in unused_indexes[:10]: # limit to top 10 in notification to prevent spam
                slack_summary.append(f"- Table: `{row[0]}`, Index: `{row[1]}`")
            if len(unused_indexes) > 10:
                slack_summary.append(f"... and {len(unused_indexes) - 10} more. Check log for details.")
        else:
            slack_summary.append("No unused user indexes found. Storage is optimized.")
            
        # Post to Slack
        full_report = "\n".join(slack_summary)
        post_to_slack(full_report)
        
    except Exception as e:
        error_msg = f"ERROR: Toolkit execution encountered an error: {str(e)}"
        logging.error(error_msg)
        post_to_slack(f"*CRITICAL ALERT - DBA Toolkit Failure*\n{error_msg}")
    finally:
        conn.close()
        logging.info("DBA Toolkit completed.")

if __name__ == "__main__":
    main()
