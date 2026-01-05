{{ config(
    materialized = "incremental",
    unique_key = ['customer_id', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'CUSTOMER_BEHAVIOR_MONTHLY'
) }}


WITH base_orders AS (
    SELECT
        customer_id,
        customer_name,
        customer_segment,
        nation_name,
        region_name,
        order_id,
        order_date,
        DATE_TRUNC('month', order_date) AS order_month,
        net_price,
        discount
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
),

dedup_orders AS (
    SELECT *
    FROM (
        SELECT
            *,
            ROW_NUMBER() OVER (
                PARTITION BY customer_id, order_id
                ORDER BY order_date DESC
            ) AS rn
        FROM base_orders
    )
    WHERE rn = 1
),

customer_monthly_metrics AS (
    SELECT
        customer_id,
        customer_name,
        customer_segment,
        nation_name,
        region_name,
        order_month,
        COUNT(order_id)           AS orders_in_month,
        SUM(net_price)            AS monthly_spend,
        AVG(discount)             AS avg_discount
    FROM dedup_orders
    GROUP BY
        customer_id, customer_name, customer_segment,
        nation_name, region_name, order_month
),

customer_trends AS (
    SELECT
        *,
        LAG(monthly_spend) OVER (
            PARTITION BY customer_id
            ORDER BY order_month
        ) AS prev_month_spend
    FROM customer_monthly_metrics
),

normalized_spend AS (
    SELECT
        *,
        (monthly_spend - COALESCE(prev_month_spend, 0)) AS spend_delta
    FROM customer_trends
),

ranked_customers AS (
    SELECT
        *,
        DENSE_RANK() OVER (
            PARTITION BY region_name, order_month
            ORDER BY monthly_spend DESC
        ) AS spend_rank
    FROM normalized_spend
),

final_classification AS (
    SELECT
        customer_id,
        customer_name,
        customer_segment,
        nation_name,
        region_name,
        order_month,
        orders_in_month,
        monthly_spend,
        avg_discount,
        spend_rank,
        CASE
            WHEN monthly_spend >= 100000 AND spend_delta > 0 THEN 'GROWING_HIGH_VALUE'
            WHEN monthly_spend >= 100000 THEN 'STABLE_HIGH_VALUE'
            WHEN monthly_spend >= 50000  THEN 'MID_VALUE'
            ELSE 'LOW_VALUE'
        END AS customer_value_band
    FROM ranked_customers
)
SELECT * FROM final_classification