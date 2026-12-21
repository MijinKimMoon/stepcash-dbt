-- 광고 성과 Fact. grain: 일자 × 지면 × 네트워크. 매출은 KRW, IVT 제외 정산 기준.
select
    report_date,
    date_trunc('week', report_date)::date                           as report_week,
    placement,
    network,
    waterfall_position,
    ad_requests,
    filled,
    impressions,
    clicks,
    ivt_impressions,
    revenue_krw,
    filled::double / nullif(ad_requests, 0)                         as fill_rate,
    ivt_impressions::double / nullif(impressions, 0)                as ivt_rate,
    revenue_krw / nullif(impressions - ivt_impressions, 0) * 1000   as ecpm_krw    -- 유효 노출 1,000회당 매출
from {{ ref('stg_ad_network_daily') }}
