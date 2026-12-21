-- 로그인 이벤트 1건당 1행.
-- 처리: 완전 중복 제거 → 비로그인(user_id 없음) 제외 → user_id·앱 버전 표기 통일 → 시간대 보정
--       → JSON 속성 추출 → 같은 claim_id 재전송 로그는 1건만 남김
--
-- 시간대 보정 근거: signup 이벤트 시각과 users.signup_at(서버, KST)을 비교하면
--   2.1.x 버전은 정확히 9시간 빠르다 → 2.1.x 클라이언트는 UTC로 기록했다.
--   2.2.0(로깅 SDK 교체)부터는 차이가 0 → KST로 기록한다.
with source as (
    select distinct * from {{ source('raw', 'events') }}   -- 완전 중복 8,727건 제거
),

typed as (
    select
        event_id,
        nullif(lower(trim(user_id)), '')          as user_id,   -- ' u0001', 'U0001' 같은 표기 오류 통일
        event_name,
        strptime(event_ts, '%Y-%m-%d %H:%M:%S')   as event_ts_raw,
        {{ normalize_app_version('app_version') }} as app_version,
        lower(os)                                  as os,
        properties
    from source
),

parsed as (
    select
        event_id,
        user_id,
        event_name,
        event_ts_raw,
        case
            when app_version like '2.1.%' then event_ts_raw + interval 9 hour   -- UTC → KST
            else event_ts_raw
        end                                                         as event_ts_kst,
        app_version like '2.1.%'                                    as is_utc_logged,
        app_version,
        os,
        -- reward_claim
        json_extract_string(properties, '$.claim_id')               as claim_id,
        json_extract_string(properties, '$.reward_type')            as reward_type,
        try_cast(json_extract(properties, '$.amount') as integer)   as amount,
        -- step_sync: 음수, 10만 보 초과는 센서 오류로 보고 null
        case
            when try_cast(json_extract(properties, '$.daily_steps') as bigint) between 0 and 100000
                then try_cast(json_extract(properties, '$.daily_steps') as integer)
        end                                                         as daily_steps,
        -- experiment_exposure
        json_extract_string(properties, '$.experiment_id')          as experiment_id,
        json_extract_string(properties, '$.variant')                as variant,
        -- onboarding_step / health_permission
        try_cast(json_extract(properties, '$.step') as integer)     as onboarding_step,
        try_cast(json_extract(properties, '$.granted') as boolean)  as permission_granted
    from typed
    where user_id is not null                                       -- 비로그인 app_open 2,941건 제외
)

select *
from parsed
-- 같은 claim_id가 여러 번 찍힌 재전송 로그는 1건만 남긴다 (claim이 아닌 이벤트는 event_id 기준이라 영향 없음)
qualify row_number() over (partition by coalesce(claim_id, event_id) order by event_ts_kst, event_id) = 1
