-- [정합성] 앱에서 요청했는데 서버 지급 기록이 없는 건(log_only)이 전체 요청의 2%를 넘으면 경고.
-- 소량은 네트워크 실패 등으로 정상이지만, 갑자기 늘면 지급 API 장애나 로그 오류를 의심해야 한다.
{{ config(severity = 'warn') }}
with s as (
    select count(*) filter (where match_status = 'log_only')::double / count(*) as log_only_rate
    from {{ ref('int_reward_reconciliation') }}
)
select * from s where log_only_rate > 0.02
