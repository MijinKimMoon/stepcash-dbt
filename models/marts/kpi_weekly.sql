-- 주차별 핵심 KPI 6종. grain: week_start × user_scope. 주는 월요일 시작(KST).
--   user_scope = 'all_users'              : 테스트 계정만 제외
--   user_scope = 'exclude_abuse_suspects' : 어뷰징 계정(R4, 2,306개)까지 제외 → 지표 왜곡 비교용
-- 광고 매출은 유저 단위로 나눌 수 없어 두 scope에 같은 값이 들어간다.
--
-- KPI 정의 (분석 M1과 동일)
--   1. new_signups          그 주 가입자 수
--   2. avg_dau              하루에 app_open 또는 step_sync가 1건 이상인 유저 수의 주 평균
--   3. reward_cost_krw      서버 원장의 실제 지급(paid) 캐시 합계 (1캐시 = 1원)
--   4. ad_revenue_krw       광고 네트워크 정산 매출 합계 (USD는 1,380원 환산)
--   5. ad_revenue_to_reward_cost   광고 매출 ÷ 리워드 비용. 1 미만이면 적자
--   6. reward_cost_per_dau  리워드 비용 ÷ 평균 DAU ÷ 7
-- 보조 지표: ad_revenue_per_dau, d7_retention, d30_retention
with weeks as (
    select unnest(generate_series(date '{{ var("analysis_start") }}', date '{{ var("analysis_end") }}', interval 7 day))::date as week_start
),

scopes as (
    select unnest(['all_users', 'exclude_abuse_suspects']) as user_scope
),

scoped_users as (
    select s.user_scope, u.*
    from {{ ref('dim_users') }} u
    cross join scopes s
    where not u.is_test_user
      and (s.user_scope = 'all_users' or not u.is_abuse_suspect)
),

daily_active as (
    select su.user_scope, d.activity_date, d.activity_week as week_start, count(*) as dau
    from {{ ref('fct_user_daily') }} d
    join scoped_users su using (user_id)
    where d.is_active
    group by all
),

activity as (
    select user_scope, week_start, avg(dau) as avg_dau
    from daily_active
    group by all
),

signups as (
    select user_scope, signup_week as week_start, count(*) as new_signups
    from scoped_users
    group by all
),

reward_cost as (
    select su.user_scope, r.claimed_week as week_start, sum(r.net_amount) as reward_cost_krw
    from {{ ref('fct_rewards') }} r
    join scoped_users su using (user_id)
    group by all
),

ad_revenue as (
    select report_week as week_start, sum(revenue_krw) as ad_revenue_krw
    from {{ ref('fct_ad_daily') }}
    group by all
),

retention as (
    -- 가입 주차 코호트의 D7·D30 리텐션. 관측 기간이 끝나 아직 D7/D30이 오지 않은 유저는 분모에서 뺀다(우측 절단).
    select
        su.user_scope,
        su.signup_week as week_start,
        count(*) filter (where su.signup_date + 7  <= date '{{ var("analysis_end") }}') as d7_eligible,
        count(*) filter (where su.signup_date + 7  <= date '{{ var("analysis_end") }}' and d7.user_id is not null)  as d7_retained,
        count(*) filter (where su.signup_date + 30 <= date '{{ var("analysis_end") }}') as d30_eligible,
        count(*) filter (where su.signup_date + 30 <= date '{{ var("analysis_end") }}' and d30.user_id is not null) as d30_retained
    from scoped_users su
    left join {{ ref('fct_user_daily') }} d7  on d7.user_id  = su.user_id and d7.days_since_signup  = 7  and d7.is_active
    left join {{ ref('fct_user_daily') }} d30 on d30.user_id = su.user_id and d30.days_since_signup = 30 and d30.is_active
    group by all
)

select
    w.week_start,
    s.user_scope,
    -- KPI 6종
    coalesce(sg.new_signups, 0)                                   as new_signups,
    round(a.avg_dau, 1)                                           as avg_dau,
    coalesce(rc.reward_cost_krw, 0)                               as reward_cost_krw,
    round(ar.ad_revenue_krw)                                      as ad_revenue_krw,
    round(ar.ad_revenue_krw / nullif(rc.reward_cost_krw, 0), 2)   as ad_revenue_to_reward_cost,
    round(rc.reward_cost_krw / nullif(a.avg_dau, 0) / 7, 1)       as reward_cost_per_dau,
    -- 보조 지표
    round(ar.ad_revenue_krw / nullif(a.avg_dau, 0) / 7, 1)        as ad_revenue_per_dau,
    rt.d7_eligible,
    round(rt.d7_retained::double  / nullif(rt.d7_eligible, 0), 4)  as d7_retention,
    rt.d30_eligible,
    round(rt.d30_retained::double / nullif(rt.d30_eligible, 0), 4) as d30_retention
from weeks w
cross join scopes s
left join signups     sg on sg.week_start = w.week_start and sg.user_scope = s.user_scope
left join activity    a  on a.week_start  = w.week_start and a.user_scope  = s.user_scope
left join reward_cost rc on rc.week_start = w.week_start and rc.user_scope = s.user_scope
left join ad_revenue  ar on ar.week_start = w.week_start
left join retention   rt on rt.week_start = w.week_start and rt.user_scope = s.user_scope
order by s.user_scope, w.week_start
