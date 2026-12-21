/*
===============================================================================
SQL & 데이터베이스 통합 개인과제

Part 5. 윈도우 함수를 활용한 영업부서 및 제품별 판매 실적 분석
===============================================================================

[과제 개요 및 실무 시나리오]
개별 거래를 유지하면서 부서 평균과 전체 판매금액 및 거래 비중을 분석합니다.

[과제 목표]
윈도우 함수, CASE WHEN 및 비즈니스 지표 해석

[사용 환경]
- PostgreSQL, DBeaver

[데이터베이스 준비 안내]
Part 0 SQL을 실행하여 관계형 테이블을 준비하세요.
분석 기간: 2025-04-01 이상, 2025-07-01 미만
반품을 제외한 모든 판매 거래를 분석합니다. 결제 상태는 제한하지 않습니다.
할인 등이 반영된 sale_amount를 사용하며 기존 테이블을 수정하거나 삭제하지 않습니다.

[사용 데이터]
- 원본 파일: 제약회사_제품판매_데이터.csv
- 테이블: sales, products, product_groups, customers, sales_departments

[제출 결과물]
- 문제별 SQL 코드, 실행 결과 또는 화면 캡처
- 검증 결과 및 판단 근거, 필수 설명(주석)
- 기존 Part 1~3과 동일한 GitHub 저장소에 제출

[실행 전 확인]
Part 4를 먼저 완료하고 base_sales View가 존재하는지 확인하세요.
===============================================================================
*/

-- SET search_path TO 제약회사_제품판매_데이터; ← 아래 쿼리문으로 수정함

SET search_path TO public;

/* ============================================================================
문제 5-1. 윈도우 함수를 활용한 영업부서 및 제품별 판매 실적 분석
===============================================================================
[필수 요구사항]
1. Part 4에서 생성한 base_sales View를 사용하세요.
2. AVG(), SUM() 윈도우 함수로 다음 값을 계산하세요.
   dept_avg_sales: 부서 평균 거래 판매금액
   dept_total_sales: 부서 전체 판매금액
   sales_diff = sale_amount - dept_avg_sales
   sales_ratio = (sale_amount / dept_total_sales) * 100
3. CASE WHEN으로 sales_level을 생성하세요.
   평균 초과: 개별 금액 > 부서 평균
   평균 동일: 개별 금액 = 부서 평균
   평균 미만: 개별 금액 < 부서 평균
4. 다음 10개 컬럼을 출력하세요.
   sale_id, sale_date, sales_dept_name, product_name, sale_amount,
   dept_avg_sales, dept_total_sales, sales_diff, sales_ratio, sales_level
5. 평균, 차이, 비중은 소수점 둘째 자리까지 표시하세요.
   평균 초과 여부는 반올림 전 값으로 판단하세요.
6. sales_dept_id 오름차순, sale_amount 내림차순, sale_id 오름차순으로 정렬하세요.
7. 결과 행 수가 base_sales 행 수와 동일한지 확인하세요.

[유의사항]
정수 나눗셈 및 분모가 0인 경우를 고려하세요.
===============================================================================
*/

-- 5-1. 개별 거래의 영업부서 평균 대비 판매 실적 분석 SQL 작성
WITH calc_sales AS (
    SELECT
        sale_id,
        sale_date,
        sales_dept_id,
        sales_dept_name,
        product_name,
        sale_amount,
        AVG(sale_amount::numeric) OVER (PARTITION BY sales_dept_id) AS dept_avg_raw,
        SUM(sale_amount::numeric) OVER (PARTITION BY sales_dept_id) AS dept_total_raw
    FROM base_sales
)
SELECT
    sale_id,
    sale_date,
    sales_dept_name,
    product_name,
    sale_amount,
    ROUND(dept_avg_raw, 2) AS dept_avg_sales,
    ROUND(dept_total_raw, 2) AS dept_total_sales,
    ROUND(sale_amount::numeric - dept_avg_raw, 2) AS sales_diff,
    ROUND(
        (sale_amount::numeric / NULLIF(dept_total_raw, 0)) * 100,
        2
    ) AS sales_ratio,
    CASE
        WHEN sale_amount::numeric > dept_avg_raw THEN '평균 초과'
        WHEN sale_amount::numeric = dept_avg_raw THEN '평균 동일'
        ELSE '평균 미만'
    END AS sales_level
FROM calc_sales
ORDER BY
    sales_dept_id ASC,
    sale_amount DESC,
    sale_id ASC;

-- 분석 결과와 base_sales의 행 수 비교 SQL 작성
WITH calc_sales AS (
    SELECT
        sale_id,
        sales_dept_id,
        sale_amount,
        AVG(sale_amount::numeric) OVER (PARTITION BY sales_dept_id) AS dept_avg_raw,
        SUM(sale_amount::numeric) OVER (PARTITION BY sales_dept_id) AS dept_total_raw
    FROM base_sales
)
SELECT
    (SELECT COUNT(*) FROM base_sales) AS base_sales_rows,
    COUNT(*) AS part5_rows,
    COUNT(*) - (SELECT COUNT(*) FROM base_sales) AS row_diff
FROM calc_sales;

-- 해석에 필요한 추가 확인 SQL 작성 (필요한 경우)
-- 부서별 평균·합계·거래건수 및 부서 내 최대 비중 거래
WITH dept_summary AS (
    SELECT DISTINCT
        sales_dept_id,
        sales_dept_name,
        COUNT(*) OVER (PARTITION BY sales_dept_id) AS tx_count,
        ROUND(AVG(sale_amount::numeric) OVER (PARTITION BY sales_dept_id), 2) AS dept_avg_sales,
        ROUND(SUM(sale_amount::numeric) OVER (PARTITION BY sales_dept_id), 2) AS dept_total_sales
    FROM base_sales
)
SELECT *
FROM dept_summary
ORDER BY dept_avg_sales DESC;

WITH ranked_ratio AS (
    SELECT
        sales_dept_id,
        sales_dept_name,
        sale_id,
        product_name,
        sale_amount,
        ROUND(
            (sale_amount::numeric / NULLIF(SUM(sale_amount::numeric) OVER (PARTITION BY sales_dept_id), 0)) * 100,
            2
        ) AS sales_ratio,
        ROW_NUMBER() OVER (
            PARTITION BY sales_dept_id
            ORDER BY sale_amount DESC, sale_id ASC
        ) AS rn
    FROM base_sales
)
SELECT
    sales_dept_id,
    sales_dept_name,
    sale_id,
    product_name,
    sale_amount,
    sales_ratio
FROM ranked_ratio
WHERE rn = 1
ORDER BY sales_dept_id ASC;

/* ============================================================================
[필수 설명 및 결과 해석]
1. 평균 거래 판매금액이 가장 높은 부서와 낮은 부서 및 각각의 평균을 제시하세요.
답변: 평균 거래 판매금액이 가장 높은 부서는 충청영업팀(1,560,650.13원)이고, 가장 낮은 부서는 강원영업팀(618,447.81원)입니다.

2. 한 부서를 선택하여 판매 비중이 가장 높은 거래의 비중과 의미를 설명하세요.
답변: 수도권병원2팀을 예로 들면, 거래 S20250486(프로바이오캡슐, 2,465,255원)의 판매 비중이 19.98%로 가장 높습니다. 이는 부서 전체 판매금액(12,339,477원)에서 단일 고액 거래가 차지하는 쏠림 정도가 크다는 의미로, 해당 거래의 변동 여부가 부서 실적에 큰 영향을 미칠 수 있음을 보여줍니다.

3. 평균 거래 판매금액 1위 부서가 전체 판매금액도 1위인지 거래 건수와 관련지어 설명하세요.
답변: 아닙니다. 평균 거래 판매금액 1위는 충청영업팀(1,560,650.13원, 15건, 총 23,409,752원)이지만, 전체 판매금액 1위는 호남영업팀(총 34,490,967원, 26건, 평균 1,326,575.65원)입니다. 충청영업팀은 건당 규모가 크더라도 거래 건수가 적어 누적 합계에서는 밀렸고, 호남영업팀은 거래 건수가 많아 총액 1위를 기록했습니다.

4. 평균 및 전체 판매금액만으로 업무 성과를 평가할 때의 한계를 설명하세요.
답변: 평균은 소수 고액 거래나 표본 수 차이에 의해 왜곡될 수 있고, 전체 판매금액은 거래 건수·채널·할인 조건·반품/미수금 리스크를 반영하지 못합니다. 또한 매출 총액만으로는 제품 원가나 판촉 비용을 알 수 없으므로 수익성, 거래 안정성, 고객 유지율 등 보조 지표와 함께 평가해야 합니다.
===============================================================================
*/

/*
[제출 전 확인]
[√] AVG와 SUM을 윈도우 함수로 사용했다.
[√] PARTITION BY 기준은 영업부서 ID이다.
[√] 개별 거래 행을 유지하고 결과 행 수를 검증했다.
[√] 판매 비중의 분모는 부서 전체 판매금액이다.
[√] 차이, 분류, 반올림 및 정렬 조건을 충족했다.
[√] 실제 수치로 지표와 성과 평가의 한계를 설명했다.
[√] 실행 결과 또는 화면 캡처와 SQL 파일을 GitHub에 제출했다.
*/
