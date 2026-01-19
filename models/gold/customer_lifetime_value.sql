{{ config(
    materialized = "incremental",
    unique_key = ['customer_id'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'CUSTOMER_LIFETIME_VALUE'
) }}

WITH base AS (
    SELECT
        customer_id,
        customer_name,
        customer_segment,
        MIN(order_date) AS first_order_date,
        MAX(order_date) AS last_order_date,
        COUNT(DISTINCT order_id) AS total_orders,
        SUM(net_price) AS lifetime_spend
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
    GROUP BY customer_id, customer_name, customer_segment
),

metrics AS (
    SELECT
        *,
        lifetime_spend / NULLIF(total_orders, 0) AS avg_order_value,
        DATEDIFF('day', first_order_date, last_order_date) AS customer_lifetime_days
    FROM base
)
SELECT
    *,
    CASE
        WHEN lifetime_spend >= 200000 THEN 'PLATINUM'
        WHEN lifetime_spend >= 100000 THEN 'GOLD'
        WHEN lifetime_spend >= 50000  THEN 'SILVER'
        ELSE 'BRONZE'
    END AS customer_tier
FROM metrics