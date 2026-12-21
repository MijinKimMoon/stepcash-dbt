-- 가입자 1명당 1행. 원본의 완전 중복 행 제거, 채널 표기 통일, 출생연도 이상값 처리, 테스트 계정 표시.
with source as (
    select distinct * from {{ source('raw', 'users') }}   -- 같은 내용이 두 번 들어간 행 140건 제거
)

select
    user_id,
    strptime(signup_at, '%Y-%m-%d %H:%M:%S')            as signup_at_kst,   -- 서버 기록, 이미 KST
    {{ normalize_channel('channel') }}                    as channel,
    channel                                               as channel_raw,
    lower(os)                                             as os,
    device_id,
    case
        when {{ var('reference_year') }} - try_cast(birth_year as integer)
             between {{ var('min_age') }} and {{ var('max_age') }}
            then try_cast(birth_year as integer)
    end                                                   as birth_year,      -- 만 14~100세 밖(1900, 2026 등)은 입력 오류로 보고 null
    nullif(upper(trim(gender)), '')                       as gender,
    (user_id like 'test%' or {{ normalize_channel('channel') }} = 'internal') as is_test_user
from source
