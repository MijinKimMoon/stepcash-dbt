-- 유저별 어뷰징 판정. 분석(M3)에서 비교한 룰을 컬럼으로 모두 남기고, 채택한 룰(R4)로 최종 판정한다.
--   R1 is_shared_device   : 기기 1대에 계정 6개 이상 (회수 계정 포착 59.1%, 오탐 0)
--   R3 is_frequent_sync   : 하루 평균 걸음 동기화 12회 이상 (포착 100%, 오탐 137)
--   R4 is_r4_flagged      : R3 + 매번 거의 같은 '분'에 동기화 (일별 분 표준편차의 평균 3분 미만)
--                           '분'(0~59)의 모집단 표준편차. 시(hour)는 보지 않는다.
--   참고 avg_sync_minute_circular_sd : 분을 원(0~60)으로 본 원형 표준편차. :59와 :01을 2분 차이로 계산한다.
--                           판정에는 쓰지 않고, 정각 근처에 맞춘 스크립트를 R4가 놓치는지 비교하는 용도
--   is_abuse_suspect      : R4이면서 어뷰징 유입 시작(8/10) 이후 가입 → 최종 판정 (2,306개)
-- 회수 이력(has_reversed_reward)은 룰을 평가하는 정답 라벨로 쓴다.
with device_counts as (
    select device_id, count(*) as accounts_on_device
    from {{ ref('stg_users') }}
    group by device_id
),

reversed as (
    select user_id, count(*) as reversed_count
    from {{ ref('stg_reward_ledger') }}
    where status = 'reversed'
    group by user_id
),

sync_daily as (
    select
        user_id,
        cast(event_ts_kst as date)        as sync_date,
        count(*)                          as syncs,
        stddev_pop(minute(event_ts_kst))  as minute_sd,    -- 그날 동기화가 몇 분에 찍혔는지의 흩어짐
        avg(cos(2 * pi() * minute(event_ts_kst) / 60.0)) as minute_cos,
        avg(sin(2 * pi() * minute(event_ts_kst) / 60.0)) as minute_sin
    from {{ ref('stg_events') }}
    where event_name = 'step_sync'
    group by all
),

sync_user as (
    select
        user_id,
        avg(syncs)      as avg_daily_syncs,
        avg(minute_sd)  as avg_sync_minute_sd,
        -- 원형 표준편차(분) = sqrt(-2 ln R) × 60 / 2π, R = 평균 벡터 길이
        avg(sqrt(greatest(0.0, -2 * ln(least(1.0, greatest(1e-12, sqrt(minute_cos * minute_cos + minute_sin * minute_sin))))))
            * 60 / (2 * pi()))  as avg_sync_minute_circular_sd
    from sync_daily
    group by user_id
),

flags as (
    select
        u.user_id,
        u.signup_at_kst,
        d.accounts_on_device,
        s.avg_daily_syncs,
        s.avg_sync_minute_sd,
        s.avg_sync_minute_circular_sd,
        coalesce(r.reversed_count, 0)                                        as reversed_count,
        coalesce(r.reversed_count, 0) > 0                                    as has_reversed_reward,
        d.accounts_on_device >= {{ var('shared_device_threshold') }}         as is_shared_device,
        coalesce(s.avg_daily_syncs >= {{ var('r4_min_daily_syncs') }}, false) as is_frequent_sync,
        coalesce(s.avg_daily_syncs >= {{ var('r4_min_daily_syncs') }}
             and s.avg_sync_minute_sd < {{ var('r4_max_minute_sd') }}, false)  as is_r4_flagged
    from {{ ref('stg_users') }} u
    left join device_counts d using (device_id)
    left join reversed r      using (user_id)
    left join sync_user s     using (user_id)
)

select
    * exclude (signup_at_kst),
    is_r4_flagged
        and cast(signup_at_kst as date) >= date '{{ var("abuse_period_start") }}' as is_abuse_suspect
from flags
