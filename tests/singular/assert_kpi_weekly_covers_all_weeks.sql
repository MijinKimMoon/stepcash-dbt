-- [완전성] 분석 기간 13주 × user_scope 2개 = 26행이 모두 있어야 한다.
select count(*) as n
from {{ ref('kpi_weekly') }}
having count(*) <> 26
