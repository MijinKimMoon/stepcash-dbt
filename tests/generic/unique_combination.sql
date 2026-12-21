{# 여러 컬럼 조합이 유일한지 확인 (dbt_utils.unique_combination_of_columns와 같은 역할) #}
{% test unique_combination(model, columns) %}
select {{ columns | join(', ') }}, count(*) as n
from {{ model }}
group by {{ columns | join(', ') }}
having count(*) > 1
{% endtest %}
