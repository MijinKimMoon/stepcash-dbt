-- [정책] 걷기 적립은 하루 최대 100캐시. 순지급액 기준으로 넘는 유저-일자가 있으면 경고.
-- 시간대 처리 오류이거나 지급 로직의 상한 우회(어뷰징)일 수 있다.
{{ config(severity = 'warn') }}
select user_id, claimed_date_kst, sum(net_amount) as walk_paid
from {{ ref('fct_rewards') }}
where reward_type = 'walk'
group by all
having sum(net_amount) > {{ var('daily_walk_cap') }}
