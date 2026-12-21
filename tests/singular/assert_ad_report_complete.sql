-- [완전성] 매일 지면 × 네트워크 7개 조합의 리포트가 모두 있어야 한다.
-- 빠진 날이 있으면 그날 광고 매출이 과소 집계된다.
{{ config(severity = 'warn') }}
with expected as (
    select d.report_date, c.placement, c.network
    from (select distinct report_date from {{ ref('fct_ad_daily') }}) d
    cross join (select distinct placement, network from {{ ref('fct_ad_daily') }}) c
)
select e.*
from expected e
left join {{ ref('fct_ad_daily') }} f using (report_date, placement, network)
where f.report_date is null
