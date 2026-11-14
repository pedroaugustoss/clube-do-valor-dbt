select
    client_id,
    client_name,
    city,
    state,
    created_at,
    has_city,
    has_duplicate_client_id

from {{ ref('stg_clients') }}
where is_canonical_record
  and has_valid_required_fields
