-- ==============================================================================
-- Slow Query: Non-optimized Order Search
-- ==============================================================================
-- Section: 02 - SQL Advanced and Query Optimization
-- Purpose: Query template that causes sequential scans on large tables due to 
--          lack of database indexes on foreign keys and filter columns.
-- ==============================================================================

SELECT 
    o.order_id,
    o.order_status,
    c.customer_city,
    c.customer_state
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
WHERE c.customer_state = 'SP'
  AND o.order_status = 'delivered'
  AND o.order_purchase_timestamp >= '2018-01-01 00:00:00'
  AND o.order_purchase_timestamp < '2018-04-01 00:00:00';
