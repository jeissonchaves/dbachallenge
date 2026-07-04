-- ==============================================================================
-- Stored Procedure: Monthly Sales Summary
-- ==============================================================================
-- Section: 02 - SQL Advanced and Query Optimization
-- Purpose: Generates monthly business performance aggregates (sales and orders)
--          and stores/upserts them into a dedicated summary table.
-- ==============================================================================

CREATE OR REPLACE PROCEDURE sp_generate_monthly_sales_summary(
    IN p_year INT,
    IN p_month INT,
    OUT p_total_sales NUMERIC,
    OUT p_processed_orders INT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_start_date TIMESTAMP;
    v_end_date TIMESTAMP;
    v_avg_value NUMERIC(10,2);
BEGIN
    -- Input parameters validation
    IF p_year IS NULL OR p_month IS NULL OR p_month < 1 OR p_month > 12 THEN
        RAISE EXCEPTION 'Invalid parameters: Year %, Month %', p_year, p_month;
    END IF;

    -- Define start and end date ranges for search
    v_start_date := MAKE_TIMESTAMP(p_year, p_month, 1, 0, 0, 0);
    v_end_date := v_start_date + INTERVAL '1 month';

    -- Initialize output targets
    p_total_sales := 0.00;
    p_processed_orders := 0;

    -- Query aggregates for specified time window
    SELECT 
        COALESCE(SUM(oi.price), 0.00),
        COUNT(DISTINCT o.order_id)
    INTO 
        p_total_sales,
        p_processed_orders
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_purchase_timestamp >= v_start_date
      AND o.order_purchase_timestamp < v_end_date;

    -- Exit if no data exists for the period
    IF p_processed_orders = 0 THEN
        RETURN;
    END IF;

    -- Compute secondary metric
    v_avg_value := p_total_sales / p_processed_orders;

    -- Create summary metrics schema table if not exists
    CREATE TABLE IF NOT EXISTS monthly_sales_summary (
        summary_year INT,
        summary_month INT,
        total_sales NUMERIC(15,2),
        total_orders INT,
        average_order_value NUMERIC(10,2),
        calculated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (summary_year, summary_month)
    );

    -- Insert or Update stats for target month (Upsert)
    INSERT INTO monthly_sales_summary (
        summary_year,
        summary_month,
        total_sales,
        total_orders,
        average_order_value,
        calculated_at
    )
    VALUES (
        p_year,
        p_month,
        p_total_sales,
        p_processed_orders,
        v_avg_value,
        CURRENT_TIMESTAMP
    )
    ON CONFLICT (summary_year, summary_month) 
    DO UPDATE SET
        total_sales = EXCLUDED.total_sales,
        total_orders = EXCLUDED.total_orders,
        average_order_value = EXCLUDED.average_order_value,
        calculated_at = EXCLUDED.calculated_at;

EXCEPTION
    WHEN OTHERS THEN
        -- In PL/pgSQL, entering an EXCEPTION block creates a subtransaction (savepoint).
        -- If an exception occurs, the subtransaction automatically rolls back, ensuring
        -- atomic execution. We raise the custom message for tracking.
        RAISE EXCEPTION 'Failed executing monthly closing for %-%: %', p_year, p_month, SQLERRM;
END;
$$;
