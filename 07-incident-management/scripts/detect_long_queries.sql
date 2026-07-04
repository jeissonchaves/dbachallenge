-- =============================================================================
-- SQL Script: detect_long_queries.sql
-- Description: Queries pg_stat_activity and pg_stat_statements to identify
--              queries running longer than 5 minutes or consuming significant
--              resources historically.
-- =============================================================================

-- Query 1: Active queries running for more than 5 minutes (excluding system processes)
SELECT
    pid,
    usename,
    application_name,
    client_addr,
    state,
    wait_event_type,
    wait_event,
    age(clock_timestamp(), query_start) AS duration,
    query
FROM pg_stat_activity
WHERE state NOT IN ('idle', 'idle in transaction (aborted)')
  AND query_start < now() - INTERVAL '5 minutes'
  AND pid <> pg_backend_pid()
ORDER BY duration DESC;

-- Query 2: Active sessions in "idle in transaction" state
-- These sessions can hold locks on tables without actively doing work, causing deadlocks.
SELECT
    pid,
    usename,
    application_name,
    client_addr,
    state,
    age(clock_timestamp(), query_start) AS query_duration,
    age(clock_timestamp(), state_change) AS idle_duration,
    query
FROM pg_stat_activity
WHERE state = 'idle in transaction'
ORDER BY idle_duration DESC;

-- Query 3: Top 10 historically slow queries by total execution time (requires pg_stat_statements)
SELECT
    queryid,
    calls,
    round(total_exec_time::numeric, 2) AS total_exec_time_ms,
    round(mean_exec_time::numeric, 2) AS mean_exec_time_ms,
    round((total_exec_time / 1000 / 60)::numeric, 2) AS total_exec_time_minutes,
    rows,
    query
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 10;
