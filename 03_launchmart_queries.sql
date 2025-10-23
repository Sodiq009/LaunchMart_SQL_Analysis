-- ==============================================
-- LaunchMart Analytics Queries
-- Schema: customers, products, orders, order_items, loyalty_points
-- ==============================================

-- =======================================================
-- 1 Count total number of customers who joined in 2023
-- =======================================================
SELECT 
    COUNT(*) AS total_customers_2023
FROM customers
WHERE EXTRACT(YEAR FROM join_date) = 2023;

-- =============================================================
-- 2 For each customer: customer_id, full_name, total_revenue
-- Sort by total_revenue descending
-- =============================================================
SELECT 
    c.customer_id,
    c.full_name,
    COALESCE(SUM(o.total_amount), 0) AS total_revenue
FROM customers c
LEFT JOIN orders o ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.full_name
ORDER BY total_revenue DESC;

-- =====================================================
-- 3 Top 5 customers by total_revenue with their rank
-- =====================================================
WITH customer_revenue AS (
    SELECT 
        c.customer_id,
        c.full_name,
        COALESCE(SUM(o.total_amount), 0) AS total_revenue
    FROM customers c
    LEFT JOIN orders o ON c.customer_id = o.customer_id
    GROUP BY c.customer_id, c.full_name
)
SELECT 
    customer_id,
    full_name,
    total_revenue,
    DENSE_RANK() OVER (ORDER BY total_revenue DESC) AS rank
FROM customer_revenue
ORDER BY rank
LIMIT 5;

-- ================================================================
-- 4 Monthly revenue for all months in 2023 (chronological order)
-- ================================================================
SELECT 
    EXTRACT(YEAR FROM order_date) AS year,
    TO_CHAR(order_date, 'Month') AS month,
    SUM(total_amount) AS monthly_revenue
FROM orders
WHERE EXTRACT(YEAR FROM order_date) = 2023
GROUP BY EXTRACT(YEAR FROM order_date), EXTRACT(MONTH FROM order_date), TO_CHAR(order_date, 'Month')
ORDER BY year, EXTRACT(MONTH FROM order_date);

-- ========================================================================
-- 5 Customers with no orders in the last 60 days (relative to 2023-12-31)
-- ========================================================================
WITH last_orders AS (
    SELECT 
        c.customer_id,
        c.full_name,
        MAX(o.order_date) AS last_order_date
    FROM customers c
    LEFT JOIN orders o ON c.customer_id = o.customer_id
    GROUP BY c.customer_id, c.full_name
)
SELECT 
    customer_id,
    full_name,
    last_order_date
FROM last_orders
WHERE last_order_date IS NULL 
   OR last_order_date < DATE '2023-12-31' - INTERVAL '60 days';

-- ===========================================================
-- 6 Average order value (AOV) for each customer with orders
-- ===========================================================
SELECT 
    c.customer_id,
    c.full_name,
    ROUND(AVG(o.total_amount), 2) AS aov
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.full_name
ORDER BY aov DESC;

-- ========================================================
-- 7 Total revenue + dense rank (highest spender = rank 1)
-- ========================================================
WITH customer_spend AS (
    SELECT 
        c.customer_id,
        c.full_name,
        SUM(o.total_amount) AS total_revenue
    FROM customers c
    JOIN orders o ON c.customer_id = o.customer_id
    GROUP BY c.customer_id, c.full_name
)
SELECT 
    customer_id,
    full_name,
    total_revenue,
    DENSE_RANK() OVER (ORDER BY total_revenue DESC) AS spend_rank
FROM customer_spend
ORDER BY spend_rank;

-- ==============================================
-- 8 Customers who placed more than 1 order
-- ==============================================
SELECT 
    c.customer_id,
    c.full_name,
    COUNT(o.order_id) AS order_count,
    MIN(o.order_date) AS first_order_date,
    MAX(o.order_date) AS last_order_date
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.full_name
HAVING COUNT(o.order_id) > 1
ORDER BY order_count DESC;

-- ======================================================================
-- 9 Total loyalty points per customer (include customers with 0 points)
-- ======================================================================
SELECT 
    c.customer_id,
    c.full_name,
    COALESCE(SUM(l.points_earned), 0) AS total_points
FROM customers c
LEFT JOIN loyalty_points l ON c.customer_id = l.customer_id
GROUP BY c.customer_id, c.full_name
ORDER BY total_points DESC;

-- ==============================================
-- 10 Loyalty Tiers Summary
-- ==============================================
WITH total_points AS (
    SELECT 
        c.customer_id,
        c.full_name,
        COALESCE(SUM(l.points_earned), 0) AS total_points
    FROM customers c
    LEFT JOIN loyalty_points l ON c.customer_id = l.customer_id
    GROUP BY c.customer_id, c.full_name
),
tiers AS (
    SELECT 
        customer_id,
        full_name,
        total_points,
        CASE 
            WHEN total_points < 100 THEN 'Bronze'
            WHEN total_points BETWEEN 100 AND 499 THEN 'Silver'
            WHEN total_points >= 500 THEN 'Gold'
        END AS tier
    FROM total_points
)
SELECT 
    tier,
    COUNT(*) AS tier_count,
    SUM(total_points) AS tier_total_points
FROM tiers
GROUP BY tier
ORDER BY tier_total_points DESC;

-- ===============================================================
-- 11 Customers who spent > ₦50,000 but have < 200 loyalty points
-- ===============================================================
WITH spend_points AS (
    SELECT 
        c.customer_id,
        c.full_name,
        COALESCE(SUM(o.total_amount), 0) AS total_spend,
        COALESCE(SUM(l.points_earned), 0) AS total_points
    FROM customers c
    LEFT JOIN orders o ON c.customer_id = o.customer_id
    LEFT JOIN loyalty_points l ON c.customer_id = l.customer_id
    GROUP BY c.customer_id, c.full_name
)
SELECT 
    customer_id,
    full_name,
    total_spend,
    total_points
FROM spend_points
WHERE total_spend > 50000 AND total_points < 200
ORDER BY total_spend DESC;

-- ====================================================================
-- 12 Churn Risk Customers (no orders in last 90 days AND Bronze tier)
-- ====================================================================
WITH last_orders AS (
    SELECT 
        c.customer_id,
        c.full_name,
        MAX(o.order_date) AS last_order_date
    FROM customers c
    LEFT JOIN orders o ON c.customer_id = o.customer_id
    GROUP BY c.customer_id, c.full_name
),
points_tier AS (
    SELECT 
        c.customer_id,
        COALESCE(SUM(l.points_earned), 0) AS total_points,
        CASE 
            WHEN COALESCE(SUM(l.points_earned), 0) < 100 THEN 'Bronze'
            WHEN COALESCE(SUM(l.points_earned), 0) BETWEEN 100 AND 499 THEN 'Silver'
            ELSE 'Gold'
        END AS tier
    FROM customers c
    LEFT JOIN loyalty_points l ON c.customer_id = l.customer_id
    GROUP BY c.customer_id
)
SELECT 
    lo.customer_id,
    lo.full_name,
    lo.last_order_date,
    pt.total_points
FROM last_orders lo
JOIN points_tier pt ON lo.customer_id = pt.customer_id
WHERE (lo.last_order_date IS NULL OR lo.last_order_date < DATE '2023-12-31' - INTERVAL '90 days')
  AND pt.tier = 'Bronze'
ORDER BY lo.last_order_date;
