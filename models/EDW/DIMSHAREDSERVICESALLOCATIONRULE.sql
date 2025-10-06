{{ config(
    schema="EDW",
    materialized="incremental",
    unique_key="ALLOCATIONRULESPK"
) }}

with source_allocationrule as (

    select
        allocationrulekey as allocationrulespk,
        trim(upper(allocationruledesc)) as allocationruledesc,
        operationordergroup,
        coalesce(fundlist, 'UNSPECIFIED') as fundlist,
        coalesce(departmentlist, 'UNSPECIFIED') as departmentlist,
        coalesce(accountlist, 'UNSPECIFIED') as accountlist,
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

),

transformed as (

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

        -- Derived fields
        case 
            when current_date between allocationruledatefrom and coalesce(allocationruledateto, '2999-12-31') 
                then 1 else 0 
        end as is_active,

        case 
            when allocationtype in ('Payroll', 'Staff') then 'PERSONNEL'
            when allocationtype in ('Property') then 'PROPERTY'
            else 'OTHER'
        end as allocation_category,

        -- Audit metadata
        md5(
            coalesce(allocationrulespk, '') || '|' ||
            coalesce(allocationruledesc, '') || '|' ||
            coalesce(allocationtype, '')
        ) as allocationrule_hash,

        current_timestamp() as w_insertdatetime,
        current_timestamp() as w_updatedatetime
    from source_allocationrule
)

select * from transformed
