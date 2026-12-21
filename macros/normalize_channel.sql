{# 'Paid Social', 'paid-social', 'paidsocial' 처럼 제각각인 유입 채널 표기를 5개 값으로 통일 #}
{% macro normalize_channel(col) -%}
case regexp_replace(lower(trim({{ col }})), '[^a-z]', '', 'g')
    when 'organic'       then 'organic'
    when 'paidsocial'    then 'paid_social'
    when 'referral'      then 'referral'
    when 'rewardnetwork' then 'reward_network'
    when 'rwdnetwork'    then 'reward_network'
    when 'internal'      then 'internal'
end
{%- endmacro %}
