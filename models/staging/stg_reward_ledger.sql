-- 지급 원장 1건당 1행. 비용 집계의 기준(Source of Truth). UTC 시각을 KST로 변환.
select
    ledger_id,
    user_id,
    reward_type,
    cast(amount as integer)                                         as amount,
    (cast(claimed_at as timestamptz) at time zone 'Asia/Seoul')     as claimed_at_kst,
    cast((cast(claimed_at as timestamptz) at time zone 'Asia/Seoul') as date) as claimed_date_kst,
    status,
    -- 회수(reversed)된 지급은 실제 비용이 아니므로 0으로 본다
    case when status = 'paid' then cast(amount as integer) else 0 end as net_amount
from {{ source('raw', 'reward_ledger') }}
