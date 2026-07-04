-- =============================================================================
-- SQL Script: detect_deadlocks.sql
-- Description: Detects active locks, blocking chains, and locks holding resources.
--              Run this when connection counts spike or application threads wait.
-- =============================================================================

-- Query 1: Display the current active blocking chain in the database
-- Shows who is blocking whom, what they are running, and for how long.
SELECT
    blocked.pid AS blocked_pid,
    blocked.usename AS blocked_user,
    blocked.application_name AS blocked_app,
    blocked.client_addr AS blocked_client,
    age(clock_timestamp(), blocked.query_start) AS blocked_duration,
    blocked.query AS blocked_query,
    blocking.pid AS blocking_pid,
    blocking.usename AS blocking_user,
    blocking.application_name AS blocking_app,
    blocking.client_addr AS blocking_client,
    age(clock_timestamp(), blocking.query_start) AS blocking_duration,
    blocking.query AS blocking_query
FROM pg_stat_activity AS blocked
JOIN pg_stat_activity AS blocking
    ON blocking.pid = ANY(pg_blocking_pids(blocked.pid))
WHERE cardinality(pg_blocking_pids(blocked.pid)) > 0
ORDER BY blocked_duration DESC;

-- Query 2: Detailed lock inspection
-- Shows which relation is locked, lock mode (exclusive, share, etc.), and if it is granted.
SELECT
    l.pid,
    l.locktype,
    (SELECT datname FROM pg_database WHERE oid = l.database) AS db_name,
    l.relation::regclass AS relation_name,
    l.page,
    l.tuple,
    l.virtualxid,
    l.transactionid,
    l.classid,
    l.objid,
    l.objsubid,
    l.mode,
    l.granted,
    l.fastpath,
    a.usename,
    a.query,
    a.state,
    age(clock_timestamp(), a.query_start) AS query_duration
FROM pg_locks l
JOIN pg_stat_activity a ON l.pid = a.pid
WHERE NOT l.granted OR l.relation::regclass IS NOT NULL
ORDER BY query_duration DESC;

-- Query 3: Summary of active locks grouped by lock type and mode
SELECT 
    locktype, 
    mode, 
    granted, 
    count(*) AS lock_count
FROM pg_locks
GROUP BY locktype, mode, granted
ORDER BY lock_count DESC;
