# Troubleshooting Log - Backup, Recovery and Monitoring Issues

This log documents all configuration issues, infrastructure errors, and operating system bugs encountered during the database administration, backup, and monitoring setup (Sections 3 and 4), along with their technical root causes and DBA mitigation procedures.

---

## 1. Section 3 - Backup and Recovery Issues

### Issue 1.1: Ident Authentication Failed for user "postgres" (backup.py)
* **Error Output:** `FATAL: Ident authentication failed for user "postgres"`
* **Root Cause:** The backup script was executed using `pg_basebackup -h localhost`. Connecting via TCP loopback (`localhost`) triggered the `host all all 127.0.0.1/32 ident` rule in `pg_hba.conf`. Since the system `ident` daemon was not running or mapping users, it rejected the connection.
* **Mitigation:** Updated `backup.py` to leave `DB_HOST` empty by default. When host is omitted, PostgreSQL utilities connect using Unix Domain Sockets which invoke `peer` authentication. Since the script runs under `sudo -u postgres`, peer validation succeeds automatically.

### Issue 1.2: Fallback Log Directory Write Permissions Denied
* **Error Output:** `PermissionError: [Errno 13] Permission denied: '/home/ec2-user/scripts/postgres_backup.log'`
* **Root Cause:** When `backup.py` ran as the OS user `postgres`, it could not write to the default `/var/log/` directory (owned by root). The script attempted to fall back to the current directory (`os.getcwd()`), which was `/home/ec2-user/scripts/` (owned by ec2-user). The `postgres` user had no write permissions there, causing the script to crash.
* **Mitigation:** Hardcoded the fallback log file path to `/var/lib/pgsql/postgres_backup.log`. This directory is the home directory of the `postgres` user on Linux and has guaranteed write access.

### Issue 1.3: Database Directory Missing or Empty on PITR Startup
* **Error Output:** `postgresql-check-db-dir: Directory "/var/lib/pgsql/data" is missing or empty.`
* **Root Cause:** The python backup script tarred the target directory with a root level folder (e.g. `base_20260703_185632/`). When `restore_pitr.sh` extracted the tarball, it placed all database engine files under a nested subdirectory instead of placing them directly in the root of the data folder `/var/lib/pgsql/data/`.
* **Mitigation:** Patched `restore_pitr.sh` to extract the tarball using the `tar` command with the `--strip-components=1` flag. This removes the first nested directory layer during extraction. Added a recursive `chown -R postgres:postgres /var/lib/pgsql/data/` command to guarantee correct file ownership.

### Issue 1.4: Crontab Command Not Found on EC2 Host
* **Error Output:** `crontab: command not found`
* **Root Cause:** Amazon Linux 2023 is a minimal distribution based on Fedora/CentOS Stream 9 and does not pre-install the traditional cron daemon.
* **Mitigation:** Installed the `cronie` package using DNF and enabled the service:
  ```bash
  sudo dnf install -y cronie
  sudo systemctl enable --now crond
  ```

---

## 2. Section 4 - Observability and Monitoring Issues

### Issue 2.1: Percona Release Repository Unsupported OS
* **Error Output:** `Specified repository is not supported for current operating system!`
* **Root Cause:** The script `/usr/bin/percona-release` reads `/etc/os-release` to find the version ID. On Amazon Linux 2023, the version is returned as `2023`, which doesn't match Percona's yum repository directory structure (which uses standard Red Hat Enterprise Linux releases `7`, `8`, `9`).
* **Mitigation:** Edited the shell script `/usr/bin/percona-release` using `sed` to force `OS_VER=9` for all `dnf` package operations, matching the compatible RHEL 9 repositories.

### Issue 2.2: DNF Metadata Download Failed (404 on $releasever)
* **Error Output:** `Status code: 404 for http://repo.percona.com/percona/yum/release/2023.12.20260629/RPMS/x86_64/...`
* **Root Cause:** Even with the OS version patched in the release script, the package manager (DNF) parses `$releasever` in `/etc/yum.repos.d/percona-*.repo` files using the local OS release string (`2023.12...`).
* **Mitigation:** Executed a global replacement in the repository config files to replace `$releasever` with static release `9`:
  ```bash
  sudo sed -i 's/\$releasever/9/g' /etc/yum.repos.d/percona-*.repo
  ```

### Issue 2.3: FATAL Could Not Access File "pg_stat_statements"
* **Error Output:** `FATAL: could not access file "pg_stat_statements": No such file or directory`
* **Root Cause:** The setting `shared_preload_libraries = 'pg_stat_statements'` was added to `postgresql.conf`, but the PostgreSQL contrib package containing the extension files was not installed.
* **Mitigation:** Installed the contrib RPM package and restarted the database service:
  ```bash
  sudo dnf install -y postgresql16-contrib
  sudo systemctl start postgresql
  ```

### Issue 2.4: PMM Agent Connection 403 Forbidden via Cloudflare
* **Error Output:** `unexpected HTTP status code received from server: 403 (Forbidden); transport: received unexpected content-type "text/html"`
* **Root Cause:** The gRPC communication traffic (based on HTTP/2) initiated by `pmm-agent` on the EC2 was intercepted by Cloudflare's Browser Integrity / Bot Detection firewall rules on the free `trycloudflare.com` quick tunnel, returning a Cloudflare HTML warning page.
* **Mitigation:** Implemented a hybrid routing topology. An SSH Reverse Port Forwarding Tunnel is established between the host machine and the EC2 so that `pmm-agent` can stream metrics securely to the local loopback `127.0.0.1:8443`, bypassing Cloudflare. The Cloudflare Tunnel remains active exclusively for browser dashboard visualization for the evaluators.

### Issue 2.5: Ident Authentication Failed for User "db_admin"
* **Error Output:** `Connection check failed: pq: Ident authentication failed for user "db_admin"`
* **Root Cause:** When `pmm-admin add postgresql` attempted to connect to `127.0.0.1`, it matched the `host all all 127.0.0.1/32 ident` rule in `pg_hba.conf`. Since `ident` requires matching OS users and PMM runs as a system daemon, it was rejected.
* **Mitigation:** Updated `pg_hba.conf` to change IPv4 and IPv6 loopback connection methods from `ident` to `scram-sha-256`, forcing secure password validation:
  ```
  host    all             all             127.0.0.1/32            scram-sha-256
  host    all             all             ::1/128                 scram-sha-256
  ```
  Reloaded the engine configuration using `sudo systemctl reload postgresql`.

---

## 3. SSH Reverse Tunnel Setup Runbook

To establish the secure reverse tunnel channel for metric streaming:

1. **Local machine PMM Server container port mapping:**
   PMM Server container maps port `443` (HTTPS) to local port `8443` via Docker Compose.

2. **Establish connection with SSH Reverse Tunnel:**
   From the local client terminal, connect to the EC2 using the `-R` parameter to forward remote port `8443` to the local loopback port `8443`:
   ```bash
   ssh -i ~/Downloads/dba-challenge-key.pem -R 8443:localhost:8443 ec2-user@32.194.43.50
   ```

3. **Configure the agent on the remote host:**
   Point the local agent to the redirected port:
   ```bash
   sudo pmm-admin config --force --server-insecure-tls --server-url=https://admin:admin@127.0.0.1:8443
   ```
