/*
===============================================================================
SQL & 데이터베이스 통합 개인과제

Part 6. 윈도우 함수를 활용한 영업부서별 판매 상위 제품 분석
===============================================================================

[과제 개요 및 실무 시나리오]
부서별 제품 판매 실적과 순위, 판매 비중을 분석하여 주요 관리 제품을 파악합니다.

[과제 목표]
GROUP BY, DENSE_RANK, 윈도우 SUM 및 CTE 또는 서브쿼리 활용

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

SET search_path TO public;

SELECT to_regclass('public.base_sales') AS view_name,
       (SELECT COUNT(*) FROM public.base_sales) AS row_count;

/* ============================================================================
문제 6-1. 윈도우 함수를 활용한 영업부서별 판매 상위 제품 분석
===============================================================================
[필수 요구사항]
1. base_sales View를 사용하세요.
2. GROUP BY로 영업부서별·제품별 판매금액 합계(product_sales)를 계산하세요.
3. DENSE_RANK()로 부서별 독립 순위(product_rank)를 계산하세요.
   판매금액 내림차순으로 순위를 부여하고 동점은 동일 순위로 처리하세요.
4. SUM() 윈도우 함수로 제품별 판매 비중을 계산하세요.
   product_sales_ratio = (부서별 제품 판매금액 / 부서 전체 판매금액) * 100
5. CTE 또는 서브쿼리로 순위 3위 이내 제품만 조회하세요. 공동 순위는 모두 포함하세요.
6. 다음 7개 컬럼을 출력하세요.
   sales_dept_id, sales_dept_name, product_id, product_name,
   product_sales, product_rank, product_sales_ratio
7. 판매 비중은 소수점 둘째 자리까지 표시하세요.
8. sales_dept_id, product_rank, product_id 순으로 모두 오름차순 정렬하세요.

[참고 SQL]
GROUP BY, SUM(), DENSE_RANK() OVER (...), PARTITION BY, WITH ... AS (...)
===============================================================================
*/

-- 6-1. 영업부서별 판매 상위 제품 분석 SQL 작성
WITH dept_product_sales AS (
    SELECT
        sales_dept_id,
        sales_dept_name,
        product_id,
        product_name,
        SUM(sale_amount)::numeric AS product_sales
    FROM base_sales
    GROUP BY
        sales_dept_id,
        sales_dept_name,
        product_id,
        product_name
),
ranked_products AS (
    SELECT
        sales_dept_id,
        sales_dept_name,
        product_id,
        product_name,
        product_sales,
        DENSE_RANK() OVER (
            PARTITION BY sales_dept_id
            ORDER BY product_sales DESC
        ) AS product_rank,
        SUM(product_sales) OVER (
            PARTITION BY sales_dept_id
        ) AS dept_total_sales
    FROM dept_product_sales
)
SELECT
    sales_dept_id,
    sales_dept_name,
    product_id,
    product_name,
    ROUND(product_sales, 2) AS product_sales,
    product_rank,
    ROUND(
        (product_sales / NULLIF(dept_total_sales, 0)) * 100,
        2
    ) AS product_sales_ratio
FROM ranked_products
WHERE product_rank <= 3
ORDER BY
    sales_dept_id ASC,
    product_rank ASC,
    product_id ASC;

-- 해석에 필요한 추가 확인 SQL 작성 (필요한 경우)
-- 부서별 1위 제품 및 다빈도 상위 제품 확인

WITH dept_product_sales AS (
    SELECT
        sales_dept_id,
        sales_dept_name,
        product_id,
        product_name,
        SUM(sale_amount)::numeric AS product_sales
    FROM base_sales
    GROUP BY
        sales_dept_id,
        sales_dept_name,
        product_id,
        product_name
),
ranked_products AS (
    SELECT
        sales_dept_id,
        sales_dept_name,
        product_id,
        product_name,
        product_sales,
        DENSE_RANK() OVER (
            PARTITION BY sales_dept_id
            ORDER BY product_sales DESC
        ) AS product_rank,
        ROUND(
            (product_sales / NULLIF(SUM(product_sales) OVER (PARTITION BY sales_dept_id), 0)) * 100,
            2
        ) AS product_sales_ratio
    FROM dept_product_sales
)
SELECT
    product_id,
    product_name,
    COUNT(*) FILTER (WHERE product_rank = 1) AS rank1_dept_count,
    COUNT(*) FILTER (WHERE product_rank <= 3) AS top3_dept_count,
    ROUND(AVG(product_sales_ratio) FILTER (WHERE product_rank <= 3), 2) AS avg_top3_ratio
FROM ranked_products
GROUP BY
    product_id,
    product_name
HAVING COUNT(*) FILTER (WHERE product_rank <= 3) >= 2
ORDER BY
    rank1_dept_count DESC,
    top3_dept_count DESC,
    product_id ASC;

/* ============================================================================
[필수 설명 및 결과 해석]
1. 각 영업부서에서 판매금액이 가장 높은 제품을 제시하세요.
답변: 수도권병원1팀은 인펙트주(3,455,625원, 13.81%), 수도권병원2팀은 프로바이오캡슐(2,995,655원, 24.28%), 영남영업팀은 글루코밸런스정(6,620,504원, 20.64%), 호남영업팀은 인펙트주(4,092,915원, 11.87%), 충청영업팀은 인펙트주(4,074,000원, 17.40%), 강원영업팀은 리피다운정 20mg(1,887,600원, 19.08%), 온라인사업팀은 리피다운정 20mg(7,622,472원, 28.08%)입니다.

2. 여러 부서에서 높은 순위를 나타내는 동일 제품과 판매 특성을 설명하세요.
답변: 인펙트주(P020)는 수도권병원1팀·호남영업팀·충청영업팀 3개 부서에서 1위를 차지했고, 리피다운정 20mg(P004)은 온라인사업팀·강원영업팀에서 1위, 영남영업팀에서 2위, 호남영업팀에서 3위로 총 4개 부서 3위권(상위 3위 평균 비중 17.56%)에 들었습니다. 브레스온흡입액(P011)도 2개 부서 3위권(평균 15.19%)에 나타나며, 이들 제품은 특정 지역·채널에 국한되지 않고 복수 부서에서 주력 매출을 견인하는 공통 특성을 보입니다.

3. 1위 제품 판매 비중이 가장 높은 부서를 확인하고 판매 집중도 관점에서 설명하세요.
답변: 1위 제품 비중이 가장 높은 부서는 온라인사업팀(리피다운정 20mg, 28.08%)이며, 그다음으로 수도권병원2팀(프로바이오캡슐, 24.28%), 영남영업팀(글루코밸런스정, 20.64%) 순입니다. 비중이 높을수록 소수 대표 품목에 매출이 집중되어 있어 단기 실적 확대에는 유리하지만, 해당 제품의 공급 이슈나 약가·수요 변동이 생기면 부서 전체 매출 흔들림이 커질 수 있습니다.

4. 판매금액이 높은 제품을 수익성이 높다고 판단할 수 있는지와 필요한 추가 데이터를 설명하세요.
답변: 판매금액만으로는 수익성이 높다고 판단할 수 없습니다. 매출액은 단가와 수량, 할인 조건의 결과일 뿐 원가 구조와 판촉 비용을 반영하지 않기 때문입니다. 정확한 수익성 판단을 위해서는 제품별 제조·매입 원가(COGS), 할인·리베이트 및 프로모션 비용, 반품·폐기 손실, 영업 인력·물류비 등 비용 데이터가 추가로 필요합니다.
===============================================================================
*/

/*
[제출 전 확인]
[√] 부서 및 제품 기준으로 집계했다.
[√] 부서별 순위를 윈도우 함수로 계산하고 동점은 동일 순위로 처리했다.
[√] 윈도우 함수 계산 후 3위 이내 제품을 추출했다.
[√] 판매 비중의 분모는 상위 제품만이 아닌 부서 전체 판매금액이다.
[√] 출력 컬럼, 반올림 및 정렬 조건을 충족했다.
[√] 실제 지표를 근거로 해석하고 활용 조건과 한계를 설명했다.
[√] 실행 결과 또는 화면 캡처와 SQL 파일을 GitHub에 제출했다.
*/
