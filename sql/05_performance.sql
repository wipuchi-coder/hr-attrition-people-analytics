\set ON_ERROR_STOP on
-- PostgreSQL 16.16, 60,000 evaluations and employees, synthetic seed 42.
-- Eight-query survey medians (ms): Q1 350.647, Q8 221.373, Q4 185.124,
-- Q6 169.177, Q3 158.426, Q7 156.000, Q2 135.891, Q5 82.204.
-- A/B/C phases use one warm-up and three recorded runs per query. Counters
-- are root plan blocks from the median sample (8 KiB). H/R = shared hits and
-- reads, R/W = temp reads and writes. Timing excludes planning.
--
-- Q1 pay position       ms       shared H/R   temp R/W
--   baseline            348.825      1956/0     1615/1499
--   indexes only        302.664      1956/0     1615/1499
--   rewrite + indexes   285.880      1232/0     1615/1499
-- The star expansion reads employees and roles repeatedly. A direct payroll
-- join avoids the redundant reads. Ranking, pooled rate and final ordering
-- still need all 60,000 rows and keep their external sorts. Reduction: 18.04%.
--
-- Q4 role ranking       ms       shared H/R   temp R/W
--   baseline            163.650      1958/0       0/0
--   indexes only        173.712      1958/0       0/0
--   rewrite + indexes    40.748      1234/0       0/0
-- Multiple dimension joins work on 60,000 rows in the baseline. Aggregate
-- to 18 role keys first, then look up department and use the role multiplier
-- on exit payroll. The factor times 12 is an integer, so grouping before
-- multiplying preserves cent-level precision. Reduction: 75.10%.
--
-- Q8 risk score         ms       shared H/R   temp R/W
--   baseline            230.124      2678/0     321/322
--   indexes only        219.617      2678/0     321/322
--   rewrite + indexes   181.773      1232/0     321/322
-- The profile joins add repeated employee reads before the score windows.
-- A single keyed employee/evaluation join supplies all inputs. The role
-- benchmark sort still spills. Reduction: 21.01%.
--
-- The broad queries used sequential scans of employees and evaluations
-- in all phases. Index-only timings are not implied by the indexes-only
-- column; the three original plans and their buffer counts stayed the same
-- after indexing. Main measurements had zero shared reads on warm buffers.
-- Two-way EXCEPT ALL returned zero rows of difference for each rewrite.

-- Local demo only. VACUUM sets visibility for index-only scans in both phases.
VACUUM (ANALYZE);
BEGIN;
-- Reset just the indexes owned by this benchmark for repeatable comparisons.
DROP INDEX IF EXISTS public.hr_perf_role_attrition;
DROP INDEX IF EXISTS public.hr_perf_exits_by_role;
DROP INDEX IF EXISTS public.hr_perf_evaluation_cover;

-- BASELINE
CREATE TEMP VIEW benchmark_q1 AS
WITH pay AS (
    SELECT employee_id, role_id, monthly_income, attrition_flag,
           avg(monthly_income) OVER (PARTITION BY role_id) AS role_mean,
           percent_rank() OVER (PARTITION BY role_id ORDER BY monthly_income) AS pay_rank
    FROM public.fact_employee_attrition
),
bands AS (
    SELECT *, pay_rank < .25 AS lower_pay_quartile FROM pay
)
SELECT employee_id, role_id, monthly_income, round(role_mean, 2) AS role_mean,
       round(monthly_income - role_mean, 2) AS difference_from_role_mean,
       round((100 * pay_rank)::numeric, 2) AS role_salary_percentile, lower_pay_quartile, attrition_flag,
       round(100.0 * avg(attrition_flag) OVER (PARTITION BY lower_pay_quartile), 2) AS band_attrition_pct
FROM bands ORDER BY employee_id;

CREATE TEMP VIEW benchmark_q4 AS
WITH role_stats AS (
    SELECT d.department_name, r.role_id, r.role_name, r.job_level,
           count(*) AS employees, sum(f.attrition_flag) AS exits,
           avg(f.attrition_flag) AS attrition_rate, sum(f.attrition_cost) AS attrition_cost
    FROM public.fact_employee_attrition AS f
    JOIN public.dim_department AS d USING (department_id)
    JOIN public.dim_job_role AS r USING (role_id)
    GROUP BY d.department_name, r.role_id, r.role_name, r.job_level
    HAVING count(*) >= 100
),
ranked AS (
    SELECT *, dense_rank() OVER (
        PARTITION BY department_name ORDER BY attrition_rate DESC, attrition_cost DESC
    ) AS department_rank
    FROM role_stats
)
SELECT department_name, department_rank, role_id, role_name, job_level, employees, exits,
       round(100 * attrition_rate, 2) AS attrition_pct, attrition_cost
FROM ranked WHERE department_rank <= 3 ORDER BY department_name, department_rank, role_id;

CREATE TEMP VIEW benchmark_q8 AS
WITH profiles AS (
    SELECT f.employee_id, f.overtime, f.monthly_income, f.environment_satisfaction,
           p.distance_from_home_km, f.years_since_last_promotion, f.attrition_flag,
           avg(f.monthly_income) OVER (PARTITION BY f.role_id) AS role_mean
    FROM public.fact_employee_attrition AS f JOIN public.dim_employee_profile AS p USING (employee_id)
),
scored AS (
    SELECT employee_id, attrition_flag,
           25 * overtime::int + 20 * (monthly_income < role_mean)::int
           + 25 * (environment_satisfaction = 1)::int + 15 * (distance_from_home_km > 20)::int
           + 15 * (years_since_last_promotion >= 4)::int AS risk_score
    FROM profiles
),
ranked AS (
    SELECT *, ntile(10) OVER (ORDER BY risk_score DESC, employee_id) AS risk_decile FROM scored
),
metrics AS (
    SELECT risk_decile, count(*) AS employees, sum(attrition_flag) AS actual_exits,
           min(risk_score) AS min_score, max(risk_score) AS max_score
    FROM ranked GROUP BY risk_decile
)
SELECT risk_decile, employees, actual_exits, min_score, max_score,
       round(100.0 * actual_exits / employees, 2) AS attrition_pct,
       round(100.0 * actual_exits / nullif(sum(actual_exits) OVER (), 0), 2) AS capture_pct
FROM metrics ORDER BY risk_decile;

\o /dev/null
\echo baseline Q1 0
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q1;
\o
\echo baseline Q1 1
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q1;
\echo baseline Q1 2
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q1;
\echo baseline Q1 3
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q1;
\o /dev/null
\echo baseline Q4 0
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q4;
\o
\echo baseline Q4 1
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q4;
\echo baseline Q4 2
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q4;
\echo baseline Q4 3
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q4;
\o /dev/null
\echo baseline Q8 0
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q8;
\o
\echo baseline Q8 1
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q8;
\echo baseline Q8 2
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q8;
\echo baseline Q8 3
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q8;

-- INDEXED
CREATE INDEX hr_perf_role_attrition ON public.employees (role_id, attrition);
CREATE INDEX hr_perf_exits_by_role ON public.employees (role_id, employee_id)
    WHERE attrition = TRUE;
CREATE INDEX hr_perf_evaluation_cover ON public.employee_evaluations (employee_id)
    INCLUDE (monthly_income, environment_satisfaction, job_satisfaction, work_life_balance);
ANALYZE;
\o /dev/null
\echo indexed Q1 0
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q1;
\o
\echo indexed Q1 1
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q1;
\echo indexed Q1 2
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q1;
\echo indexed Q1 3
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q1;
\o /dev/null
\echo indexed Q4 0
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q4;
\o
\echo indexed Q4 1
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q4;
\echo indexed Q4 2
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q4;
\echo indexed Q4 3
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q4;
\o /dev/null
\echo indexed Q8 0
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q8;
\o
\echo indexed Q8 1
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q8;
\echo indexed Q8 2
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q8;
\echo indexed Q8 3
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM benchmark_q8;

-- OPTIMIZED
CREATE TEMP VIEW optimized_q1 AS
WITH pay AS (
    SELECT employee_id, role_id, monthly_income, e.attrition::int AS attrition_flag,
           avg(monthly_income) OVER (PARTITION BY role_id) AS role_mean,
           percent_rank() OVER (PARTITION BY role_id ORDER BY monthly_income) AS pay_rank
    FROM public.employees AS e JOIN public.employee_evaluations AS v USING (employee_id)
),
bands AS (
    SELECT *, pay_rank < .25 AS lower_pay_quartile FROM pay
)
SELECT employee_id, role_id, monthly_income, round(role_mean, 2) AS role_mean,
       round(monthly_income - role_mean, 2) AS difference_from_role_mean,
       round((100 * pay_rank)::numeric, 2) AS role_salary_percentile, lower_pay_quartile, attrition_flag,
       round(100.0 * avg(attrition_flag) OVER (PARTITION BY lower_pay_quartile), 2) AS band_attrition_pct
FROM bands ORDER BY employee_id;

CREATE TEMP VIEW optimized_q4 AS
WITH payroll_by_role AS (
    SELECT e.role_id, count(*) AS employees, sum(e.attrition::int) AS exits,
           avg(e.attrition::int) AS attrition_rate,
           coalesce(sum(v.monthly_income) FILTER (WHERE e.attrition), 0.00) AS exit_payroll
    FROM public.employees AS e JOIN public.employee_evaluations AS v USING (employee_id)
    GROUP BY e.role_id HAVING count(*) >= 100
),
role_stats AS (
    SELECT d.department_name, r.role_id, r.role_name, r.job_level, p.employees, p.exits,
           p.attrition_rate, round(p.exit_payroll * 12 *
               CASE WHEN r.job_level = 1 THEN 0.5 WHEN r.job_level <= 3 THEN 1.0 ELSE 1.5 END, 2) AS attrition_cost
    FROM payroll_by_role AS p
    JOIN public.dim_job_role AS r USING (role_id)
    JOIN public.dim_department AS d USING (department_id)
),
ranked AS (
    SELECT *, dense_rank() OVER (
        PARTITION BY department_name ORDER BY attrition_rate DESC, attrition_cost DESC
    ) AS department_rank
    FROM role_stats
)
SELECT department_name, department_rank, role_id, role_name, job_level, employees, exits,
       round(100 * attrition_rate, 2) AS attrition_pct, attrition_cost
FROM ranked WHERE department_rank <= 3 ORDER BY department_name, department_rank, role_id;

CREATE TEMP VIEW optimized_q8 AS
WITH profiles AS (
    SELECT employee_id, e.overtime, v.monthly_income, v.environment_satisfaction,
           e.distance_from_home_km, e.years_since_last_promotion, e.attrition::int AS attrition_flag,
           avg(v.monthly_income) OVER (PARTITION BY e.role_id) AS role_mean
    FROM public.employees AS e JOIN public.employee_evaluations AS v USING (employee_id)
),
scored AS (
    SELECT employee_id, attrition_flag,
           25 * overtime::int + 20 * (monthly_income < role_mean)::int
           + 25 * (environment_satisfaction = 1)::int + 15 * (distance_from_home_km > 20)::int
           + 15 * (years_since_last_promotion >= 4)::int AS risk_score
    FROM profiles
),
ranked AS (
    SELECT *, ntile(10) OVER (ORDER BY risk_score DESC, employee_id) AS risk_decile FROM scored
),
metrics AS (
    SELECT risk_decile, count(*) AS employees, sum(attrition_flag) AS actual_exits,
           min(risk_score) AS min_score, max(risk_score) AS max_score
    FROM ranked GROUP BY risk_decile
)
SELECT risk_decile, employees, actual_exits, min_score, max_score,
       round(100.0 * actual_exits / employees, 2) AS attrition_pct,
       round(100.0 * actual_exits / nullif(sum(actual_exits) OVER (), 0), 2) AS capture_pct
FROM metrics ORDER BY risk_decile;

\o /dev/null
\echo optimized Q1 0
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q1;
\o
\echo optimized Q1 1
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q1;
\echo optimized Q1 2
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q1;
\echo optimized Q1 3
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q1;
\o /dev/null
\echo optimized Q4 0
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q4;
\o
\echo optimized Q4 1
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q4;
\echo optimized Q4 2
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q4;
\echo optimized Q4 3
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q4;
\o /dev/null
\echo optimized Q8 0
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q8;
\o
\echo optimized Q8 1
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q8;
\echo optimized Q8 2
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q8;
\echo optimized Q8 3
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM optimized_q8;

-- Both directions are required because a rewrite could add or drop rows.
SELECT 'Q1' AS query, count(*) AS differing_rows FROM (
    (SELECT * FROM benchmark_q1 EXCEPT ALL SELECT * FROM optimized_q1)
    UNION ALL
    (SELECT * FROM optimized_q1 EXCEPT ALL SELECT * FROM benchmark_q1)
) AS differences;
SELECT 'Q4' AS query, count(*) AS differing_rows FROM (
    (SELECT * FROM benchmark_q4 EXCEPT ALL SELECT * FROM optimized_q4)
    UNION ALL
    (SELECT * FROM optimized_q4 EXCEPT ALL SELECT * FROM benchmark_q4)
) AS differences;
SELECT 'Q8' AS query, count(*) AS differing_rows FROM (
    (SELECT * FROM benchmark_q8 EXCEPT ALL SELECT * FROM optimized_q8)
    UNION ALL
    (SELECT * FROM optimized_q8 EXCEPT ALL SELECT * FROM benchmark_q8)
) AS differences;
COMMIT;

-- Separate selective probe for exit and evaluation lookups at one role.
-- Observed: nested loop and two Index Only Scans, 82 rows, zero heap fetches,
-- root shared hit/read 170/80, execution time 0.751 ms.
EXPLAIN (ANALYZE, BUFFERS)
SELECT e.employee_id, v.monthly_income, v.environment_satisfaction,
       v.job_satisfaction, v.work_life_balance
FROM public.employees AS e
JOIN public.employee_evaluations AS v USING (employee_id)
WHERE e.attrition = TRUE AND e.role_id = 18;
