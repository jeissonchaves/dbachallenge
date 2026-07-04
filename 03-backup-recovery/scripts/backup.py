#!/usr/bin/env python3
# ==============================================================================
# PostgreSQL Backup Automation Script (pg_basebackup and WAL archive)
# ==============================================================================
# Section: 03 - Backup, Recovery and Operational Continuity
# Purpose: Performs native physical database backups (base backups) and forces
#          WAL segment archiving for incremental recovery points.
# Notes: Logs are saved directly into the postgres home directory to avoid OS
#        permission errors when executed as the postgres user.
# ==============================================================================

import os
import sys
import subprocess
import logging
import tarfile
import shutil
from datetime import datetime

# Configuration
BACKUP_PARENT_DIR = "/var/lib/pgsql/backups"
LOG_FILE_PATH = "/var/lib/pgsql/postgres_backup.log"

# Database Connection Settings
# Empty string forces Unix Domain Socket connection (peer authentication)
DB_HOST = ""
DB_PORT = "5432"
DB_NAME = "ecommerce"
DB_USER = "postgres"

def setup_logging():
    log_formatter = logging.Formatter('%(asctime)s [%(levelname)s] %(message)s')
    root_logger = logging.getLogger()
    root_logger.setLevel(logging.INFO)

    # File Handler
    try:
        file_handler = logging.FileHandler(LOG_FILE_PATH)
        file_handler.setFormatter(log_formatter)
        root_logger.addHandler(file_handler)
    except PermissionError as e:
        print(f"Error: Unable to write to log file at {LOG_FILE_PATH}: {str(e)}")
        sys.exit(1)

    # Console Handler
    console_handler = logging.StreamHandler(sys.stdout)
    console_handler.setFormatter(log_formatter)
    root_logger.addHandler(console_handler)

def run_command(cmd_list):
    try:
        result = subprocess.run(
            cmd_list,
            check=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )
        return result.stdout.strip()
    except subprocess.CalledProcessError as e:
        logging.error(f"Command execution failed: {' '.join(cmd_list)}")
        logging.error(f"Exit code: {e.returncode}")
        logging.error(f"Error output: {e.stderr.strip()}")
        raise e

def run_full_backup():
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    target_dir = os.path.join(BACKUP_PARENT_DIR, f"base_{timestamp}")
    archive_path = f"{target_dir}.tar.gz"

    logging.info(f"Starting physical base backup to: {target_dir}")

    if not os.path.exists(BACKUP_PARENT_DIR):
        try:
            os.makedirs(BACKUP_PARENT_DIR, exist_ok=True)
        except PermissionError as e:
            logging.error(f"Permission denied creating backups directory: {BACKUP_PARENT_DIR}")
            raise e

    # Command construction
    cmd = ["pg_basebackup"]
    if DB_HOST:
        cmd.extend(["-h", DB_HOST])
    
    cmd.extend([
        "-p", DB_PORT,
        "-U", DB_USER,
        "-D", target_dir,
        "-Fp",
        "-Xs",
        "-v"
    ])

    try:
        run_command(cmd)
        logging.info("pg_basebackup execution successful. Compressing target folder...")

        # Compress to tarball using native python tarfile
        with tarfile.open(archive_path, "w:gz") as tar:
            tar.add(target_dir, arcname=os.path.basename(target_dir))

        logging.info(f"Backup archive successfully written: {archive_path}")

        # Clean up uncompressed base folder
        if os.path.exists(target_dir):
            shutil.rmtree(target_dir)
            logging.info("Temporary backup directory removed.")

        logging.info("Full base backup operation completed successfully.")
    except Exception as e:
        logging.error(f"Failed to execute full base backup: {str(e)}")
        if os.path.exists(target_dir):
            shutil.rmtree(target_dir)
        sys.exit(1)

def run_wal_switch():
    logging.info("Forcing WAL segment switch for incremental backup point...")
    cmd = ["psql"]
    if DB_HOST:
        cmd.extend(["-h", DB_HOST])
        
    cmd.extend([
        "-p", DB_PORT,
        "-U", DB_USER,
        "-d", DB_NAME,
        "-c", "SELECT pg_switch_wal();"
    ])
    try:
        output = run_command(cmd)
        logging.info(f"WAL switch output: {output}")
        logging.info("WAL segment switch completed successfully.")
    except Exception as e:
        logging.error(f"WAL switch execution failed: {str(e)}")
        sys.exit(1)

def main():
    setup_logging()
    if len(sys.argv) < 2:
        logging.error("Usage: python3 backup.py {full|wal-switch}")
        sys.exit(1)

    backup_type = sys.argv[1]
    if backup_type == "full":
        run_full_backup()
    elif backup_type == "wal-switch":
        run_wal_switch()
    else:
        logging.error(f"Invalid backup type: {backup_type}. Options: full, wal-switch")
        sys.exit(1)

if __name__ == "__main__":
    main()
