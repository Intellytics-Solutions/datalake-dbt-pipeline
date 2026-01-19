{{ config(
    materialized = "incremental",
    unique_key = ['customer_id', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'CUSTOMER_CHURN_RISK'
) }}

WITH monthly_activity AS (
    SELECT
        customer_id,
        DATE_TRUNC('month', order_date) AS order_month,
        COUNT(DISTINCT order_id) AS orders_count,
        SUM(net_price) AS monthly_spend
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
    GROUP BY customer_id, order_month
),

lagged AS (
    SELECT
        *,
        LAG(orders_count) OVER (
            PARTITION BY customer_id ORDER BY order_month
        ) AS prev_orders
    FROM monthly_activity
)
SELECT
    *,
    CASE
        WHEN orders_count < COALESCE(prev_orders, 0) THEN 'CHURN_RISK'
        ELSE 'ACTIVE'
    END AS churn_flag
FROM lagged