{{ config(
    materialized = "incremental",
    unique_key = ['part_name', 'supplier_name', 'region_name', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'PART_SUPPLIER_PERFORMANCE'
) }}

WITH base_sales AS (
    SELECT
        part_name,
        part_brand,
        part_type,
        supplier_name,
        region_name,
        order_id,
        DATE_TRUNC('month', order_date) AS order_month,
        quantity,
        net_price
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
),

order_level_sales AS (
    SELECT
        part_name,
        part_brand,
        part_type,
        supplier_name,
        region_name,
        order_month,
        order_id,
        SUM(quantity)   AS order_quantity,
        SUM(net_price) AS order_revenue
    FROM base_sales
    GROUP BY
        part_name, part_brand, part_type,
        supplier_name, region_name,
        order_month, order_id
),

monthly_aggregation AS (
    SELECT
        part_name,
        part_brand,
        part_type,
        supplier_name,
        region_name,
        order_month,
        SUM(order_quantity) AS total_quantity,
        SUM(order_revenue)  AS total_revenue
    FROM order_level_sales
    GROUP BY
        part_name, part_brand, part_type,
        supplier_name, region_name, order_month
),

revenue_trends AS (
    SELECT
        *,
        LAG(total_revenue) OVER (
            PARTITION BY part_name, supplier_name, region_name
            ORDER BY order_month
        ) AS prev_month_revenue
    FROM monthly_aggregation
),

growth_flags AS (
    SELECT
        *,
        CASE
            WHEN total_revenue > COALESCE(prev_month_revenue, 0)
                THEN 'POSITIVE'
            ELSE 'NEGATIVE'
        END AS growth_flag
    FROM revenue_trends
),

region_avg_revenue AS (
    SELECT
        region_name,
        order_month,
        AVG(total_revenue) AS region_avg_revenue
    FROM monthly_aggregation
    GROUP BY region_name, order_month
),

benchmarking AS (
    SELECT
        g.part_name,
        g.part_brand,
        g.part_type,
        g.supplier_name,
        g.region_name,
        g.order_month,
        g.total_quantity,
        g.total_revenue,
        g.prev_month_revenue,
        (g.total_revenue - COALESCE(g.prev_month_revenue, 0)) AS revenue_growth,
        r.region_avg_revenue
    FROM growth_flags g
    JOIN region_avg_revenue r
        ON g.region_name = r.region_name
       AND g.order_month = r.order_month
)
SELECT
    part_name,
    part_brand,
    part_type,
    supplier_name,
    region_name,
    order_month,
    total_quantity,
    total_revenue,
    prev_month_revenue,
    revenue_growth
FROM benchmarking