{{ config(
    materialized = "incremental",
    unique_key = ['supplier_name', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'SUPPLIER_RELIABILITY_SCORE'
) }}

WITH monthly_sales AS (
    SELECT
        supplier_name,
        DATE_TRUNC('month', order_date) AS order_month,
        COUNT(DISTINCT order_id) AS orders_count,
        SUM(net_price) AS revenue,
        SUM(quantity) AS total_quantity
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
    GROUP BY supplier_name, order_month
),
stats AS (
    SELECT
        *,
        AVG(revenue) OVER (PARTITION BY supplier_name) AS avg_revenue,
        STDDEV(revenue) OVER (PARTITION BY supplier_name) AS revenue_volatility
    FROM monthly_sales
)
SELECT
    *,
    CASE
        WHEN revenue >= avg_revenue AND revenue_volatility < avg_revenue * 0.3 THEN 'HIGH'
        WHEN revenue >= avg_revenue THEN 'MEDIUM'
        ELSE 'LOW'
    END AS reliability_score
FROM stats