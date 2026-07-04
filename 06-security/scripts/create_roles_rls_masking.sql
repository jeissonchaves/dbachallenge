-- PostgreSQL Security Hardening Script: Roles, RLS, and Data Masking
-- Run this script as the database administrator (db_admin) in the ecommerce database.

-- ============================================================================
-- 1. Separation of Roles
-- ============================================================================

-- Create readonly and readwrite roles if they do not exist
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'db_readonly') THEN
        CREATE ROLE db_readonly;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'db_readwrite') THEN
        CREATE ROLE db_readwrite;
    END IF;
END
$$;

-- Grant database connection permissions
GRANT CONNECT ON DATABASE ecommerce TO db_readonly;
GRANT CONNECT ON DATABASE ecommerce TO db_readwrite;

-- Grant schema usage
GRANT USAGE ON SCHEMA public TO db_readonly;
GRANT USAGE ON SCHEMA public TO db_readwrite;

-- Grant specific privileges to readonly
GRANT SELECT ON ALL TABLES IN SCHEMA public TO db_readonly;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO db_readonly;

-- Grant specific privileges to readwrite
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO db_readwrite;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO db_readwrite;

-- Create test users representing different access levels
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'analyst_user') THEN
        CREATE USER analyst_user WITH PASSWORD '<ANALYST_PASSWORD_PLACEHOLDER>';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_user') THEN
        CREATE USER app_user WITH PASSWORD '<APP_PASSWORD_PLACEHOLDER>';
    END IF;
END
$$;

-- Assign roles to users
GRANT db_readonly TO analyst_user;
GRANT db_readwrite TO app_user;


-- ============================================================================
-- 2. Row-Level Security (RLS)
-- ============================================================================

-- Enable RLS on the customers table
ALTER TABLE customers ENABLE ROW LEVEL SECURITY;

-- Drop existing policy if it exists
DROP POLICY IF EXISTS customers_regional_policy ON customers;

-- Create policy: db_readonly (analyst_user) can ONLY see customers located in São Paulo (SP).
-- The database owner/administrator (db_admin) bypasses this and can see all rows by default.
CREATE POLICY customers_regional_policy ON customers
    FOR SELECT
    TO db_readonly
    USING (customer_state = 'SP');


-- ============================================================================
-- 3. Dynamic Data Masking
-- ============================================================================

-- Add a dummy card_number column to payments for demonstration purposes
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name='payments' AND column_name='card_number'
    ) THEN
        ALTER TABLE payments ADD COLUMN card_number VARCHAR(19);
    END IF;
END
$$;

-- Populate dummy credit card numbers for credit_card payment types
UPDATE payments 
SET card_number = '4111-2222-3333-' || LPAD((payment_sequential * 100 + payment_installments)::text, 4, '0') 
WHERE payment_type = 'credit_card' AND card_number IS NULL;

-- Create a dynamic masking view
CREATE OR REPLACE VIEW v_payments AS
SELECT 
    order_id,
    payment_sequential,
    payment_type,
    payment_installments,
    payment_value,
    CASE 
        -- If the current user belongs to the db_admin role, show the unmasked card number
        WHEN pg_has_role(current_user, 'db_admin', 'member') THEN card_number
        -- Otherwise, mask the first 12 digits
        ELSE 'XXXX-XXXX-XXXX-' || RIGHT(card_number, 4)
    END AS card_number
FROM payments;

-- Grant select on the view to both roles
GRANT SELECT ON v_payments TO db_readonly;
GRANT SELECT ON v_payments TO db_readwrite;
