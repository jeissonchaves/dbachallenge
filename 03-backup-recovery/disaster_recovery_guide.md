# PostgreSQL Point-in-Time Recovery (PITR) Disaster Recovery Manual

Section: 03 - Backup, Recovery and Operational Continuity  
Topic: Physical Recovery and Transaction Replay Procedures  

---

## 1. Overview
This manual provides the step-by-step procedure to recover the database instance from a catastrophic failure or accidental data deletion (such as dropped tables or corrupted records) using physical base backups and continuous Write-Ahead Log (WAL) archiving.

---

## 2. Prerequisites
Before initiating the recovery process, verify the following files and directories exist on the host server:
1. **Base Backup:** A compressed base backup tarball located in `/var/lib/pgsql/backups/` (e.g., `base_20260703_184127.tar.gz`).
2. **WAL Archive Directory:** The directory `/var/lib/pgsql/wal_archive/` must contain all WAL segments generated since the base backup was taken.
3. **Target Timestamp:** The exact date, time, and timezone to recover up to (e.g., '2026-07-03 18:43:59 America/Bogota').

---

## 3. Recovery Procedure (Step-by-Step)

The automated script [restore_pitr.sh](./scripts/restore_pitr.sh) performs the following steps. If executing manually, follow these instructions:

### Step 3.1: Stop the PostgreSQL Service
To prevent concurrent writes and release open file descriptors, shut down the database engine:
```bash
sudo systemctl stop postgresql
```

### Step 3.2: Backup Existing Configurations
Copy the active configuration files to a temporary location before clearing the directory:
```bash
cp /var/lib/pgsql/data/postgresql.conf /tmp/postgresql.conf.bak
cp /var/lib/pgsql/data/pg_hba.conf /tmp/pg_hba.conf.bak
```

### Step 3.3: Clear the Data Directory
Clear all files inside the PostgreSQL data directory to prepare for base restoration:
```bash
rm -rf /var/lib/pgsql/data/*
```

### Step 3.4: Restore the Base Backup
Extract the target base backup tarball directly into the empty data directory:
```bash
tar -xzf /var/lib/pgsql/backups/base_20260703_184127.tar.gz -C /var/lib/pgsql/data/
```

### Step 3.5: Restore Configuration Files
Restore the configuration files copied in Step 3.2:
```bash
cp /tmp/postgresql.conf.bak /var/lib/pgsql/data/postgresql.conf
cp /tmp/pg_hba.conf.bak /var/lib/pgsql/data/pg_hba.conf
chown postgres:postgres /var/lib/pgsql/data/postgresql.conf /var/lib/pgsql/data/pg_hba.conf
```

### Step 3.6: Create the Recovery Signal File
Create an empty file named `recovery.signal` in the database directory. This instructs PostgreSQL 16 to enter recovery mode upon startup and replay archived logs:
```bash
touch /var/lib/pgsql/data/recovery.signal
chown postgres:postgres /var/lib/pgsql/data/recovery.signal
```

### Step 3.7: Configure Recovery Parameters
Define how PostgreSQL will retrieve WAL segments and when it should stop replaying. Append these configurations to `/var/lib/pgsql/data/postgresql.auto.conf`:
```ini
restore_command = 'cp /var/lib/pgsql/wal_archive/%f %p'
recovery_target_time = '2026-07-03 18:43:59 America/Bogota'
recovery_target_action = 'promote'
```
* `restore_command`: Instructs the engine to copy segments from the archive path (`/var/lib/pgsql/wal_archive/`) into the active transaction directory.
* `recovery_target_time`: The stopping point for the recovery.
* `recovery_target_action = 'promote'`: Promotes the instance to primary read-write mode once the target time is reached.

### Step 3.8: Start PostgreSQL and Monitor Logs
Start the database service:
```bash
sudo systemctl start postgresql
```

Immediately tail the system log to verify that the WAL segments are being successfully replayed:
```bash
sudo journalctl -u postgresql -n 100 -f
```

---

## 4. Verification Check
Connect to the database via `psql` or DBeaver and run verification queries to ensure that the dropped tables and records exist:
```sql
SELECT count(*) FROM payments;
```
Verify that the `recovery.signal` file was automatically removed from `/var/lib/pgsql/data/`, indicating the database has successfully transitioned to normal operational mode.
