# Modelo relacional de origen

```mermaid
erDiagram
    departments ||..o{ job_roles : "owns"
    job_roles ||..o{ employees : "assigns"
    employees ||..o| employee_evaluations : "receives"
    departments {
        serial department_id PK
        varchar department_name UK
    }
    job_roles {
        serial role_id PK
        int department_id FK
        varchar role_name
        int job_level
        numeric base_band_min "numeric(10,2)"
        numeric base_band_max "numeric(10,2)"
    }
    employees {
        varchar employee_id PK
        int age
        varchar gender
        varchar marital_status
        int education_level
        int distance_from_home_km
        int role_id FK
        date hire_date
        int years_at_company
        int years_in_current_role
        int years_since_last_promotion
        boolean overtime
        boolean attrition
        date attrition_date
    }
    employee_evaluations {
        serial eval_id PK
        varchar employee_id FK, UK
        numeric monthly_income "numeric(10,2)"
        numeric percent_salary_hike "numeric(5,2)"
        int performance_rating
        int environment_satisfaction
        int job_satisfaction
        int work_life_balance
    }
```

La clave empresarial del rol es la combinación de departamento, nombre del rol y nivel de trabajo. Las instantáneas de evaluación son opcionales en el esquema de origen y están presentes para todos los empleados en la demostración.
