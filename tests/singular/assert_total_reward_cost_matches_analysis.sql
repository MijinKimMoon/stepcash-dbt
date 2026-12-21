-- [재현성] 13주 리워드 비용 합계(테스트 계정 제외)가 분석 M0의 대사 결과 12,392,633캐시와 1캐시 단위까지 같아야 한다.
select sum(r.net_amount) as total_reward_cost
from {{ ref('fct_rewards') }} r
join {{ ref('dim_users') }} u using (user_id)
where not u.is_test_user
having sum(r.net_amount) <> 12392633
