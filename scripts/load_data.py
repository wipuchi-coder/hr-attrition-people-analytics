"""Load a seeded HR snapshot or a flat IBM HR Analytics CSV with PostgreSQL COPY."""

import argparse
import csv
import os
from datetime import date, timedelta
from decimal import Decimal
from pathlib import Path
from random import Random

import psycopg
from psycopg import sql

RAW = Path(__file__).resolve().parents[1] / "data" / "raw"
DEFAULT_SNAPSHOT = date(2025, 12, 31)
FIELDS = {
    "departments": "department_id department_name".split(),
    "job_roles": "role_id department_id role_name job_level base_band_min base_band_max".split(),
    "employees": """employee_id age gender marital_status education_level distance_from_home_km role_id
        hire_date years_at_company years_in_current_role years_since_last_promotion overtime attrition attrition_date""".split(),
    "employee_evaluations": """employee_id monthly_income percent_salary_hike performance_rating
        environment_satisfaction job_satisfaction work_life_balance""".split(),
}
ROLES = {
    "Research & Development": (
        ("Laboratory Technician", 1), ("Research Scientist", 1), ("Research Scientist", 2),
        ("Research Scientist", 3), ("Research Director", 4), ("Research Director", 5),
    ),
    "Sales": (("Sales Representative", 1), ("Sales Executive", 2), ("Sales Executive", 3),
              ("Sales Manager", 4), ("Sales Manager", 5)),
    "Human Resources": (("HR Specialist", 1), ("HR Specialist", 2), ("HR Manager", 4)),
    "Operations": (("Operations Analyst", 1), ("Operations Analyst", 2), ("Operations Lead", 3), ("Operations Director", 5)),
}
SALARY_MIN = {1: 2_600, 2: 4_300, 3: 6_900, 4: 10_200, 5: 15_000}


def yes_no(value, field):
    if value not in ("Yes", "No"):
        raise ValueError(f"{field} must be Yes or No")
    return value == "Yes"


def mock(seed, snapshot):
    rng = Random(seed)
    rows = {table: [] for table in FIELDS}
    role_profiles = []
    for department_id, (department, roles) in enumerate(ROLES.items(), start=1):
        rows["departments"].append((department_id, department))
        for title, level in roles:
            role_id = len(role_profiles) + 1
            low = 100 * (SALARY_MIN[level] + 115 * department_id)
            high = int(low * 1.65)
            source_title = f" {title.upper()} " if role_id % 3 == 0 else title
            rows["job_roles"].append((role_id, department_id, source_title, level,
                                      Decimal(low).scaleb(-2), Decimal(high).scaleb(-2)))
            role_profiles.append((role_id, level, low, high))
    weights = [ {1: 19, 2: 15, 3: 9, 4: 5, 5: 2}[profile[1]] for profile in role_profiles ]
    for n in range(60_000):
        employee_id = f"E{n:06d}"
        role_id, level, low, high = rng.choices(role_profiles, weights=weights)[0]
        age = min(70, max(18, round(rng.gauss(32 + 3 * level, 8))))
        max_years = min(30, age - 18)
        tenure = min(max_years, int(rng.expovariate(1 / (4 + 2 * level))))
        years_in_role = rng.randrange(tenure + 1)
        since_promotion = rng.randrange(tenure + 1)
        distance = rng.randrange(1, 31)
        overtime = rng.random() < (0.32 if level <= 2 else .24)
        environment = rng.choices((1, 2, 3, 4), (21, 20, 31, 28))[0]
        satisfaction = rng.choices((1, 2, 3, 4), (18, 22, 31, 29))[0]
        balance = rng.choices((1, 2, 3, 4), (14, 27, 39, 20) if overtime else (6, 19, 52, 23))[0]
        pay_position = rng.betavariate(2.3, 2.4)
        salary = Decimal(low + int(pay_position * (high - low))).scaleb(-2)
        risk = (.038 + .097 * overtime + .087 * (environment == 1)
                + .046 * (distance > 20) + .047 * (level <= 2)
                + .060 * (since_promotion >= 4) + .032 * (pay_position < .27)
                + .013 * (balance == 1))
        attrition = rng.random() < risk
        cutoff = snapshot - timedelta(days=rng.randrange(366)) if attrition else snapshot
        hire = cutoff.replace(year=cutoff.year - tenure, day=28 if cutoff.month == 2 and cutoff.day == 29 else cutoff.day)
        gender = rng.choices(("Female", "Male", "Nonbinary"), (43, 55, 2))[0]
        if n % 7 == 0:
            gender = f" {gender.lower()} "
        marital = rng.choices(("Single", "Married", "Divorced"), (35, 50, 15))[0]
        education = rng.choices((1, 2, 3, 4, 5), (8, 20, 36, 30, 6))[0]
        rows["employees"].append((employee_id, age, gender, marital, education, distance, role_id, hire,
                                  tenure, years_in_role, since_promotion, overtime, attrition,
                                  cutoff if attrition else None))
        rows["employee_evaluations"].append((employee_id, salary, rng.randint(11, 25),
                                             rng.choices((2, 3, 4), (3, 83, 14))[0],
                                             environment, satisfaction, balance))
    return rows


def csv_rows(path, snapshot):
    required = set("""EmployeeNumber Age Gender MaritalStatus Education DistanceFromHome Department JobRole
        JobLevel YearsAtCompany YearsInCurrentRole YearsSinceLastPromotion OverTime Attrition MonthlyIncome
        PercentSalaryHike PerformanceRating EnvironmentSatisfaction JobSatisfaction WorkLifeBalance""".split())
    with path.open(encoding="utf-8-sig", newline="") as source:
        reader = csv.DictReader(source, strict=True)
        missing = required - set(reader.fieldnames or ())
        if missing:
            raise ValueError(f"Missing columns: {', '.join(sorted(missing))}")
        raw = []
        for row in reader:
            if None in row or any(row[column] is None for column in required):
                raise ValueError(f"Malformed CSV row {reader.line_num}")
            raw.append({key: value.strip() if value is not None else "" for key, value in row.items()})

    rows = {table: [] for table in FIELDS}
    departments = {name: n for n, name in enumerate(sorted({r["Department"] for r in raw}), 1)}
    rows["departments"] = [(key, name) for name, key in departments.items()]
    bands = {}
    for row in raw:
        key = (row["Department"], row["JobRole"], int(row["JobLevel"]))
        salary = Decimal(row["MonthlyIncome"])
        if not salary.is_finite() or salary <= 0:
            raise ValueError("MonthlyIncome must be finite and positive")
        low, high = bands.get(key, (salary, salary))
        bands[key] = min(salary, low), max(salary, high)
    role_ids = {key: n for n, key in enumerate(sorted(bands), 1)}
    for (department, title, level), key in role_ids.items():
        rows["job_roles"].append((key, departments[department], title, level, *bands[(department, title, level)]))
    for r in raw:
        role = role_ids[(r["Department"], r["JobRole"], int(r["JobLevel"]))]
        tenure = int(r["YearsAtCompany"])
        attrition = yes_no(r["Attrition"], "Attrition")
        exit_date = date.fromisoformat(r["AttritionDate"]) if r.get("AttritionDate") else None
        reference = exit_date or snapshot
        hire = (date.fromisoformat(r["HireDate"]) if r.get("HireDate") else
                reference.replace(year=reference.year - tenure,
                                  day=28 if reference.month == 2 and reference.day == 29 else reference.day))
        rows["employees"].append((r["EmployeeNumber"], r["Age"], r["Gender"], r["MaritalStatus"],
                                  r["Education"], r["DistanceFromHome"], role, hire, tenure,
                                  r["YearsInCurrentRole"], r["YearsSinceLastPromotion"],
                                  yes_no(r["OverTime"], "OverTime"), attrition, exit_date))
        rows["employee_evaluations"].append((r["EmployeeNumber"], r["MonthlyIncome"], r["PercentSalaryHike"],
                                             r["PerformanceRating"], r["EnvironmentSatisfaction"],
                                             r["JobSatisfaction"], r["WorkLifeBalance"]))
    if not raw:
        raise ValueError("The CSV has no employee rows")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--mock", action="store_true", help="Generate the default synthetic snapshot")
    mode.add_argument("--csv", nargs="?", type=Path, const=RAW, help="Load a flat CSV or the only CSV in data/raw")
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--snapshot-date", type=date.fromisoformat, default=DEFAULT_SNAPSHOT)
    args = parser.parse_args()
    dsn = os.getenv("DATABASE_URL") or psycopg.conninfo.make_conninfo(
        host="127.0.0.1", port=os.getenv("POSTGRES_PORT", "5436"), dbname="people",
        user="people", password=os.getenv("POSTGRES_PASSWORD", "people_local"), connect_timeout=5,
    )
    try:
        path = args.csv
        if path is not None and path.is_dir():
            choices = [p for p in path.iterdir() if p.is_file() and p.suffix.lower() == ".csv"]
            if len(choices) != 1:
                parser.error(f"Expected one CSV in {path}; pass --csv PATH.")
            path = choices[0]
        rows = mock(args.seed, args.snapshot_date) if path is None else csv_rows(path, args.snapshot_date)
        counts = {}
        with psycopg.connect(dsn) as conn, conn.cursor() as cursor:
            for table, fields in FIELDS.items():
                statement = sql.SQL("COPY {} ({}) FROM STDIN").format(
                    sql.Identifier("public", table), sql.SQL(", ").join(map(sql.Identifier, fields)))
                with cursor.copy(statement) as copy:
                    for row in rows[table]:
                        copy.write_row(row)
                counts[table] = cursor.rowcount
            # COPY supplies the reference keys, so advance their generators after a load.
            cursor.execute("SELECT setval(pg_get_serial_sequence('public.departments', 'department_id'), max(department_id)) FROM public.departments")
            cursor.execute("SELECT setval(pg_get_serial_sequence('public.job_roles', 'role_id'), max(role_id)) FROM public.job_roles")
    except (psycopg.Error, OSError, ValueError, csv.Error, ArithmeticError) as exc:
        parser.exit(1, f"Load failed: {exc}\n")
    for table, count in counts.items():
        print(f"{table}: {count:,}")


if __name__ == "__main__":
    main()
