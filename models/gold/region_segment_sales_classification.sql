{{ config(
    materialized = "incremental",
    unique_key = ['region_name', 'customer_segment', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'REGION_SEGMENT_SALES_CLASSIFICATION'
) }}


WITH base_region_sales AS (
    SELECT
        region_name,
        customer_segment,
        DATE_TRUNC('month', order_date) AS order_month,
        net_price,
        quantity
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
),

monthly_region_segment AS (
    SELECT
        region_name,
        customer_segment,
        order_month,
        SUM(net_price) AS total_revenue,
        SUM(quantity)  AS total_quantity
    FROM base_region_sales
    GROUP BY
        region_name, customer_segment, order_month
),

percentile_buckets AS (
    SELECT
        *,
        NTILE(4) OVER (
            PARTITION BY order_month
            ORDER BY total_revenue DESC
        ) AS revenue_quartile
    FROM monthly_region_segment
),

classified_high AS (
    SELECT
        region_name,
        customer_segment,
        order_month,
        total_revenue,
        total_quantity,
        'TOP_REVENUE_QUARTILE' AS sales_category
    FROM percentile_buckets
    WHERE revenue_quartile = 1
),

classified_mid AS (
    SELECT
        region_name,
        customer_segment,
        order_month,
        total_revenue,
        total_quantity,
        'MID_REVENUE' AS sales_category
    FROM percentile_buckets
    WHERE revenue_quartile IN (2, 3)
),

classified_low AS (
    SELECT
        region_name,
        customer_segment,
        order_month,
        total_revenue,
        total_quantity,
        'LOW_REVENUE' AS sales_category
    FROM percentile_buckets
    WHERE revenue_quartile = 4
)
SELECT * FROM classified_high
UNION ALL
SELECT * FROM classified_mid
UNION ALL
SELECT * FROM classified_low