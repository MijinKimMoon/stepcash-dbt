-- [시간대] 시간대 보정이 맞다면 가입 1시간 전보다 이른 이벤트는 없어야 한다.
-- 보정 전에는 약 7.6만 건이 걸리고, 보정 후 남는 건(약 550건)은 대부분 기기 시계가 48시간가량 틀린 경우라 경고만 한다.
{{ config(severity = 'warn') }}
select e.event_id, e.user_id, e.event_ts_kst, u.signup_at_kst, e.app_version
from {{ ref('stg_events') }} e
join {{ ref('stg_users') }} u using (user_id)
where e.event_ts_kst < u.signup_at_kst - interval 1 hour
