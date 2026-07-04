-- ==============================================================================
-- PostgreSQL Preventive Maintenance Queries
-- ==============================================================================
-- Section: 01 — Database Administration
-- Purpose: SQL scripts for database maintenance, health checks, index bloat detection,
--          and size monitoring.
-- ==============================================================================

-- 1. INDEX REINDEXATION & MAINTENANCE 
-- Identifies indexes that may need reindexing based on usage metrics.
REINDEX CONCURRENTLY rebuilds the index without blocking writes.

-- Rebuild a specific index concurrently:
REINDEX INDEX CONCURRENTLY idx_orders_purchase_timestamp;

-- Rebuild all indexes in a table concurrently:
REINDEX TABLE CONCURRENTLY orders;


-- 2. TABLE FRAGMENTATION
-- space inside table or index pages due to MVCC updates/deletes.

SELECT
    schemaname,
    relname AS table_name,
    pg_size_pretty(pg_relation_size(relid)) AS table_size,
    n_dead_tup AS dead_tuples,
    n_live_tup AS live_tuples,
    ROUND(100 * n_dead_tup / NULLIF(n_dead_tup + n_live_tup, 0),2) as dead_tuple_ratio,
    last_vacuum,
    last_autovacuum
FROM pg_stat_user_tables
WHERE (n_dead_tup + n_live_tup) > 0
ORDER BY n_dead_tup DESC;


-- 3. RUN STATISTICS (ANALYZE) 
-- Update statistics for the entire database:
 ANALYZE VERBOSE;
-- Update statistics for a specific table:
ANALYZE VERBOSE order_items;


-- 4. TABLE AND INDEX SIZE REPORTING 
-- Tracks size allocation across tables and index relations.

SELECT
    relname AS relation_name,
    pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
    pg_size_pretty(pg_relation_size(relid)) AS table_size,
    pg_size_pretty(pg_total_relation_size(relid) - pg_relation_size(relid)) AS index_size,
    pg_stat_get_live_tuples(relid) AS row_count
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC;


--  5. DISK GROWTH & WAL ARCHIVE CHECK
-- Monitors the WAL archiver process to verify it is keeping pace.
SELECT 
    archived_count, 
    last_archived_wal, 
    last_archived_time,
    failed_count,
    last_failed_wal,
    last_failed_time
FROM pg_stat_archiver;
