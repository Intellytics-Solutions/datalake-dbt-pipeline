{{ config(
    materialized = "incremental",
    unique_key = ['supplier_name', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'SUPPLIER_DELIVERY_CONSISTENCY_SCORE'
) }}

WITH base AS (
    SELECT
        supplier_name,
        DATE_TRUNC('month', order_date) AS order_month,
        net_price
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
),

monthly AS (
    SELECT
        supplier_name,
        order_month,
        SUM(net_price) AS total_revenue
    FROM base
    GROUP BY 1,2
),

stats AS (
    SELECT
        *,
        AVG(total_revenue) OVER (PARTITION BY supplier_name) AS avg_monthly_revenue,
        STDDEV(total_revenue) OVER (PARTITION BY supplier_name) AS revenue_volatility
    FROM monthly
),

scored AS (
    SELECT
        *,
        avg_monthly_revenue / NULLIF(revenue_volatility,1) AS consistency_score
    FROM stats
),

final AS (
    SELECT
        *,
        CASE
            WHEN consistency_score >= 10 THEN 'AAA'
            WHEN consistency_score >= 5  THEN 'AA'
            WHEN consistency_score >= 2  THEN 'A'
            ELSE 'B'
        END AS supplier_rating
    FROM scored
)
SELECT * FROM final