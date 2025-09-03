{{ 
    config(
        materialized="incremental",
        unique_key=["ALLOCATIONRULEKEY"],
    ) 
}}

with
    sharecalculation as (
        select
            perioddate,
            propertymanagementservices_amount,
            legaltotal_amount,
            cast(
                case
                    when propertymanagementservices_amount / legaltotal_amount > 1
                    then 1.0
                    else propertymanagementservices_amount / legaltotal_amount
                end as decimal(7, 6)
            ) as propertymanagementservices,
            cast(
                1 - (
                    case
                        when propertymanagementservices_amount / legaltotal_amount > 1
                        then 1.0
                        else propertymanagementservices_amount / legaltotal_amount
                    end
                ) as decimal(7, 6)
            ) as corporateservices
        from (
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
            from {{ source("finance", "generalledgersummary") }}
            where 
                deptcd = 'Legal'
                and scenariocd = 'Actuals'
                and perioddate >= date_trunc(
                    'MONTH', add_months(current_date, -6) -- replace macro for now
                )
                and perioddate >= '2023-01-01'
                and left(accountcd, 1) = '6'
                and upper(bookname) != 'CASH'
            group by perioddate
        )
    ),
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
            'Fixed' allocationtype,
            0.0 as personnelandotherservices,
            propertymanagementservices,
            corporateservices,
            0.0 as corporateservicesseverance,
            0.0 as corporateservicesipo,
            dateadd(day, 1, last_day(dateadd(month, -1, perioddate))) as allocationruledatefrom,
            last_day(perioddate) as allocationruledateto,
            'N' as payrollbasis
        from sharecalculation
    ),
    allocationrule_upsert as (
        select
            a.allocationrulekey,
            l.*
        from legalallocation l
        left join {{ this }} a
            on l.allocationruledesc = a.allocationruledesc
            and l.allocationruledatefrom = a.allocationruledatefrom
            and l.allocationruledateto = a.allocationruledateto
    ),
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

    union

    select
        row_number() over (
            partition by allocationruledesc order by allocationruledatefrom
        )
        + (select coalesce(max(allocationrulekey), 0) from PROD_TZ.EDW_STAGING.allocationrule) as allocationrulekey,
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
select *
from allocationrule_existingrecords
union
select *
from allocationrule_newrecords
