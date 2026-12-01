> 🌐 **Language / Idioma:** [🇪🇸 Español](README.md) | [🇺🇸 English](README.en.md)

# HR Employee Attrition & Compensation Equity Analytics

A PostgreSQL 16 portfolio project inspired by the public [IBM HR Analytics Employee Attrition dataset](https://www.kaggle.com/datasets/pavansubhasht/ibm-hr-analytics-attrition-dataset). It examines internal pay position, employee exits, and scenario-based replacement costs across departments and roles. The reproducible demo uses 60,000 synthetic employee records generated with seed 42.

## Business problem and architecture

People analytics teams need to separate headcount, rates and financial exposure when deciding where to investigate retention issues. The Python loader writes a flat CSV or seeded simulation to four relational tables in one COPY transaction. Staging cleans role and profile text, defines tenure and age bands, annualizes compensation, and applies a transparent replacement-cost multiplier. Analytical views expose one fact row per employee with an evaluation snapshot.

```mermaid
erDiagram
    dim_department ||..o{ fact_employee_attrition : "reports"
    dim_job_role ||..o{ fact_employee_attrition : "classifies"
    dim_employee_profile ||..o| fact_employee_attrition : "describes"

    dim_department {
        int department_id PK
        text department_name
    }
    dim_job_role {
        int role_id PK
        int department_id FK
        text role_name
        int job_level
        text level_label
        numeric base_band_min
        numeric base_band_max
    }
    dim_employee_profile {
        varchar employee_id PK
        int age
        text age_group
        text gender
        varchar marital_status
        int education_level
        int distance_from_home_km
        text commute_tier
        date hire_date
    }
    fact_employee_attrition {
        varchar employee_id PK, FK
        int department_id FK
        int role_id FK
        int years_at_company
        text tenure_band
        int years_since_last_promotion
        boolean overtime
        numeric monthly_income
        numeric annual_compensation
        numeric percent_salary_hike
        int performance_rating
        int environment_satisfaction
        int job_satisfaction
        int work_life_balance
        boolean attrition
        int attrition_flag
        numeric replacement_cost_est
        numeric attrition_cost
    }
```

The diagram shows logical keys for the analytical views. Physical constraints live in the [relational model](docs/erd.en.md). In BI, use the fact's department and role keys for their respective dimensions. Annual compensation is monthly income times 12. Estimated replacement cost uses 0.5× annual compensation at level 1, 1.0× at levels 2–3, and 1.5× at levels 4–5. Attrition cost applies that estimate to exits only. It is not a recorded expense.

## Data reconciliation

| PostgreSQL control | Verified result |
| --- | ---: |
| Departments / role-level combinations | 4 / 18 |
| Employees / evaluations | 60,000 / 60,000 |
| Fact rows before and after dimension joins | 60,000 / 60,000 |
| Duplicate employees or missing dimensions | 0 |
| Monthly income, staging and fact | 385,348,665.65 each |
| Annualized compensation, staging and fact | 4,624,183,987.80 each |
| Estimated attrition cost, staging and fact | 674,949,682.74 each |
| Exits | 9,741 (16.24%) |

Monetary results use the simulation's reporting units. The [load](sql/checks/02_mock_counts.sql) and [dimensional](sql/checks/03_reconciliation.sql) checks raise a PostgreSQL exception on a failed control.

## Key findings

| Analysis | Observed result from the simulation |
| --- | --- |
| Q1 · Internal pay position | Lower-quartile pay within role corresponded to 17.50% attrition versus 15.81% elsewhere. |
| Q2 · Overtime and promotion | At 4+ years since promotion, attrition was 27.44% with overtime versus 17.13% without it. |
| Q3 · Department cost | R&D had the highest estimated replacement cost, 206,510,436.78 across 3,310 exits. |
| Q4 · Role ranking | HR Specialist level 1 led its department at 17.55% attrition. Level 2 had a higher estimated replacement cost of 55,659,402.72. |
| Q5 · Tenure survival | The snapshot estimate was 88.44% at year 5 and 78.72% at year 10. |
| Q6 · Satisfaction and balance | The lowest satisfaction quartile had 19.24% attrition versus 14.27% in the highest. |
| Q7 · Cost Pareto | 13 of 22 segments (59.09%) accounted for 80.91% of estimated cost. |
| Q8 · Risk scoring | The highest-scored decile captured 17.22% of exits and had a 27.95% attrition rate. |

See [the eight measured outputs](docs/insights_summary.en.md) and [query definitions](sql/04_business_queries.sql). Peer pay rank does not establish discrimination or cause. The survival estimate treats observed tenure as elapsed time to exit or censoring, and the risk score is evaluated in-sample. These synthetic results support portfolio analysis and do not validate employment decisions.

## SQL performance tuning

The eight-query survey selected Q1, Q8 and Q4. The table reports medians of three measured runs per phase after one warm-up on PostgreSQL 16.16.

| Query | Baseline | Original + indexes | Rewrite + indexes | Reduction |
| --- | ---: | ---: | ---: | ---: |
| Q1 · Pay position | 348.825 ms | 302.664 ms | 285.880 ms | 18.04% |
| Q4 · Role ranking | 163.650 ms | 173.712 ms | 40.748 ms | 75.10% |
| Q8 · Exit risk | 230.124 ms | 219.617 ms | 181.773 ms | 21.01% |

Broad queries retained sequential scans of both employee and evaluation tables. Indexes alone left the original plans and buffer counts unchanged. The rewrites removed redundant reads; Q4 also moved the dimension joins after role aggregation. The benchmark recorded zero shared blocks read on a warm cache. A separate selective probe used the partial employee index and covering evaluation index with zero heap fetches. The [benchmark script](sql/05_performance.sql) records actual buffers and checks equivalent results with two-way `EXCEPT ALL`. It recreates only its own three indexes on the local demo.

## Quickstart (3 commands)

Use Docker Compose v2 and Python 3 with venv on Linux, macOS, or WSL. Run from the repository root with a fresh project volume:

```sh
docker compose up -d --wait
sh scripts/bootstrap.sh
docker compose exec -T db psql -X -U people -d people -v ON_ERROR_STOP=1 -f - < sql/04_business_queries.sql
```

Bootstrap installs psycopg, applies the schema, loads mock data, and creates staging and analytics views. PostgreSQL binds to `127.0.0.1:5436`. Export `POSTGRES_PORT` and `POSTGRES_PASSWORD` if you override the defaults. `docker compose down` stops the service and preserves the named volume.

To run the demo controls and benchmark:

```sh
for file in sql/checks/02_mock_counts.sql sql/checks/03_reconciliation.sql sql/05_performance.sql; do
  docker compose exec -T db psql -X -U people -d people -v ON_ERROR_STOP=1 -f - < "$file" || break
done
```

### Import the public CSV

Apply the schema on a fresh database and install `requirements.txt`. Place the UTF-8 IBM-style CSV in `data/raw/`, then run `python scripts/load_data.py --csv` or pass a path with `--csv PATH`. The importer uses the public headers, derives role-level bands from observed minimum and maximum income, and derives missing hire dates from completed tenure and the reference date. Those bands are sample bounds rather than employer policy. The optional ISO date columns `HireDate` and `AttritionDate` retain dates when supplied. Use `--snapshot-date YYYY-MM-DD` to set the reference date for imputation. Apply staging and dimensional SQL after the import. Raw records are excluded from Git.
