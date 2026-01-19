{{ config(
    materialized = "incremental",
    unique_key = ['region_name', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'REGION_SEASONALITY_INDEX'
) }}

WITH base AS (
    SELECT
        region_name,
        DATE_TRUNC('month', order_date) AS order_month,
        net_price
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
),

monthly AS (
    SELECT
        region_name,
        order_month,
        SUM(net_price) AS monthly_revenue
    FROM base
    GROUP BY 1,2
),

rolling_metrics AS (
    SELECT
        *,
        AVG(monthly_revenue) OVER (
            PARTITION BY region_name
            ORDER BY order_month
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS rolling_3m_avg
    FROM monthly
),

final AS (
    SELECT
        *,
        monthly_revenue / NULLIF(rolling_3m_avg,1) AS seasonality_index,
        CASE
            WHEN monthly_revenue > rolling_3m_avg * 1.25 THEN 'PEAK'
            WHEN monthly_revenue < rolling_3m_avg * 0.75 THEN 'LOW'
            ELSE 'NORMAL'
        END AS seasonality_flag
    FROM rolling_metrics
)
SELECT * FROM final