{{ config(
    materialized = "incremental",
    unique_key = ['part_name', 'order_month'],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'PRODUCT_PRICE_ELASTICITY_APPROX'
) }}

WITH base AS (
    SELECT
        part_name,
        DATE_TRUNC('month', order_date) AS order_month,
        quantity,
        net_price / NULLIF(quantity, 0) AS unit_price
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
),

monthly AS (
    SELECT
        part_name,
        order_month,
        AVG(unit_price)  AS avg_unit_price,
        SUM(quantity)    AS total_quantity
    FROM base
    GROUP BY 1,2
),

lagged AS (
    SELECT
        *,
        LAG(avg_unit_price)  OVER (PARTITION BY part_name ORDER BY order_month) AS prev_price,
        LAG(total_quantity) OVER (PARTITION BY part_name ORDER BY order_month) AS prev_qty
    FROM monthly
),

deltas AS (
    SELECT
        *,
        (avg_unit_price - prev_price) / NULLIF(prev_price, 0) AS price_delta_pct,
        (total_quantity - prev_qty) / NULLIF(prev_qty, 0)     AS demand_delta_pct
    FROM lagged
),

final AS (
    SELECT
        *,
        demand_delta_pct / NULLIF(price_delta_pct, 0) AS elasticity_score,
        CASE
            WHEN ABS(demand_delta_pct / NULLIF(price_delta_pct, 0)) >= 2 THEN 'HIGHLY_ELASTIC'
            WHEN ABS(demand_delta_pct / NULLIF(price_delta_pct, 0)) >= 1 THEN 'MODERATE'
            ELSE 'INELASTIC'
        END AS elasticity_band
    FROM deltas
)
SELECT * FROM final