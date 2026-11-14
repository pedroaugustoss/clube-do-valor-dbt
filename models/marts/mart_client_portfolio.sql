with signed_transactions as (

    select
        client_id,
        client_name,
        asset_ticker,
        transaction_date,
        case
            when operation = 'BUY' then quantity
            when operation = 'SELL' then -quantity
            else 0
        end as signed_quantity,
        case
            when operation = 'BUY' then quantity * unit_price
            when operation = 'SELL' then -1 * quantity * unit_price
            else 0
        end as signed_cash_flow

    from {{ ref('fact_transactions') }}

),

portfolio as (

    select
        client_id,
        client_name,
        asset_ticker,
        sum(signed_quantity) as net_quantity,
        sum(signed_cash_flow) as net_invested_amount,
        min(transaction_date) as first_transaction_date,
        max(transaction_date) as last_transaction_date,
        count(*) as transaction_count

    from signed_transactions
    group by
        client_id,
        client_name,
        asset_ticker

)

select
    *,
    net_quantity < 0 as has_negative_position

from portfolio
