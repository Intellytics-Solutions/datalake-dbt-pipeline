{{ config(
    materialized="incremental",
    unique_key="ALLOCATIONRULEKEY"
) }}

with source_data as (

    select
        perioddate,
        deptcd,
        scenariocd,
        accountcd,
        bookname,
        tranamount
    from {{ source("finance", "generalledgersummary") }}
    where scenariocd = 'Actuals'

),

-- Step 1: Simple aggregation by month and department
agg as (
    select
        date_trunc('month', perioddate) as period_month,
        coalesce(deptcd, 'Unknown') as departmentlist,
        abs(sum(tranamount)) as total_amount
    from source_data
    group by 1, 2
),

-- Step 2: Build allocation rules from the aggregation
allocationrules as (
    select
        -- incremental key
        row_number() over (order by period_month, departmentlist) 
        + coalesce((select max(allocationrulekey) from {{ this }}), 0) 
        as allocationrulekey,

        -- description and identifiers
        concat('Auto Allocation - ', departmentlist) as allocationruledesc,
        1 as operationordergroup,
        '' as fundlist,
        departmentlist,
        '' as marketlist,
        '' as accountlist,
        '' as accountfrom,
        '' as accountto,
        'All' as propertyallocation,
        'Fixed' as allocationtype,

        -- simple proportional split: 70/30 as an example
        0.7 as personnelandotherservices,
        0.3 as propertymanagementservices,
        0.0 as corporateservices,
        0.0 as corporateservicesseverance,
        0.0 as corporateservicesipo,

        -- date ranges based on the period
        dateadd(day, 1, last_day(dateadd(month, -1, period_month))) as allocationruledatefrom,
        last_day(period_month) as allocationruledateto,

        'N' as payrollbasis
    from agg
)

select *
from allocationrules
