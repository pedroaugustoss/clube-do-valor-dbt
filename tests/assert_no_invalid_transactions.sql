{{ config(severity='warn', store_failures=true) }}

select
    transaction_id,
    client_id,
    asset_ticker,
    operation,
    quantity,
    unit_price,
    transaction_date,
    is_valid_for_analytics

from {{ ref('stg_transactions') }}
where not is_valid_for_analytics
