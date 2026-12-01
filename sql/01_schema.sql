CREATE TABLE public.departments (
    department_id serial PRIMARY KEY,
    department_name varchar NOT NULL UNIQUE
);
COMMENT ON TABLE public.departments IS 'Department reference catalog.';
COMMENT ON COLUMN public.departments.department_id IS 'Generated department key.';
COMMENT ON COLUMN public.departments.department_name IS 'Department display name from the source.';

CREATE TABLE public.job_roles (
    role_id serial PRIMARY KEY,
    department_id int NOT NULL REFERENCES public.departments(department_id),
    role_name varchar NOT NULL,
    job_level int NOT NULL CHECK (job_level BETWEEN 1 AND 5),
    base_band_min numeric(10,2) NOT NULL CHECK (base_band_min > 0 AND base_band_min <> 'NaN'::numeric),
    base_band_max numeric(10,2) NOT NULL CHECK (base_band_max >= base_band_min AND base_band_max <> 'NaN'::numeric),
    UNIQUE (department_id, role_name, job_level)
);
COMMENT ON TABLE public.job_roles IS 'One salary band per department, role and job level.';
COMMENT ON COLUMN public.job_roles.role_id IS 'Generated job role key.';
COMMENT ON COLUMN public.job_roles.department_id IS 'Department that owns the role.';
COMMENT ON COLUMN public.job_roles.role_name IS 'Source role title.';
COMMENT ON COLUMN public.job_roles.job_level IS 'Job level from one to five.';
COMMENT ON COLUMN public.job_roles.base_band_min IS 'Lower monthly base salary band.';
COMMENT ON COLUMN public.job_roles.base_band_max IS 'Upper monthly base salary band.';

CREATE TABLE public.employees (
    employee_id varchar PRIMARY KEY,
    age int NOT NULL CHECK (age BETWEEN 18 AND 70),
    gender varchar NOT NULL,
    marital_status varchar NOT NULL CHECK (marital_status IN ('Single','Married','Divorced')),
    education_level int NOT NULL CHECK (education_level BETWEEN 1 AND 5),
    distance_from_home_km int NOT NULL CHECK (distance_from_home_km >= 0),
    role_id int NOT NULL REFERENCES public.job_roles(role_id),
    hire_date date NOT NULL,
    years_at_company int NOT NULL CHECK (years_at_company >= 0),
    years_in_current_role int NOT NULL CHECK (years_in_current_role BETWEEN 0 AND years_at_company),
    years_since_last_promotion int NOT NULL CHECK (years_since_last_promotion BETWEEN 0 AND years_at_company),
    overtime boolean NOT NULL DEFAULT FALSE,
    attrition boolean NOT NULL DEFAULT FALSE,
    attrition_date date CHECK (attrition_date IS NULL OR (attrition AND attrition_date >= hire_date))
);
COMMENT ON TABLE public.employees IS 'One employee and their employment status in the observation snapshot.';
COMMENT ON COLUMN public.employees.employee_id IS 'Source employee identifier.';
COMMENT ON COLUMN public.employees.age IS 'Age in years at observation.';
COMMENT ON COLUMN public.employees.gender IS 'Source gender label before text cleaning.';
COMMENT ON COLUMN public.employees.marital_status IS 'Source marital status.';
COMMENT ON COLUMN public.employees.education_level IS 'Education scale from one to five.';
COMMENT ON COLUMN public.employees.distance_from_home_km IS 'Commute distance in kilometers.';
COMMENT ON COLUMN public.employees.role_id IS 'Job role and level in the snapshot.';
COMMENT ON COLUMN public.employees.hire_date IS 'Hire date; imputed when absent in the public flat file.';
COMMENT ON COLUMN public.employees.years_at_company IS 'Completed years of service.';
COMMENT ON COLUMN public.employees.years_in_current_role IS 'Completed years in the current job role.';
COMMENT ON COLUMN public.employees.years_since_last_promotion IS 'Years since the recorded promotion or zero per source convention.';
COMMENT ON COLUMN public.employees.overtime IS 'Whether overtime is recorded.';
COMMENT ON COLUMN public.employees.attrition IS 'Whether the employee left during the source observation period.';
COMMENT ON COLUMN public.employees.attrition_date IS 'Known exit date; absent for active employees and when unavailable.';

CREATE TABLE public.employee_evaluations (
    eval_id serial PRIMARY KEY,
    employee_id varchar NOT NULL UNIQUE REFERENCES public.employees(employee_id),
    monthly_income numeric(10,2) NOT NULL CHECK (monthly_income > 0 AND monthly_income <> 'NaN'::numeric),
    percent_salary_hike numeric(5,2) NOT NULL CHECK (percent_salary_hike >= 0 AND percent_salary_hike <> 'NaN'::numeric),
    performance_rating int NOT NULL CHECK (performance_rating BETWEEN 1 AND 4),
    environment_satisfaction int NOT NULL CHECK (environment_satisfaction BETWEEN 1 AND 4),
    job_satisfaction int NOT NULL CHECK (job_satisfaction BETWEEN 1 AND 4),
    work_life_balance int NOT NULL CHECK (work_life_balance BETWEEN 1 AND 4)
);
COMMENT ON TABLE public.employee_evaluations IS 'One compensation and satisfaction snapshot per employee.';
COMMENT ON COLUMN public.employee_evaluations.eval_id IS 'Generated evaluation key.';
COMMENT ON COLUMN public.employee_evaluations.employee_id IS 'Employee associated with the evaluation.';
COMMENT ON COLUMN public.employee_evaluations.monthly_income IS 'Monthly income in reporting currency units.';
COMMENT ON COLUMN public.employee_evaluations.percent_salary_hike IS 'Most recent salary increase in percentage points.';
COMMENT ON COLUMN public.employee_evaluations.performance_rating IS 'Performance rating from one to four.';
COMMENT ON COLUMN public.employee_evaluations.environment_satisfaction IS 'Environmental satisfaction from one to four.';
COMMENT ON COLUMN public.employee_evaluations.job_satisfaction IS 'Job satisfaction from one to four.';
COMMENT ON COLUMN public.employee_evaluations.work_life_balance IS 'Work life balance rating from one to four.';
