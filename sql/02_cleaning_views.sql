CREATE OR REPLACE VIEW public.stg_departments AS
SELECT department_id, initcap(trim(department_name)) AS department_name
FROM public.departments;

CREATE OR REPLACE VIEW public.stg_job_roles AS
SELECT role_id, department_id, initcap(trim(role_name)) AS role_name,
       job_level, base_band_min, base_band_max
FROM public.job_roles;

CREATE OR REPLACE VIEW public.stg_employees AS
SELECT employee_id, age, initcap(trim(gender)) AS gender, marital_status, education_level,
       distance_from_home_km, role_id, hire_date, years_at_company, years_in_current_role,
       years_since_last_promotion, overtime, attrition, attrition_date,
       CASE WHEN age <= 25 THEN '18-25' WHEN age <= 35 THEN '26-35'
            WHEN age <= 45 THEN '36-45' WHEN age <= 55 THEN '46-55' ELSE '56+' END AS age_group,
       CASE WHEN years_at_company <= 2 THEN '0-2 yrs' WHEN years_at_company <= 5 THEN '3-5 yrs'
            WHEN years_at_company <= 10 THEN '6-10 yrs' ELSE '10+ yrs' END AS tenure_band
FROM public.employees;

CREATE OR REPLACE VIEW public.stg_employee_evaluations AS
SELECT v.eval_id, v.employee_id, v.monthly_income, v.percent_salary_hike, v.performance_rating,
       v.environment_satisfaction, v.job_satisfaction, v.work_life_balance,
       v.monthly_income * 12 AS annual_compensation,
       round(v.monthly_income * 12 * CASE WHEN r.job_level = 1 THEN 0.5
             WHEN r.job_level <= 3 THEN 1.0 ELSE 1.5 END, 2) AS replacement_cost_est
FROM public.employee_evaluations AS v
JOIN public.stg_employees AS e USING (employee_id)
JOIN public.stg_job_roles AS r USING (role_id);
