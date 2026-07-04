-- =============================================================================
-- SQL Script: kill_blocking_queries.sql
-- WARNING: USE WITH EXTREME CAUTION.
-- Description: Provides utility queries to cancel or terminate backend sessions
--              causing lock contention or resource exhaustion, safely excluding
--              critical system and replication backends.
-- =============================================================================

-- Query 1: Safe Dry-Run List
-- Lists all active user queries running for more than 2 minutes that are candidates
-- for cancellation, excluding autovacuum, replication, and the current session.
SELECT
    pid,
    usename,
    application_name,
    client_addr,
    state,
    age(clock_timestamp(), query_start) AS duration,
    query
FROM pg_stat_activity
WHERE state != 'idle'
  AND query_start < now() - INTERVAL '2 minutes'
  -- Exclude current connection
  AND pid <> pg_backend_pid()
  -- Exclude replication connections
  AND backend_type <> 'walsender'
  -- Exclude autovacuum workers
  AND query NOT LIKE 'autovacuum:%'
  -- Exclude logical replication workers
  AND backend_type NOT IN ('logical replication launcher', 'logical replication worker')
ORDER BY duration DESC;

-- Query 2: Gracefully cancel candidates (Sends SIGINT)
-- Replace the INTERVAL with the target criteria to execute.
-- pg_cancel_backend rolls back the current query but keeps the connection open.
/*
SELECT 
    pid,
    usename,
    pg_cancel_backend(pid) AS cancelled,
    query
FROM pg_stat_activity
WHERE state != 'idle'
  AND query_start < now() - INTERVAL '5 minutes'
  AND pid <> pg_backend_pid()
  AND backend_type <> 'walsender'
  AND query NOT LIKE 'autovacuum:%';
*/

-- Query 3: Forcefully terminate candidates (Sends SIGTERM)
-- WARNING: Terminating a connection using pg_terminate_backend drops the client connection completely.
-- Use this only if pg_cancel_backend fails to stop the query after 30 seconds.
/*
SELECT 
    pid,
    usename,
    pg_terminate_backend(pid) AS terminated,
    query
FROM pg_stat_activity
WHERE state != 'idle'
  AND query_start < now() - INTERVAL '10 minutes'
  AND pid <> pg_backend_pid()
  AND backend_type <> 'walsender'
  AND query NOT LIKE 'autovacuum:%';
*/
