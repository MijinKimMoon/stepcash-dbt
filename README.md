# 스텝캐시(가상) 지표 신뢰성 파이프라인 — dbt + DuckDB

> ⚠️ 이 프로젝트의 데이터는 포트폴리오 연습용으로 **AI가 생성한 가상 데이터**입니다. 실제 서비스나 기업의 데이터가 아닙니다.

걷기 리워드 앱 '스텝캐시(가상)'의 원천 데이터 5종을 **정제 → 대사(reconciliation) → 데이터 마트 → 주간 KPI**로 만드는 dbt 프로젝트입니다.

앞선 분석 프로젝트에서는 BigQuery SQL로 품질 점검(중복, 시간대, 앱 로그↔서버 원장 대사, 어뷰징 탐지, 실험 SRM)을 한 번씩 손으로 확인했습니다. 이 프로젝트는 그 검증을 **매번 자동으로 돌아가는 모델과 테스트**로 옮기고, 파이프라인이 분석 보고서의 숫자를 그대로 재현하는지 테스트로 보증합니다.

---

## 1. 왜 만들었나

분석 과제의 출발점은 경영진의 질문이었습니다.

> "8월 가입자의 D7 리텐션은 좋아졌는데 D30은 나빠졌다. **이 지표를 믿을 수 있는가?**"

원인은 어뷰징 계정과 데이터 품질 문제였습니다. 그런데 이런 검증을 매번 사람이 손으로 하면 다음 달에 같은 문제가 생겨도 알아채기 어렵습니다. 그래서 다음 세 가지를 코드로 남겼습니다.

1. **기준 정하기:** 비용은 서버 원장, 시각은 KST, 매출은 IVT를 뺀 KRW 정산액
2. **자동 검증:** 원본에 문제가 생기면 경고하고, 정제된 마트가 잘못되면 파이프라인을 멈춤
3. **재현성:** 정제 규칙이나 지표 정의를 바꿔도 분석 보고서 숫자와 어긋나지 않는지 확인

---

## 2. 구조

```mermaid
flowchart LR
  subgraph raw[원천 CSV]
    U[users]
    E[events x5]
    L[reward_ledger]
    A[ad_network_daily]
    X[experiment_assignments]
  end
  subgraph stg[staging]
    sU[stg_users]
    sE[stg_events]
    sL[stg_reward_ledger]
    sA[stg_ad_network_daily]
    sX[stg_experiment_assignments]
  end
  subgraph int[intermediate]
    iC[int_reward_claims]
    iR[int_reward_reconciliation]
    iD[int_user_daily_activity]
    iF[int_user_flags]
  end
  subgraph mart[marts]
    dU[dim_users]
    fR[fct_rewards]
    fA[fct_ad_daily]
    fD[fct_user_daily]
    K[kpi_weekly]
  end
  U-->sU; E-->sE; L-->sL; A-->sA; X-->sX
  sE-->iC-->iR; sL-->iR
  sE-->iD
  sU-->iF; sL-->iF; sE-->iF
  sU-->dU; iF-->dU; sX-->dU
  sL-->fR; iR-->fR
  sA-->fA
  iD-->fD; dU-->fD
  dU-->K; fD-->K; fR-->K; fA-->K
```

| 레이어 | 역할 | 모델 |
|---|---|---|
| **staging** | 원천 1개당 1모델. 타입 변환, 중복 제거, 표기 통일, 시간대 보정 | `stg_users`, `stg_events`, `stg_reward_ledger`, `stg_ad_network_daily`, `stg_experiment_assignments` |
| **intermediate** | 여러 원천을 엮는 중간 계산 | `int_reward_claims`, `int_reward_reconciliation`(앱 로그↔원장 대사), `int_user_daily_activity`, `int_user_flags`(어뷰징 룰) |
| **marts** | 분석가·PM이 바로 쓰는 테이블 | `dim_users`, `fct_rewards`, `fct_ad_daily`, `fct_user_daily`, `kpi_weekly` |

### Fact / Dimension 설계

| 테이블 | 종류 | grain (1행의 의미) |
|---|---|---|
| `dim_users` | Dimension | 유저 1명 |
| `fct_rewards` | Fact | 원장 지급 1건 (`ledger_id`) |
| `fct_ad_daily` | Fact | 일자 × 지면 × 네트워크 |
| `fct_user_daily` | Fact | 유저 × KST 일자 |
| `kpi_weekly` | 집계 마트 | 주차 × user_scope |

---

## 3. 원본에서 발견한 문제와 처리 기준

원본(source) 테스트는 `severity: warn`입니다. 파이프라인은 멈추지 않고, 원본에 어떤 문제가 몇 건 있는지 기록만 남깁니다.

| 원천 | 문제 | 규모 | staging 처리 |
|---|---|---|---|
| users | 완전 중복 행 | 140건 | `distinct`로 제거 |
| users | 채널 표기 불일치 (`ORGANIC`, `Paid Social`, `rwd_network` 등) | 12개 표기 | 4개 채널 + internal로 통일 (`normalize_channel` 매크로) |
| users | 출생연도 결측·범위 밖 값 | 790명 | 만 14~100세 밖은 null |
| users | 테스트 계정 (`test_qa_*`, internal 채널) | 30명 | `is_test_user`로 표시, 모든 KPI에서 제외 |
| events | 완전 중복 행 | 8,727건 | `distinct`로 제거 |
| events | 비로그인 이벤트 (user_id 없음) | 2,941건 | 제외 |
| events | user_id 표기 오류 (앞뒤 공백, 대문자) | — | `lower(trim())`로 통일 |
| events | 앱 버전 표기 불일치 (`2.1`, `v2.1.0`) | 7개 표기 | `x.y.z`로 통일 (`normalize_app_version` 매크로) |
| events | **2.1.x 버전은 이벤트 시각을 UTC로 기록** | 2.1.x 전체 | +9시간 보정 (근거: signup 이벤트와 서버 가입 시각이 정확히 9시간 차이, 2.2.0 로깅 SDK 교체 후 0) |
| events | 같은 claim_id 재전송 | 9,190건 (163,223캐시) | 1건만 남김 |
| events | 걸음 수 음수·10만 보 초과 | — | 센서 오류로 보고 null |
| ad_network_daily | 같은 리포트 중복 | 9건 | `distinct`로 제거 |
| ad_network_daily | network_C만 USD 정산 | 186행 | 1 USD = 1,380 KRW로 환산 |
| experiment_assignments | 같은 유저가 양쪽 그룹에 이중 배정 | 25명 | 실험 분석 대상에서 제외 (`is_onboarding_exp_analyzable`) |

정제 결과: 유저 **22,117명**(테스트 계정 제외), 리워드 비용 **12,392,633캐시**(13주, 원장 paid 기준).

---

## 4. 어뷰징 룰 (`int_user_flags`)

분석에서 비교한 룰을 모두 컬럼으로 남기고, 채택한 룰로 최종 판정합니다. 룰을 바꿔도 마트 구조는 그대로이고 이 모델만 고치면 됩니다.

| 룰 | 조건 | 컬럼 | 해당 계정 |
|---|---|---|---|
| R1 기기 공유 | 기기 1대에 계정 6개 이상 | `is_shared_device` | 1,384 |
| R3 잦은 동기화 | 하루 평균 걸음 동기화 12회 이상 | `is_frequent_sync` | 2,727 |
| **R4 잦고 규칙적 (채택)** | R3 + 매번 거의 같은 '분'에 동기화 (유저·날짜별로 동기화 시각 중 '분'(0~59)의 모집단 표준편차를 구하고, 날짜 평균이 3분 미만) | `is_r4_flagged` | 2,307 |
| **최종 판정** | R4이면서 어뷰징 유입 시작(8/10) 이후 가입 | `is_abuse_suspect` | **2,306** |

- R4로 잡힌 2,307개 중 1개는 어뷰징 유입 이전인 7/13 organic 가입자라 오탐으로 판정해 뺐습니다 (분석 M3의 평가 기준).
- 최종 2,306개 = reward_network 2,228 + 실험 기간 organic 78
- 회사가 이미 지급을 회수한 계정 793명을 **100% 포착**합니다 (`assert_abuse_rule_catches_reversed`로 매번 확인).
- 기준값(12회, 3분, 8/10)은 `dbt_project.yml`의 `vars`에 있습니다.

**R4의 한계: 정각 경계.** '분'을 0~59 숫자로 다루기 때문에 :59와 :01처럼 실제로 2분 차이인 값도 표준편차가 크게 나옵니다. 그래서 참고용으로 분을 원(각도)으로 보는 원형 표준편차(`avg_sync_minute_circular_sd`)도 계산했습니다.

| 기준 | R3 + 표준편차 3분 미만 |
|---|---|
| 선형 표준편차 (R4, 채택) | 2,307 |
| 원형 표준편차 (참고) | 2,308 (R4 2,307개 전부 + 1개) |

추가로 잡힌 1개(u0007222)는 동기화가 :54~:03에 몰려 선형 표준편차는 26분, 원형 표준편차는 2.9분인 계정입니다. 하루만 활동했고 회수 이력이 없어 어뷰징으로 단정하지는 않았지만, 정각 근처에 맞춘 스크립트를 R4가 놓칠 수 있다는 한계가 실제로 나타난 사례입니다.

---

## 5. KPI 정의 (`kpi_weekly`)

주는 월요일 시작(KST)입니다.

| # | KPI | 정의 |
|---|---|---|
| 1 | `new_signups` | 그 주 가입자 수 (테스트 계정 제외) |
| 2 | `avg_dau` | 하루에 `app_open` 또는 `step_sync`가 1건 이상인 유저 수의 주 평균 |
| 3 | `reward_cost_krw` | 서버 원장의 실제 지급(paid) 캐시 합계 (1캐시 = 1원). 앱 로그로 계산하면 약 9% 과대 집계 |
| 4 | `ad_revenue_krw` | 광고 네트워크 정산 매출 합계 (USD는 1,380원 환산) |
| 5 | `ad_revenue_to_reward_cost` | 광고 매출 ÷ 리워드 비용. **1 미만이면 적자** |
| 6 | `reward_cost_per_dau` | 리워드 비용 ÷ 평균 DAU ÷ 7 |

보조 지표: `ad_revenue_per_dau`(DAU당 광고 매출), `d7_retention`, `d30_retention`(가입 주차 코호트, 관측 불가 유저는 분모에서 제외)

`user_scope`로 같은 지표를 두 번 계산해 어뷰징이 지표를 얼마나 왜곡했는지 비교합니다.

- `all_users`: 테스트 계정만 제외
- `exclude_abuse_suspects`: 어뷰징 계정(R4, 2,306개)까지 제외

### 결과: 어뷰징 계정을 빼면 최악의 주도 흑자

| 주 | scope | 평균 DAU | 광고 매출 ÷ 리워드 비용 | DAU당 리워드 비용 | DAU당 광고 매출 |
|---|---|---|---|---|---|
| 8/3 주 | all_users | 1,911 | 1.49 | 48.8원 | 72.8원 |
| 8/24 주 | all_users | 3,587 | **0.69** (적자) | 60.9원 | 42.1원 |
| 8/24 주 | exclude_abuse_suspects | 2,356 | **1.28** (흑자) | 50.2원 | 64.1원 |

---

## 6. 테스트 설계

**75개 검증 / 통과 63 / 경고 12 / 오류 0** (`dbt build` 기준)

기준은 하나입니다. **"이게 틀리면 지표를 믿을 수 없는가?"** 그렇다면 `error`(파이프라인 중단), 아니면 `warn`(기록 후 진행)입니다.

### error: 틀리면 파이프라인을 멈춤

| 테스트 | 확인 내용 |
|---|---|
| `unique` / `not_null` | 모든 모델의 키 컬럼 |
| `accepted_values` | 정제 후 채널·OS·앱 버전·지급 상태가 정해진 값만 갖는지 |
| `relationships` | 지급·활동 Fact의 user_id가 모두 `dim_users`에 있는지 |
| `unique_combination` (직접 작성) | 복합 키(일자×지면×네트워크 등) 유일성 |
| `assert_ledger_matches_log_amount` | 앱 로그와 원장에 모두 있는 지급 요청은 **금액·유저가 1캐시 단위까지 같은지** |
| `assert_ad_funnel_is_monotonic` | 광고 요청 ≥ 채움 ≥ 노출 ≥ 무효 노출 |
| `assert_kpi_weekly_covers_all_weeks` | KPI 마트에 13주 × 2 scope가 빠짐없이 있는지 |
| `assert_total_reward_cost_matches_analysis` | 13주 리워드 비용이 분석 대사 결과 **12,392,633캐시와 1캐시 단위까지 같은지** |
| `assert_kpi_reproduces_analysis` | 8/3 주 1.49, 8/24 주 0.69·1.28, 50.2원 등 **보고서 핵심 수치 재현** |

### warn: 기록하고 진행 (현재 결과)

| 테스트 | 결과 | 해석 |
|---|---|---|
| 원본 중복·표기·null 테스트 8종 | 경고 | 3장의 표 참고. staging에서 처리됨 |
| `assert_ad_report_complete` | 4건 | 8/21~8/22 network_B 리포트 누락 → 그 기간 광고 매출 과소 집계 |
| `assert_no_events_before_signup` | 554건 | 시간대 보정 전 약 7.6만 건 → 보정 후 554건. 남은 건 대부분 기기 시계가 약 48시간 틀린 경우 |
| `assert_walk_daily_cap` | 1,960 유저-일 | 걷기 일일 상한(100캐시) 초과 지급. 상한 우회 의심 |
| `assert_experiment_exposure_srm` | 경고 | 노출 로그 기준 control 1,726 : treatment 1,408 → SRM. 배정 기준(ITT)으로 분석해야 함 |
| `assert_abuse_rule_catches_reversed` | 통과 | 회수 계정 793명 모두 R4로 포착 |
| `assert_log_only_claims_under_threshold` | 통과 | 앱 요청 중 서버 지급 기록 없는 건 1.21% (기준 2%) |

### 앱 로그 ↔ 서버 원장 대사 결과 (`int_reward_reconciliation`)

| 상태 | 건수 | 의미 |
|---|---|---|
| matched | 757,795 | 양쪽에 모두 있음. 금액 차이 0 |
| log_only | 9,262 | 앱은 요청했지만 서버 지급 없음 (1.21%, 163,923캐시) |
| ledger_only | 0 | 원장에만 있는 걷기·로또 지급 없음 |

---

## 7. 실행 방법

```bash
# 1) 설치
pip install dbt-duckdb

# 2) 데이터 준비: 원천 CSV 9개를 data/ 폴더에 넣는다
#    users.csv, events_01~05_*.csv, reward_ledger.csv,
#    ad_network_daily.csv, experiment_assignments.csv

# 3) 모델 생성 + 테스트 실행
dbt build --profiles-dir .

# 4) 문서와 리니지 그래프 보기
dbt docs generate --profiles-dir .
dbt docs serve --profiles-dir .
```

결과는 `stepcash.duckdb` 파일에 `staging`, `intermediate`, `marts` 스키마로 저장됩니다.

---

## 8. 설계에서 고민한 점

- **비용의 기준은 서버 원장:** 앱 로그는 재전송·서버 처리 실패·회수가 반영되지 않아 비용을 약 9% 과대 집계합니다. 로그는 원장과 대사하는 용도로만 씁니다.
- **원본 테스트는 warn, 마트 테스트는 error:** 원본 문제로 매일 파이프라인이 멈추면 아무도 데이터를 못 씁니다. 원본 문제는 기록하고 staging에서 처리하되, 정제 결과가 틀리면 그때는 멈춥니다.
- **테스트 계정은 지우지 않고 표시:** 분석에서는 모든 테이블에서 제외했지만, 파이프라인에서는 `is_test_user`로 표시만 하고 KPI 단계에서 뺍니다. QA 데이터가 필요할 때 다시 원본으로 돌아가지 않아도 됩니다.
- **비교한 룰을 모두 컬럼으로:** 채택하지 않은 R1·R3도 남겨 두면, 룰을 바꿀 때 영향 범위를 바로 비교할 수 있습니다.
- **임계값은 변수로:** 환율, 일일 걷기 상한, 연령 범위, 어뷰징 룰 기준은 `dbt_project.yml`의 `vars`에 모아 코드 수정 없이 바꿀 수 있게 했습니다.

## 9. 한계와 다음 단계

- 어뷰징 최종 판정의 '8/10 이후 가입' 조건은 이번 데이터의 어뷰징 유입 시점을 알고 넣은 기준입니다. 실제 운영이라면 날짜 대신 R4 판정 후 사람이 검토하는 단계를 두어야 합니다.
- 로컬 DuckDB로 만들었습니다. 일부 함수(`strptime`, `json_extract_string`, `qualify`)는 BigQuery 문법으로 바꿔야 합니다.
- 실제 운영이라면 Airflow 같은 스케줄러로 매일 `dbt build`를 돌리고, warn 결과와 분석 M6의 알림 기준(광고 매출 ÷ 리워드 비용 1.0 미만 등)을 알림으로 보내는 단계가 필요합니다.
