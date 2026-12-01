-- Q1. Internal salary position and attrition
-- Business question: How does employee pay compare within the same role and level?
-- SQL techniques: partitioned AVG, PERCENT_RANK and a grouped population window.
-- Expected interpretation: the bottom quartile uses percent rank < 0.25, retaining
-- salary ties. Compare pooled attrition in the lower quartile with the other three.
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

-- Q2. Overtime and promotion stagnation
-- Business question: How do attrition and its estimated cost vary with overtime and time since promotion?
-- SQL techniques: CASE, GROUPING SETS and GROUPING subtotal markers.
-- Expected interpretation: zero is the source convention. Four or more years
-- is the highest stagnation tier. Read details and subtotals separately.
WITH profiles AS (
    SELECT overtime, CASE WHEN years_since_last_promotion = 0 THEN '0 years recorded'
                           WHEN years_since_last_promotion <= 3 THEN '1-3 years'
                           ELSE '4+ years' END AS stagnation_tier,
           attrition_flag, attrition_cost
    FROM public.fact_employee_attrition
)
SELECT CASE grouping(overtime, stagnation_tier) WHEN 3 THEN 'Overall'
             WHEN 1 THEN 'Overtime subtotal' ELSE 'Detail' END AS scope,
       overtime, stagnation_tier, count(*) AS employees, sum(attrition_flag) AS exits,
       round(100.0 * avg(attrition_flag), 2) AS attrition_pct, sum(attrition_cost) AS attrition_cost
FROM profiles
GROUP BY GROUPING SETS ((overtime, stagnation_tier), (overtime), ())
ORDER BY grouping(overtime, stagnation_tier), overtime, stagnation_tier;

-- Q3. Attrition cost by department and level
-- Business question: Where does replacement cost concentrate?
-- SQL techniques: ROLLUP with GROUPING and weighted rate via base-row counts.
-- Expected interpretation: the cost is scenario-based, and the levels shown
-- are nested within departments. Organization totals include every employee once.
SELECT CASE grouping(d.department_name, r.level_label) WHEN 3 THEN 'Overall'
             WHEN 1 THEN 'Department subtotal' ELSE 'Detail' END AS scope,
       d.department_name, r.level_label, count(*) AS employees, sum(f.attrition_flag) AS exits,
       round(100.0 * avg(f.attrition_flag), 2) AS attrition_pct, sum(f.attrition_cost) AS attrition_cost
FROM public.fact_employee_attrition AS f
JOIN public.dim_department AS d USING (department_id)
JOIN public.dim_job_role AS r USING (role_id)
GROUP BY ROLLUP(d.department_name, r.level_label)
ORDER BY grouping(d.department_name, r.level_label), d.department_name, r.level_label;

-- Q4. Three priority role ranks per department
-- Business question: Which role/level combinations have the highest exit rates and estimated cost?
-- SQL techniques: HAVING and DENSE_RANK over department after role aggregation.
-- Expected interpretation: at least 100 people per role/level. Attrition rate
-- ranks first; estimated cost breaks ties. Ties retain their shared rank.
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

-- Q5. Estimated tenure survival
-- Business question: How does estimated retention change over completed years of service?
-- SQL techniques: complete year spine, reverse cumulative SUM and Kaplan–Meier-style product.
-- Expected interpretation: exits are treated as events at recorded tenure and active
-- employees as right-censored. Year zero includes first-year exits. This is a
-- snapshot-based estimate, not a directly observed longitudinal cohort.
WITH observed AS (
    SELECT years_at_company, count(*) AS population, sum(attrition_flag) AS exits
    FROM public.fact_employee_attrition GROUP BY years_at_company
),
spine AS (
    SELECT generate_series(0, max(years_at_company)) AS years_at_company FROM observed
),
risk AS (
    SELECT s.years_at_company, coalesce(o.exits, 0) AS exits,
           sum(coalesce(o.population, 0)) OVER (ORDER BY s.years_at_company DESC
                 ROWS UNBOUNDED PRECEDING) AS at_risk
    FROM spine AS s LEFT JOIN observed AS o USING (years_at_company)
),
factors AS (
    SELECT *, 1 - exits / nullif(at_risk, 0) AS survival_factor FROM risk
),
curve AS (
    SELECT *, min(survival_factor) OVER timeline AS minimum_factor,
           sum(ln(nullif(survival_factor, 0))) OVER timeline AS log_survival
    FROM factors WINDOW timeline AS (ORDER BY years_at_company ROWS UNBOUNDED PRECEDING)
)
SELECT years_at_company, at_risk, exits,
       CASE WHEN minimum_factor = 0 THEN 0.00 ELSE round(100.0 * exp(log_survival), 2) END AS retention_pct
FROM curve ORDER BY years_at_company;

-- Q6. Satisfaction and work life balance matrix
-- Business question: How does attrition differ by overall satisfaction and work life balance?
-- SQL techniques: composite score, NTILE(4) and grouping sets for matrix and marginal rates.
-- Expected interpretation: quartile 1 is lowest. Equal scores may span quartiles;
-- employee ID gives reproducible assignment. Quartile totals have NULL balance.
WITH scored AS (
    SELECT employee_id, work_life_balance, attrition_flag,
           environment_satisfaction + job_satisfaction + work_life_balance AS satisfaction_score
    FROM public.fact_employee_attrition
),
quartiles AS (
    SELECT *, ntile(4) OVER (ORDER BY satisfaction_score, employee_id) AS satisfaction_quartile
    FROM scored
)
SELECT satisfaction_quartile, work_life_balance,
       min(satisfaction_score) AS min_score, max(satisfaction_score) AS max_score,
       count(*) AS employees, sum(attrition_flag) AS exits, round(100.0 * avg(attrition_flag), 2) AS attrition_pct
FROM quartiles
GROUP BY GROUPING SETS ((satisfaction_quartile, work_life_balance), (satisfaction_quartile))
ORDER BY satisfaction_quartile, work_life_balance NULLS LAST;

-- Q7. Pareto of estimated replacement cost
-- Business question: What share of department, role and overtime segments accounts for 80% of cost?
-- SQL techniques: grouped cost, ordered window SUM with ROWS and a threshold flag.
-- Expected interpretation: levels are pooled within normalized role titles.
-- Include the threshold-crossing row and all observed segments in the denominator.
WITH segments AS (
    SELECT d.department_name, r.role_name, f.overtime, sum(f.attrition_cost) AS attrition_cost
    FROM public.fact_employee_attrition AS f
    JOIN public.dim_department AS d USING (department_id)
    JOIN public.dim_job_role AS r USING (role_id)
    GROUP BY d.department_name, r.role_name, f.overtime
),
running AS (
    SELECT *, row_number() OVER cost_order AS cost_rank,
           sum(attrition_cost) OVER (cost_order ROWS UNBOUNDED PRECEDING) AS cumulative_cost,
           sum(attrition_cost) OVER () AS total_cost
    FROM segments WINDOW cost_order AS (ORDER BY attrition_cost DESC, department_name, role_name, overtime)
),
threshold AS (
    SELECT *, total_cost > 0 AND cumulative_cost - attrition_cost < .80 * total_cost AS in_top_80
    FROM running
)
SELECT cost_rank, department_name, role_name, overtime, attrition_cost,
       round(100.0 * cumulative_cost / nullif(total_cost, 0), 2) AS cumulative_cost_pct, in_top_80,
       count(*) FILTER (WHERE in_top_80) OVER () AS segments_for_80,
       round(100.0 * count(*) FILTER (WHERE in_top_80) OVER () / count(*) OVER (), 2) AS segment_share_pct
FROM threshold ORDER BY cost_rank;

-- Q8. Rule-based exit-risk score
-- Business question: What share of observed exits appears in the highest-scored decile?
-- SQL techniques: salary benchmark window, weighted CASE, NTILE(10) and observed label evaluation.
-- Expected interpretation: weights sum to 100. Overtime (25), below-mean pay (20),
-- environment score of 1 (25), long commute (15) and four years since promotion (15).
-- Decile 1 ranks highest. The same synthetic sample is used for evaluation.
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
