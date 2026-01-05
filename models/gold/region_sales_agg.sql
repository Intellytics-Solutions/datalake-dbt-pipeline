{{ config(
    materialized = "incremental",
    unique_key = [
        'region_name',
        'nation_name',
        'customer_segment',
        'order_month'
    ],
    database = 'GOLD_DB',
    schema = 'GOLD_SCHEMA',
    alias = 'REGION_SALES_AGG'
) }}


WITH region_sales_agg_data AS (
    SELECT 
    region_name,
    nation_name,
    customer_segment,
    DATE_TRUNC('month', order_date) AS order_month,
    
    COUNT(DISTINCT order_id)        AS total_orders,
    COUNT(DISTINCT customer_id)     AS unique_customers,
    SUM(quantity)                   AS total_quantity,
    SUM(order_total)                AS gross_order_value,
    SUM(discounted_price)           AS discounted_value,
    SUM(net_price)                  AS net_revenue,
    AVG(discount)                   AS avg_discount,
    AVG(tax)                        AS avg_tax
    FROM SILVER_DB.SILVER_SCHEMA.SALES_SUMMARY
    GROUP BY 
    region_name,
    nation_name,
    customer_segment,
    DATE_TRUNC('month', order_date)
)
SELECT *
FROM region_sales_agg_data