-- [룰 검증] 채택한 어뷰징 룰(R4)은 회사가 이미 지급을 회수한 계정을 모두 잡아야 한다 (분석 M3: 포착률 100%).
-- 새 데이터에서 놓치는 회수 계정이 생기면 룰을 다시 검토하라는 신호이므로 경고.
{{ config(severity = 'warn') }}
select user_id, channel, signup_at_kst
from {{ ref('dim_users') }}
where has_reversed_reward
  and not is_test_user
  and not is_r4_flagged
