{{ config(
    materialized = "incremental",
    unique_key = ['customer_id', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'CUSTOMER_LIFETIME_VALUE_MONTHLY'
) }}

WITH base AS (
    SELECT
        customer_id,
        customer_name,
        customer_segment,
        region_name,
        DATE_TRUNC('month', order_date) AS order_month,
        order_id,
        net_price
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
),

monthly_metrics AS (
    SELECT
        customer_id,
        customer_name,
        customer_segment,
        region_name,
        order_month,
        COUNT(DISTINCT order_id) AS total_orders,
        SUM(net_price)           AS monthly_revenue
    FROM base
    GROUP BY 1,2,3,4,5
),

running_totals AS (
    SELECT
        *,
        SUM(monthly_revenue) OVER (
            PARTITION BY customer_id
            ORDER BY order_month
        ) AS cumulative_revenue,

        LAG(monthly_revenue) OVER (
            PARTITION BY customer_id
            ORDER BY order_month
        ) AS prev_month_revenue
    FROM monthly_metrics
),

enriched AS (
    SELECT
        *,
        monthly_revenue / NULLIF(total_orders,0) AS avg_order_value,
        (monthly_revenue - COALESCE(prev_month_revenue,0))
            / NULLIF(prev_month_revenue,1)        AS revenue_growth_pct
    FROM running_totals
),

final AS (
    SELECT
        *,
        CASE
            WHEN cumulative_revenue >= 500000 THEN 'PLATINUM'
            WHEN cumulative_revenue >= 200000 THEN 'GOLD'
            WHEN cumulative_revenue >= 50000  THEN 'SILVER'
            ELSE 'BRONZE'
        END AS customer_ltv_band
    FROM enriched
)
SELECT * FROM final
