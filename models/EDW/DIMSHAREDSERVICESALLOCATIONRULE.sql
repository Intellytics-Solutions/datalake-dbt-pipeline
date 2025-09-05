{{ config(
    schema="EDW",
    materialized="incremental",
    unique_key="ALLOCATIONRULESPK"
) }}

with source_allocationrule as (

    select
        allocationrulekey as allocationrulespk,
        case 
            when allocationrulekey = 1 then allocationruledesc || '_UPDATED'
            else allocationruledesc
        end as allocationruledesc,

        operationordergroup,
        fundlist,
        departmentlist,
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
        case 
            when allocationrulekey = 1 then 'NEW_PAYROLL_BASIS'
            else payrollbasis
        end as payrollbasis

    from {{ ref('allocationrule') }}

)

select
    allocationrulespk,
    allocationruledesc,
    operationordergroup,
    fundlist,
    departmentlist,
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
    payrollbasis,
    current_timestamp() as w_insertdatetime,
    current_timestamp() as w_updatedatetime
from source_allocationrule
