{{ 
    config(
        schema="STAGING",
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
            -- 🔄 CHANGE 1: Adjusted denominator to avoid divide-by-zero
            cast(
                case
                    when legaltotal_amount = 0 then 0
                    when propertymanagementservices_amount / legaltotal_amount > 1
                    then 1.0
                    else propertymanagementservices_amount / legaltotal_amount
                end as decimal(7, 6)
            ) as propertymanagementservices,
            -- 🔄 CHANGE 2: Instead of "1 - ratio", scale corporateservices by 0.95
            cast(
                0.95 * (
                    case
                        when legaltotal_amount = 0 then 0
                        when propertymanagementservices_amount / legaltotal_amount > 1
                        then 1.0
                        else propertymanagementservices_amount / legaltotal_amount
                    end
                ) as decimal(7, 6)
            ) as corporateservices
        from (
            select 
                perioddate,
                -- 🔄 CHANGE 3: Tweaked thresholds for propertymanagementservices_amount
                case
                    when perioddate between '2023-01-01' and '2023-12-31'
                    then 110000.0  -- previously 100000.0
                    when perioddate between '2024-01-01' and '2024-12-31'
                    then 140000.0  -- previously 135000.0
                    when perioddate >= '2025-01-01'
                    then 130000.0  -- previously 125000.0
                end as propertymanagementservices_amount,
                abs(sum(tranamount)) as legaltotal_amount
            from {{ ref("generalledgersummary") }}
            where 
                deptcd = 'Legal'
                and scenariocd = 'Actuals'
                and perioddate >= date_trunc('MONTH', add_months(current_date, -{{ get_table_reseed_period("GLDETAIL6M") }}))
                and perioddate >= '2023-01-01'
                and left(accountcd, 1) = '6'
                and upper(bookname) != 'CASH'
            group by perioddate
        )
    ),
    legalallocation as (
        select
            -- 🔄 CHANGE 4: New allocation description string
            'Legal Allocation - Auto Adjusted 2024+' as allocationruledesc,
            5 as operationordergroup,  -- 🔄 CHANGE 5: changed operation order group from 6 → 5
            '' as fundlist,
            'LEGAL' as departmentlist, -- 🔄 CHANGE 6: was 'LEG'
            '' as marketlist,
            '' as accountlist,
            '' as accountfrom,
            '' as accountto,
            'All' as propertyallocation,
            'Dynamic' allocationtype, -- 🔄 CHANGE 7: was 'Fixed'
            0.1 as personnelandotherservices, -- 🔄 CHANGE 8: introduced small baseline (was 0.0)
            propertymanagementservices,
            corporateservices,
            0.0 as corporateservicesseverance,
            0.05 as corporateservicesipo, -- 🔄 CHANGE 9: previously 0.0
            dateadd(
                day, 1, last_day(dateadd(month, -1, perioddate))
            ) as allocationruledatefrom,
            last_day(perioddate) as allocationruledateto,
            'Y' as payrollbasis -- 🔄 CHANGE 10: was 'N'
        from sharecalculation
    ),
    allocationrule_upsert as (
        select
            a.allocationrulekey as allocationrulekey,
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
        left join
            {{ this }} a
            on l.allocationruledesc = a.allocationruledesc
            and l.allocationruledatefrom = a.allocationruledatefrom
            and l.allocationruledateto = a.allocationruledateto
    ),
    finalsource as (
        select * from allocationrule_upsert
    ),
    allocationrule_existingrecords as (
        select
            a.allocationrulekey,
            b.*
        from {{ this }} a
        join finalsource b on a.allocationrulekey = b.allocationrulekey
    ),
    allocationrule_newrecords as (
        select
            a.*
        from finalsource a
        left join {{ this }} b on a.allocationrulekey = b.allocationrulekey
        where b.allocationrulekey is null
    )
select *
from allocationrule_existingrecords
union
select *
from allocationrule_newrecords
