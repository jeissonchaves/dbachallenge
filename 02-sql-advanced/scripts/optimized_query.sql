-- 1. Create B-Tree Indexes on filtering columns and foreign keys
-- In PostgreSQL, foreign keys are not automatically indexed. Adding an index on 
-- orders(customer_id) improves join performance significantly.
CREATE INDEX idx_orders_customer_id ON orders(customer_id);

-- Adding a composite index or single indexes on filtering columns allows the planner
-- to avoid scanning the entire table.
CREATE INDEX idx_orders_purchase_timestamp ON orders(order_purchase_timestamp);
CREATE INDEX idx_customers_state ON customers(customer_state);

-- 2. Execute target optimized query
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
