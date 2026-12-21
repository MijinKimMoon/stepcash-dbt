-- 앱 로그(reward_claim) ↔ 서버 원장(walk, lotto) 대사.
-- 같은 지급 요청이 양쪽에 모두 있는지, 금액·유저·시각이 맞는지 한 행에서 비교한다.
with claims as (
    select * from {{ ref('int_reward_claims') }}
),

ledger as (
    select * from {{ ref('stg_reward_ledger') }}
    where reward_type in ('walk', 'lotto')   -- challenge_settlement, onboarding_bonus는 서버가 직접 지급 → 앱 로그 없음
)

select
    coalesce(l.ledger_id, c.claim_id)   as claim_id,
    c.user_id                           as log_user_id,
    l.user_id                           as ledger_user_id,
    coalesce(l.reward_type, c.reward_type) as reward_type,
    c.amount                            as log_amount,
    l.amount                            as ledger_amount,
    l.status                            as ledger_status,
    c.claimed_at_kst                    as log_claimed_at_kst,
    l.claimed_at_kst                    as ledger_claimed_at_kst,
    c.app_version,
    case
        when c.claim_id is not null and l.ledger_id is not null then 'matched'
        when l.ledger_id is null then 'log_only'      -- 요청은 보냈지만 서버 지급 기록이 없음
        else 'ledger_only'                            -- 지급 기록은 있지만 앱 요청 로그가 없음
    end                                 as match_status,
    coalesce(l.amount, 0) - coalesce(c.amount, 0)           as amount_diff,
    c.user_id is distinct from l.user_id
        and c.claim_id is not null and l.ledger_id is not null as is_user_mismatch,
    -- 로그 시각과 서버 시각이 1시간 넘게 벌어지면 기기 시계 오류로 본다
    abs(date_diff('minute', c.claimed_at_kst, l.claimed_at_kst)) > 60 as is_clock_skewed
from claims c
full outer join ledger l on l.ledger_id = c.claim_id
