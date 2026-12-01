CREATE TEMP VIEW load_control AS
SELECT 'departments' AS metric, count(*) AS actual, 4 AS expected FROM public.stg_departments
UNION ALL SELECT 'department/role/level combinations', count(DISTINCT (department_id, role_name, job_level)), 18 FROM public.stg_job_roles
UNION ALL SELECT 'employees', count(*), 60000 FROM public.stg_employees
UNION ALL SELECT 'evaluation snapshots', count(*), 60000 FROM public.stg_employee_evaluations
UNION ALL SELECT 'active employees with exit date', count(*), 0 FROM public.stg_employees WHERE NOT attrition AND attrition_date IS NOT NULL;
TABLE load_control;
SELECT count(*) FILTER (WHERE attrition) AS exits, round(100 * avg(attrition::int), 2) AS attrition_pct
FROM public.stg_employees;
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM load_control WHERE actual <> expected)
       OR (SELECT avg(attrition::int) FROM public.stg_employees) NOT BETWEEN 0.16 AND 0.18 THEN
        RAISE EXCEPTION 'Synthetic load validation failed';
    END IF;
END
$$;
