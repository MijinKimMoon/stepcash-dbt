-- [재현성] 파이프라인이 분석 보고서(M1·M3)의 핵심 수치를 그대로 재현하는지 확인한다.
-- 정제 규칙이나 KPI 정의를 바꿨을 때 보고서 숫자와 어긋나면 바로 알 수 있다.
with expected as (
    select * from (values
        (date '2026-08-03', 'all_users',              'ad_revenue_to_reward_cost', 1.49, 0.01),
        (date '2026-08-24', 'all_users',              'ad_revenue_to_reward_cost', 0.69, 0.01),
        (date '2026-08-24', 'exclude_abuse_suspects', 'ad_revenue_to_reward_cost', 1.28, 0.01),
        (date '2026-08-24', 'exclude_abuse_suspects', 'reward_cost_per_dau',       50.2, 0.5)
    ) as t(week_start, user_scope, metric, expected_value, tolerance)
),

actual as (
    unpivot (
        select week_start, user_scope, ad_revenue_to_reward_cost, reward_cost_per_dau
        from {{ ref('kpi_weekly') }}
    )
    on ad_revenue_to_reward_cost, reward_cost_per_dau
    into name metric value actual_value
)

select e.*, a.actual_value
from expected e
left join actual a using (week_start, user_scope, metric)
where a.actual_value is null
   or abs(a.actual_value - e.expected_value) > e.tolerance
