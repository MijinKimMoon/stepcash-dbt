-- 리워드 지급 Fact. 원장 1건당 1행(grain: ledger_id). 비용 지표는 반드시 이 테이블에서 계산한다.
select
    r.ledger_id,
    r.user_id,
    r.reward_type,
    r.amount,
    r.net_amount,
    r.status,
    r.claimed_at_kst,
    r.claimed_date_kst,
    date_trunc('week', r.claimed_date_kst)::date   as claimed_week,
    rc.match_status                                as log_match_status,   -- 앱 로그와 대사 결과 (walk/lotto만)
    coalesce(rc.is_clock_skewed, false)            as is_log_clock_skewed
from {{ ref('stg_reward_ledger') }} r
left join {{ ref('int_reward_reconciliation') }} rc
    on rc.claim_id = r.ledger_id
