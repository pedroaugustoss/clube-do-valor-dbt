{{ config(severity='warn', store_failures=true) }}

select
    client_id,
    client_name,
    city,
    state,
    created_at,
    client_id_record_count

from {{ ref('stg_clients') }}
where has_duplicate_client_id
