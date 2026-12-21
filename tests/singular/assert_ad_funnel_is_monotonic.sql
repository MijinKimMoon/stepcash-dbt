-- [정합성] 광고 퍼널은 요청 ≥ 채움 ≥ 노출 ≥ 무효 노출이어야 한다. 어기면 리포트 자체가 잘못된 것.
select *
from {{ ref('fct_ad_daily') }}
where not (ad_requests >= filled and filled >= impressions and impressions >= ivt_impressions)
