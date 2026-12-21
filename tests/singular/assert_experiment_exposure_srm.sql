-- [실험] 노출 로그 기준 control:treatment가 50:50에서 크게 벗어나면(SRM) 실험 결과를 그대로 믿을 수 없다.
-- 카이제곱 통계량 > 10.83 (p < 0.001)이면 경고. 테스트 계정은 제외.
{{ config(severity = 'warn') }}
with exposed as (
    select e.variant, count(distinct e.user_id) as n
    from {{ ref('stg_events') }} e
    join {{ ref('dim_users') }} u using (user_id)
    where e.event_name = 'experiment_exposure'
      and e.experiment_id = 'onboarding_first_goal_v1'
      and not u.is_test_user
    group by all
),
total as (
    select sum(n) as total from exposed
)
select
    t.total,
    sum(power(e.n - t.total / 2.0, 2) / (t.total / 2.0)) as chi2
from exposed e
cross join total t
group by t.total
having sum(power(e.n - t.total / 2.0, 2) / (t.total / 2.0)) > 10.83
