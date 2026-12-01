CREATE OR REPLACE VIEW public.dim_department AS
SELECT department_id, department_name FROM public.stg_departments;

CREATE OR REPLACE VIEW public.dim_job_role AS
SELECT role_id, department_id, role_name, job_level,
       CASE job_level WHEN 1 THEN 'Junior' WHEN 2 THEN 'Mid' WHEN 3 THEN 'Senior'
            WHEN 4 THEN 'Lead' WHEN 5 THEN 'Executive' END AS level_label,
       base_band_min, base_band_max
FROM public.stg_job_roles;

CREATE OR REPLACE VIEW public.dim_employee_profile AS
SELECT employee_id, age, age_group, gender, marital_status, education_level, distance_from_home_km,
       CASE WHEN distance_from_home_km <= 10 THEN 'Local <= 10km'
            WHEN distance_from_home_km <= 20 THEN 'Medium 11-20km'
            ELSE 'Long > 20km' END AS commute_tier,
       hire_date
FROM public.stg_employees;

CREATE OR REPLACE VIEW public.fact_employee_attrition AS
SELECT e.employee_id, r.department_id, e.role_id, e.years_at_company, e.tenure_band,
       e.years_since_last_promotion, e.overtime, v.monthly_income, v.annual_compensation,
       v.percent_salary_hike, v.performance_rating, v.environment_satisfaction, v.job_satisfaction,
       v.work_life_balance, e.attrition, e.attrition::int AS attrition_flag, v.replacement_cost_est,
       CASE WHEN e.attrition THEN v.replacement_cost_est ELSE 0.00 END AS attrition_cost
FROM public.stg_employees AS e
JOIN public.stg_job_roles AS r USING (role_id)
JOIN public.stg_employee_evaluations AS v USING (employee_id);

COMMENT ON VIEW public.fact_employee_attrition IS 'One employee with a compensation snapshot per row.';
COMMENT ON COLUMN public.fact_employee_attrition.attrition_cost IS 'Scenario replacement cost for observed exits. This is not booked expenditure.';
COMMENT ON COLUMN public.fact_employee_attrition.annual_compensation IS 'Monthly income annualized by multiplying by 12.';
