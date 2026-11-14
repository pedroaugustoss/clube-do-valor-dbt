with transactions as (

    select * from {{ ref('stg_transactions') }}

),

canonical_clients as (

    select
        client_id,
        client_name,
        city,
        state,
        created_at
    from {{ ref('stg_clients') }}
    where is_canonical_record

),

enriched as (

    select
        t.*,
        c.client_name,
        c.city as client_city,
        c.state as client_state,
        c.client_id is not null as has_matching_client,
        coalesce(t.is_valid_for_analytics, false)
            and c.client_id is not null as is_eligible_for_analytics

    from transactions t
    left join canonical_clients c
        on t.client_id = c.client_id

),

duplicate_detection as (

    select
        *,
        count(*) over (
            partition by
                client_id,
                asset_ticker,
                operation,
                quantity,
                unit_price,
                transaction_date
        ) > 1 as is_suspected_duplicate

    from enriched

)

select * from duplicate_detection
