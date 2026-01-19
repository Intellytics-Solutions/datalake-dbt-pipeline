{{ config(
    materialized = "incremental",
    unique_key = ['region_name', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'REGION_MONTHLY_GROWTH_TRENDS'
) }}

WITH monthly_region AS (
    SELECT
        region_name,
        DATE_TRUNC('month', order_date) AS order_month,
        SUM(net_price) AS monthly_revenue
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
    GROUP BY region_name, order_month
),

growth AS (
    SELECT
        *,
        LAG(monthly_revenue) OVER (
            PARTITION BY region_name ORDER BY order_month
        ) AS prev_month_revenue
    FROM monthly_region
)
SELECT
    *,
    (monthly_revenue - COALESCE(prev_month_revenue, 0)) AS revenue_growth,
    ROUND(
        (monthly_revenue - COALESCE(prev_month_revenue, 0)) /
        NULLIF(prev_month_revenue, 0) * 100, 2
    ) AS growth_percent
FROM growth