-- 실험 × 유저 1행. 같은 유저가 여러 번 배정된 경우 첫 배정만 남기고, 재배정 여부를 표시.
with ranked as (
    select
        user_id,
        experiment_id,
        variant,
        strptime(assigned_at, '%Y-%m-%d %H:%M:%S') as assigned_at_kst,
        row_number() over (partition by experiment_id, user_id order by assigned_at) as assignment_seq,
        count(*)     over (partition by experiment_id, user_id)                       as assignment_count
    from {{ source('raw', 'experiment_assignments') }}
)

select
    user_id,
    experiment_id,
    variant,
    assigned_at_kst,
    assignment_count > 1 as was_reassigned
from ranked
where assignment_seq = 1
