{{ config(
    materialized="incremental",
    unique_key="ALLOCATIONRULEKEY"
) }}

with

-- Step 1: Raw source (filtered minimally for debugging)
source_data as (
    select 
        perioddate,
        deptcd,
        scenariocd,
        accountcd,
        bookname,
        tranamount
    from {{ source("finance", "generalledgersummary") }}
    where scenariocd = 'Actuals'
      -- ⚠️ check if you actually have deptcd = 'Legal' rows
      and deptcd = 'Legal'
      -- ⚠️ confirm you really need accountcd starting with 6
      and left(accountcd, 1) = '6'
      -- ⚠️ confirm you have 2023+ data, your sample was all pre-2021
      and perioddate >= '2023-01-01'
      and upper(bookname) != 'CASH'
      and perioddate >= date_trunc('MONTH', add_months(current_date, -6))
),

-- Step 2: Aggregate and add hard-coded service allocation amounts
sharecalculation as (
    select
        perioddate,
        case
            when perioddate between '2023-01-01' and '2023-12-31'
                then 100000.0
            when perioddate between '2024-01-01' and '2024-12-31'
                then 135000.0
            when perioddate >= '2025-01-01'
                then 125000.0
        end as propertymanagementservices_amount,
        abs(sum(tranamount)) as legaltotal_amount
    from source_data
    group by perioddate
),

-- Step 3: Calculate allocation percentages
allocation_shares as (
    select
        perioddate,
        propertymanagementservices_amount,
        legaltotal_amount,
        cast(
            case
                when propertymanagementservices_amount / nullif(legaltotal_amount, 0) > 1
                then 1.0
                else propertymanagementservices_amount / nullif(legaltotal_amount, 0)
            end as decimal(7, 6)
        ) as propertymanagementservices,
        cast(
            1 - (
                case
                    when propertymanagementservices_amount / nullif(legaltotal_amount, 0) > 1
                    then 1.0
                    else propertymanagementservices_amount / nullif(legaltotal_amount, 0)
                end
            ) as decimal(7, 6)
        ) as corporateservices
    from sharecalculation
),

-- Step 4: Build allocation rule rows
legalallocation as (
    select
        'Legal Allocation - Dynamically Calculated' as allocationruledesc,
        6 as operationordergroup,
        '' as fundlist,
        'LEG' as departmentlist,
        '' as marketlist,
        '' as accountlist,
        '' as accountfrom,
        '' as accountto,
        'All' as propertyallocation,
        'Fixed' as allocationtype,
        0.0 as personnelandotherservices,
        propertymanagementservices,
        corporateservices,
        0.0 as corporateservicesseverance,
        0.0 as corporateservicesipo,
        dateadd(day, 1, last_day(dateadd(month, -1, perioddate))) as allocationruledatefrom,
        last_day(perioddate) as allocationruledateto,
        'N' as payrollbasis
    from allocation_shares
),

-- Step 5: Lookup existing allocationrule rows
allocationrule_upsert as (
    select
        a.allocationrulekey,
        l.allocationruledesc,
        l.operationordergroup,
        l.fundlist,
        l.departmentlist,
        l.marketlist,
        l.accountlist,
        l.accountfrom,
        l.accountto,
        l.propertyallocation,
        l.allocationtype,
        l.personnelandotherservices,
        l.propertymanagementservices,
        l.corporateservices,
        l.corporateservicesseverance,
        l.corporateservicesipo,
        l.allocationruledatefrom,
        l.allocationruledateto,
        l.payrollbasis
    from legalallocation l
    left join {{ this }} a
        on l.allocationruledesc = a.allocationruledesc
       and l.allocationruledatefrom = a.allocationruledatefrom
       and l.allocationruledateto = a.allocationruledateto
),

-- Step 6: Final source with existing + new records
finalsource as (
    select
        allocationrulekey,
        allocationruledesc,
        operationordergroup,
        fundlist,
        departmentlist,
        marketlist,
        accountlist,
        accountfrom,
        accountto,
        propertyallocation,
        allocationtype,
        personnelandotherservices,
        propertymanagementservices,
        corporateservices,
        corporateservicesseverance,
        corporateservicesipo,
        allocationruledatefrom,
        allocationruledateto,
        payrollbasis
    from allocationrule_upsert
    where allocationrulekey is not null

    union all

    select
        row_number() over (
            partition by allocationruledesc order by allocationruledatefrom
        ) + coalesce((select max(allocationrulekey) from {{ this }}), 0) as allocationrulekey,
        allocationruledesc,
        operationordergroup,
        fundlist,
        departmentlist,
        marketlist,
        accountlist,
        accountfrom,
        accountto,
        propertyallocation,
        allocationtype,
        personnelandotherservices,
        propertymanagementservices,
        corporateservices,
        corporateservicesseverance,
        corporateservicesipo,
        allocationruledatefrom,
        allocationruledateto,
        payrollbasis
    from allocationrule_upsert
    where allocationrulekey is null
),

-- Step 7: Split into existing vs new
allocationrule_existingrecords as (
    select b.*
    from {{ this }} a
    join finalsource b on a.allocationrulekey = b.allocationrulekey
),

allocationrule_newrecords as (
    select a.*
    from finalsource a
    left join {{ this }} b on a.allocationrulekey = b.allocationrulekey
    where b.allocationrulekey is null
)

-- Step 8: Union back together
select *
from allocationrule_existingrecords
union all
select *
from allocationrule_newrecords
;
