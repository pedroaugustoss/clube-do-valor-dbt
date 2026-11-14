{{ config(severity='warn', store_failures=true) }}

select
    transaction_id,
    client_id,
    asset_ticker,
    operation,
    quantity,
    unit_price,
    transaction_date

from {{ ref('int_transactions') }}
where is_suspected_duplicate
