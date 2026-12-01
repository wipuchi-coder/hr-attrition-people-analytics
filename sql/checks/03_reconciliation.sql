CREATE TEMP VIEW dimensional_checks AS
WITH joined AS (
    SELECT f.*, d.department_id IS NULL OR r.role_id IS NULL OR e.employee_id IS NULL AS orphan
    FROM public.fact_employee_attrition AS f
    LEFT JOIN public.dim_department AS d USING (department_id)
    LEFT JOIN public.dim_job_role AS r USING (role_id)
    LEFT JOIN public.dim_employee_profile AS e USING (employee_id)
),
source AS (
    SELECT sum(v.monthly_income) AS monthly, sum(v.annual_compensation) AS annual,
           sum(v.replacement_cost_est) FILTER (WHERE e.attrition) AS cost
    FROM public.stg_employee_evaluations AS v JOIN public.stg_employees AS e USING (employee_id)
)
SELECT 'fact rows' AS metric, count(*)::numeric AS actual, 60000::numeric AS expected FROM public.fact_employee_attrition
UNION ALL SELECT 'joined rows', count(*), 60000 FROM joined
UNION ALL SELECT 'duplicate employee keys', count(*) - count(DISTINCT employee_id), 0 FROM joined
UNION ALL SELECT 'missing dimensions', count(*) FILTER (WHERE orphan), 0 FROM joined
UNION ALL SELECT 'monthly income', sum(monthly_income), (SELECT monthly FROM source) FROM joined
UNION ALL SELECT 'annual compensation', sum(annual_compensation), (SELECT annual FROM source) FROM joined
UNION ALL SELECT 'estimated attrition cost', sum(attrition_cost), (SELECT cost FROM source) FROM joined;
TABLE dimensional_checks;
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM dimensional_checks WHERE actual IS DISTINCT FROM expected) THEN
        RAISE EXCEPTION 'Dimensional reconciliation failed';
    END IF;
END
$$;
