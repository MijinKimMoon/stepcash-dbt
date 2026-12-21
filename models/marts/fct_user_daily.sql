-- 유저 일별 활동 Fact. grain: user_id × activity_date(KST). 분석 기간 안의 날짜만.
select
    a.user_id,
    a.activity_date,
    date_trunc('week', a.activity_date)::date   as activity_week,
    a.is_active,
    a.app_open_count,
    a.step_sync_count,
    a.daily_steps,
    a.activity_date - u.signup_date             as days_since_signup
from {{ ref('int_user_daily_activity') }} a
join {{ ref('dim_users') }} u using (user_id)          -- 가입 기록이 없는 유저의 이벤트는 제외
where a.activity_date between date '{{ var("analysis_start") }}' and date '{{ var("analysis_end") }}'
