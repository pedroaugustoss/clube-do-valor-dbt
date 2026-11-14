-- Visão filtrada para consumidores que precisam somente de transações
-- tecnicamente elegíveis. O modelo stg_transactions continua preservando
-- todas as linhas e seus indicadores para auditoria.
select *
from {{ ref('stg_transactions') }}
where is_valid_for_analytics
