with source as (

    select * from {{ ref('clients') }}

),

typed as (

    select
        nullif(trim(cast(client_id as varchar)), '') as client_id,
        nullif(trim(cast(name as varchar)), '') as client_name,
        nullif(trim(cast(city as varchar)), '') as city,
        {{ normalize_text('state') }} as state,
        try_cast(created_at as date) as created_at

    from source

),

ranked as (

    select
        *,
        count(*) over (partition by client_id) as client_id_record_count,
        row_number() over (
            partition by client_id
            order by
                case when city is not null then 0 else 1 end,
                created_at asc nulls last,
                client_name asc nulls last,
                state asc nulls last
        ) as client_record_rank

    from typed

)

select
    *,
    client_record_rank = 1 as is_canonical_record,
    client_id_record_count > 1 as has_duplicate_client_id,
    client_id is not null
        and client_name is not null
        and state is not null
        and created_at is not null as has_valid_required_fields,
    city is not null as has_city

from ranked
