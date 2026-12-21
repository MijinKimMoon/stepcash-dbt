-- 일자 × 지면 × 네트워크 1행. 중복 리포트 제거, 매출을 KRW로 통일.
with source as (
    select distinct * from {{ source('raw', 'ad_network_daily') }}   -- 같은 리포트가 두 번 들어온 9건 제거
)

select
    cast(report_date as date)            as report_date,
    placement,
    network,
    cast(waterfall_position as integer)  as waterfall_position,
    cast(ad_requests as integer)         as ad_requests,
    cast(filled as integer)              as filled,
    cast(impressions as integer)         as impressions,
    cast(clicks as integer)              as clicks,
    cast(ivt_impressions as integer)     as ivt_impressions,
    cast(revenue as double)              as revenue_original,
    currency                             as currency_original,
    case currency
        when 'USD' then cast(revenue as double) * {{ var('usd_krw') }}
        else cast(revenue as double)
    end                                  as revenue_krw
from source
