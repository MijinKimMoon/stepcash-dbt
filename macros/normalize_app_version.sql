{# 'v2.1.0', '2.1', '2.1.0'을 모두 '2.1.0' 형식으로 통일 #}
{% macro normalize_app_version(col) -%}
case
    when regexp_matches(ltrim({{ col }}, 'v'), '^\d+\.\d+$') then ltrim({{ col }}, 'v') || '.0'
    else ltrim({{ col }}, 'v')
end
{%- endmacro %}
