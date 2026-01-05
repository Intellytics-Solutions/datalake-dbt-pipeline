{{ config(
    materialized = "incremental",
    unique_key = ['order_id', 'line_number'],
    database = 'SILVER_DB',
    schema = 'SILVER_SCHEMA',
    alias = 'SALES_SUMMARY'
) }}


WITH sales_summary_data AS (

    SELECT 
        o.O_ORDERKEY            AS order_id,
        o.O_ORDERDATE           AS order_date,
        o.O_ORDERSTATUS         AS order_status,
        o.O_TOTALPRICE          AS order_total,

        c.C_CUSTKEY             AS customer_id,
        c.C_NAME                AS customer_name,
        c.C_NATIONKEY           AS customer_nation_id,
        c.C_MKTSEGMENT          AS customer_segment,

        l.L_LINENUMBER          AS line_number,
        l.L_QUANTITY            AS quantity,
        l.L_EXTENDEDPRICE       AS extended_price,
        l.L_DISCOUNT            AS discount,
        (l.L_EXTENDEDPRICE * (1 - l.L_DISCOUNT)) AS discounted_price,
        l.L_TAX                 AS tax,
        (l.L_EXTENDEDPRICE * (1 - l.L_DISCOUNT) * (1 + l.L_TAX)) AS net_price,

        p.P_NAME                AS part_name,
        p.P_BRAND               AS part_brand,
        p.P_TYPE                AS part_type,
        p.P_SIZE                AS part_size,

        s.S_NAME                AS supplier_name,
        n.N_NAME                AS nation_name,
        r.R_NAME                AS region_name

    FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS o
    JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.CUSTOMER c
        ON o.O_CUSTKEY = c.C_CUSTKEY
    JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM l
        ON o.O_ORDERKEY = l.L_ORDERKEY
    JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PART p
        ON l.L_PARTKEY = p.P_PARTKEY
    JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.SUPPLIER s
        ON l.L_SUPPKEY = s.S_SUPPKEY
    JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.NATION n
        ON c.C_NATIONKEY = n.N_NATIONKEY
    JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.REGION r
        ON n.N_REGIONKEY = r.R_REGIONKEY

)
SELECT *
FROM sales_summary_data
