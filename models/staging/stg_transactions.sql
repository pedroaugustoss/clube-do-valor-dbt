with source as (

    select * from {{ ref('transactions') }}

),

typed as (

    select
        nullif(trim(cast(transaction_id as varchar)), '') as transaction_id,
        nullif(trim(cast(client_id as varchar)), '') as client_id,
        {{ normalize_text('asset_ticker') }} as asset_ticker,
        {{ normalize_text('operation') }} as operation,
        try_cast(quantity as decimal(18, 4)) as quantity,
        try_cast(unit_price as decimal(18, 4)) as unit_price,
        try_cast(transaction_date as date) as transaction_date

    from source

),

quality_flags as (

    select
        *,
        transaction_id is not null as is_valid_transaction_id,
        client_id is not null as has_client_id,
        asset_ticker is not null as has_asset_ticker,
        operation in ('BUY', 'SELL') as has_valid_operation,
        quantity is not null and quantity > 0 as has_valid_quantity,
        unit_price is not null and unit_price > 0 as has_valid_unit_price,
        transaction_date is not null as has_valid_transaction_date

    from typed

)

select
    *,
    (
        is_valid_transaction_id
        and has_client_id
        and has_asset_ticker
        and has_valid_operation
        and has_valid_quantity
        and has_valid_unit_price
        and has_valid_transaction_date
    ) as is_valid_for_analytics

from quality_flags
