{{
    config(
        materialized='incremental',
        unique_key='transaction_id',
        incremental_strategy='delete+insert',
        on_schema_change='sync_all_columns'
    )
}}

with eligible_transactions as (

    select
        transaction_id,
        client_id,
        client_name,
        client_city,
        client_state,
        asset_ticker,
        operation,
        quantity,
        unit_price,
        transaction_date,
        quantity * unit_price as gross_amount,
        is_suspected_duplicate

    from {{ ref('int_transactions') }}
    where is_eligible_for_analytics

    {% if is_incremental() %}
        -- Reprocessa uma janela móvel para absorver chegadas atrasadas
        -- e atualizações recentes. A chave única evita duplicação no destino.
        and transaction_date >= (
            select coalesce(
                max(transaction_date),
                date '1900-01-01'
            ) - interval '7 days'
            from {{ this }}
        )
    {% endif %}

)

select * from eligible_transactions
