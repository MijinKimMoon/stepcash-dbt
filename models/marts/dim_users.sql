-- 유저 Dimension. 가입 속성 + 코호트 + 어뷰징 판정 + 실험 배정을 한곳에 모은다.
with users as (select * from {{ ref('stg_users') }}),
flags as (select * from {{ ref('int_user_flags') }}),
exp as (
    select * from {{ ref('stg_experiment_assignments') }}
    where experiment_id = 'onboarding_first_goal_v1'
)

select
    u.user_id,
    u.signup_at_kst,
    cast(u.signup_at_kst as date)                            as signup_date,
    date_trunc('week', u.signup_at_kst)::date                as signup_week,     -- 월요일 시작
    u.channel,
    u.os,
    u.device_id,
    u.birth_year,
    case
        when u.birth_year is null then 'unknown'
        when {{ var('reference_year') }} - u.birth_year < 20 then '10s'
        when {{ var('reference_year') }} - u.birth_year < 30 then '20s'
        when {{ var('reference_year') }} - u.birth_year < 40 then '30s'
        when {{ var('reference_year') }} - u.birth_year < 50 then '40s'
        when {{ var('reference_year') }} - u.birth_year < 60 then '50s'
        else '60s+'
    end                                                      as age_band,
    coalesce(u.gender, 'unknown')                            as gender,
    u.is_test_user,
    f.accounts_on_device,
    f.avg_daily_syncs,
    f.avg_sync_minute_sd,
    f.is_shared_device,
    f.is_frequent_sync,
    f.is_r4_flagged,
    f.has_reversed_reward,
    f.is_abuse_suspect,
    e.variant                                                as onboarding_exp_variant,
    e.was_reassigned                                         as onboarding_exp_reassigned,
    -- 실험 분석 대상(ITT): 배정됨 + 이중 배정 아님 + 테스트 계정 아님 + 어뷰징 의심 아님
    (e.variant is not null
        and not e.was_reassigned
        and not u.is_test_user
        and not f.is_abuse_suspect)                          as is_onboarding_exp_analyzable
from users u
left join flags f using (user_id)
left join exp e using (user_id)
