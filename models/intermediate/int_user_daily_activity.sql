-- 유저 × KST 일자 1행. 활성 유저 정의: 그날 app_open 또는 step_sync가 1건 이상.
select
    user_id,
    cast(event_ts_kst as date)                                     as activity_date,
    count(*) filter (where event_name = 'app_open')                as app_open_count,
    count(*) filter (where event_name = 'step_sync')               as step_sync_count,
    max(daily_steps)                                               as daily_steps,
    count(*) filter (where event_name in ('app_open', 'step_sync')) > 0 as is_active
from {{ ref('stg_events') }}
where user_id is not null
group by all
