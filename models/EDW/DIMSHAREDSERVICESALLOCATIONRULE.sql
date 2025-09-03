{{ config(
    schema="EDW",
    materialized="incremental",
    unique_key="ALLOCATIONRULESPK"
) }}

with source_allocationrule as (

    select
        allocationrulekey as allocationrulespk,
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
        payrollbasis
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
