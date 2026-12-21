-- [정합성] 앱 로그와 서버 원장에 모두 있는 지급 요청은 금액과 유저가 같아야 한다.
-- 하나라도 다르면 비용 집계를 믿을 수 없으므로 error.
select *
from {{ ref('int_reward_reconciliation') }}
where match_status = 'matched'
  and (amount_diff <> 0 or is_user_mismatch)
