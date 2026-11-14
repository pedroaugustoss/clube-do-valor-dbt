{% macro normalize_text(expression) -%}
    upper(nullif(trim(cast({{ expression }} as varchar)), ''))
{%- endmacro %}
