{{ config(
    materialized = "incremental",
    unique_key = ['part_name', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'PRODUCT_DEMAND_FORECAST_BASE'
) }}

WITH monthly_demand AS (
    SELECT
        part_name,
        DATE_TRUNC('month', order_date) AS order_month,
        SUM(quantity) AS total_quantity
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
    GROUP BY part_name, order_month
)
SELECT
    *,
    AVG(total_quantity) OVER (
        PARTITION BY part_name
        ORDER BY order_month
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ) AS rolling_3_month_avg
FROM monthly_demand