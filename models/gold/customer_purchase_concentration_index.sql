{{ config(
    materialized = "incremental",
    unique_key = ['customer_id', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'CUSTOMER_PURCHASE_CONCENTRATION_INDEX'
) }}

WITH base AS (
    SELECT
        customer_id,
        part_name,
        DATE_TRUNC('month', order_date) AS order_month,
        net_price
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
),

product_spend AS (
    SELECT
        customer_id,
        part_name,
        order_month,
        SUM(net_price) AS product_spend
    FROM base
    GROUP BY 1,2,3
),

ranked AS (
    SELECT
        *,
        SUM(product_spend) OVER (
            PARTITION BY customer_id, order_month
        ) AS total_spend,

        RANK() OVER (
            PARTITION BY customer_id, order_month
            ORDER BY product_spend DESC
        ) AS product_rank
    FROM product_spend
),

final AS (
    SELECT
        customer_id,
        order_month,
        COUNT(DISTINCT part_name)          AS distinct_products,
        MAX(total_spend)                   AS total_spend,
        MAX(CASE WHEN product_rank = 1
                 THEN product_spend / NULLIF(total_spend,1) END) AS top_product_share,
        SUM(POWER(product_spend / NULLIF(total_spend,1), 2)) AS concentration_index,
        CASE
            WHEN SUM(POWER(product_spend / NULLIF(total_spend,1), 2)) >= 0.5 THEN 'HIGH'
            WHEN SUM(POWER(product_spend / NULLIF(total_spend,1), 2)) >= 0.3 THEN 'MEDIUM'
            ELSE 'LOW'
        END AS concentration_band
    FROM ranked
    GROUP BY customer_id, order_month
)
SELECT * FROM final