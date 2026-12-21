-- 앱에서 보낸 캐시 받기 요청(reward_claim) 1건당 1행.
-- 재전송 로그는 stg_events에서 이미 1건으로 합쳤다.
select
    claim_id,
    user_id,
    reward_type,
    amount,
    event_ts_kst  as claimed_at_kst,
    app_version
from {{ ref('stg_events') }}
where event_name = 'reward_claim'
