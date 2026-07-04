-- PostgreSQL Audit Forensic Log Investigation Script
-- This script sets up a native log-querying table and demonstrates forensic queries 
-- for investigating unauthorized access, failed logins, and database alterations.

-- ============================================================================
-- 1. Setup Postgres CSV Log Table
-- ============================================================================
-- PostgreSQL logs can be loaded into a table for analysis.
-- To import logs, first create the target table:

CREATE TABLE IF NOT EXISTS public.postgres_log
(
  log_time timestamp(3) with time zone,
  user_name text,
  database_name text,
  process_id integer,
  connection_from text,
  session_id text,
  session_line_num bigint,
  command_tag text,
  session_start_time timestamp with time zone,
  virtual_transaction_id text,
  transaction_id bigint,
  error_severity text,
  sql_state_code text,
  message text,
  detail text,
  hint text,
  internal_query text,
  internal_query_pos integer,
  context text,
  query text,
  query_pos integer,
  location text,
  application_name text,
  backend_type text,
  leader_pid integer,
  query_id bigint
);

-- How to import logs manually (Run as superuser):
-- COPY public.postgres_log FROM '/var/lib/pgsql/data/log/postgresql-YYYY-MM-DD_HHMMSS.csv' WITH csv;

-- ============================================================================
-- 2. Forensic Investigation Queries
-- ============================================================================

-- Query 2.1: Investigate Failed Login Attempts (Brute Force Detection)
-- Traces failed authentication events, originating IP address, and targeted users.
SELECT 
    log_time,
    user_name AS targeted_user,
    connection_from AS source_ip_port,
    message
FROM public.postgres_log
WHERE error_severity = 'FATAL'
  AND message LIKE '%password authentication failed%'
ORDER BY log_time DESC;

-- Query 2.2: Investigate Schema Alterations (pgAudit DDL Log)
-- Extracts all DDL commands executed by users (CREATE, ALTER, DROP).
SELECT 
    log_time,
    user_name,
    database_name,
    -- Extracting details from the pgAudit signature:
    -- format: AUDIT: SESSION,parameter,sub_parameter,class,command,object_type,object_name,statement
    substring(message from 'AUDIT: SESSION,[0-9]+,[0-9]+,([A-Z]+),([A-Z\s]+)') AS audit_class_action,
    message AS audit_statement
FROM public.postgres_log
WHERE message LIKE '%AUDIT:%'
  AND message LIKE '%DDL%'
ORDER BY log_time DESC;

-- Query 2.3: Investigate Write Actions on Sensitive Tables (pgAudit Write Log)
-- Traces INSERT, UPDATE, or DELETE operations on sensitive public tables like payments.
SELECT 
    log_time,
    user_name,
    database_name,
    message AS audit_statement
FROM public.postgres_log
WHERE message LIKE '%AUDIT:%'
  AND message LIKE '%WRITE%'
  AND (message LIKE '%public.payments%' OR message LIKE '%public.orders%')
ORDER BY log_time DESC;

-- Query 2.4: Investigate Unauthorized Privilege Escalations (pgAudit Role Log)
-- Identifies changes in role memberships, grants, or permission alterations.
SELECT 
    log_time,
    user_name,
    database_name,
    message AS audit_statement
FROM public.postgres_log
WHERE message LIKE '%AUDIT:%'
  AND message LIKE '%ROLE%'
ORDER BY log_time DESC;
