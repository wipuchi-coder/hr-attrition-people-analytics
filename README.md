> 🌐 **Idioma / Language:** [🇪🇸 Español](README.md) | [🇺🇸 English](README.en.md)

# Análisis de rotación de personal y equidad salarial

Un proyecto de portafolio en PostgreSQL 16 inspirado en el [conjunto de datos público de rotación de personal de IBM HR Analytics](https://www.kaggle.com/datasets/pavansubhasht/ibm-hr-analytics-attrition-dataset). Examina la posición salarial interna, las salidas de los empleados y los costos de reemplazo basados ​​en escenarios en todos los departamentos y funciones. La demostración reproducible utiliza 60,000 registros de empleados sintéticos generados con la semilla 42.

## Problema empresarial y arquitectura.

Los equipos de análisis de personas necesitan distinguir el número de empleados, las tasas y la exposición financiera a la hora de decidir dónde investigar los problemas de retención. El cargador Python escribe un CSV plano o una simulación inicializada en cuatro tablas relacionales en una transacción COPY. La capa de preparación limpia el texto del rol y del perfil, define la antigüedad y los rangos de edad, anualiza la compensación y aplica un multiplicador de costo de reemplazo transparente. Las vistas analíticas exponen una fila de hechos por empleado con una evaluación de referencia.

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

El diagrama muestra claves lógicas para las vistas analíticas. Las restricciones físicas están definidas en el [modelo relacional](docs/erd.md). En BI, utilice las claves de departamento y puesto de la tabla de hechos para sus respectivas dimensiones. La compensación anual es el ingreso mensual multiplicado por 12. El costo de reemplazo estimado utiliza 0,5 veces la remuneración anual en el nivel 1, 1,0 veces en los niveles 2–3 y 1,5 veces en los niveles 4–5. El costo de rotación aplica esa estimación solo a las salidas. No es un gasto registrado.

## Conciliación de datos

|Control PostgreSQL|Resultado verificado|
| --- | ---: |
|Combinaciones de departamentos/niveles de roles| 4 / 18 |
|Empleados / evaluaciones| 60,000 / 60,000 |
|Filas de hechos antes y después de la unión de dimensiones| 60,000 / 60,000 |
|Empleados duplicados o dimensiones faltantes| 0 |
|Ingresos mensuales en preparación y tabla de hechos|385,348,665.65 cada uno|
|Compensación anualizada en preparación y tabla de hechos|4,624,183,987.80 cada uno|
|Costo estimado de rotación en preparación y tabla de hechos|674,949,682.74 cada uno|
|Salidas| 9,741 (16.24%) |

Los resultados monetarios utilizan las unidades de informes de la simulación. Las comprobaciones [carga](sql/checks/02_mock_counts.sql) y [dimensional](sql/checks/03_reconciliation.sql) generan una excepción PostgreSQL en un control fallido.

## Hallazgos clave

|Análisis|Resultado observado en la simulación|
| --- | --- |
| Q1 · Posición salarial interna | El cuartil salarial inferior dentro de cada puesto registró 17.50% de rotación frente a 15.81% en el resto. |
| Q2 · Horas extras y ascensos | Con cuatro o más años desde el último ascenso, la rotación fue 27.44% con horas extras frente a 17.13% sin ellas. |
| Q3 · Costo por departamento | I+D registró el mayor costo estimado de reemplazo, 206,510,436.78 en 3,310 salidas. |
| Q4 · Clasificación de puestos | Especialista de Recursos Humanos, nivel 1, lideró su departamento con 17.55% de rotación. El nivel 2 tuvo un costo estimado mayor, de 55,659,402.72. |
| Q5 · Supervivencia según antigüedad | La retención estimada fue 88.44% en el año 5 y 78.72% en el año 10. |
|Q6 · Satisfacción y equilibrio|El cuartil de satisfacción más bajo tuvo un 19.24% de rotación frente al 14.27% en el más alto.|
| Q7 · Pareto de costos | 13 de 22 segmentos (59.09%) concentraron 80.91% del costo estimado. |
| Q8 · Puntuación de riesgo | El decil superior capturó 17.22% de las salidas y registró 27.95% de rotación. |

Consulte [las ocho salidas medidas](docs/insights_summary.md) y [definiciones de consulta](sql/04_business_queries.sql). El rango de pago entre pares no establece discriminación ni causa. La estimación de supervivencia trata la permanencia observada como el tiempo transcurrido hasta la salida o la censura, y la puntuación de riesgo se evalúa dentro de la muestra. Estos resultados sintéticos respaldan el análisis de cartera y no validan las decisiones laborales.

## Ajuste de rendimiento SQL

La evaluación inicial de ocho consultas seleccionó Q1, Q8 y Q4. La tabla presenta la mediana de tres ejecuciones medidas por fase después de un calentamiento en PostgreSQL 16.16.

|Consulta|Base|Consulta original + índices|Consulta reescrita + índices|Reducción|
| --- | ---: | ---: | ---: | ---: |
|Q1 · Posición salarial| 348.825 ms | 302.664 ms | 285.880 ms | 18.04% |
|Q4 · Clasificación de roles| 163.650 ms | 173.712 ms | 40.748 ms | 75.10% |
|Q8 · Riesgo de salida| 230.124 ms | 219.617 ms | 181.773 ms | 21.01% |

Las consultas amplias retuvieron escaneos secuenciales de las tablas de evaluación y de empleados. Los índices por sí solos dejaron sin cambios los planes originales y los recuentos de búferes. Las reescrituras eliminaron lecturas redundantes; Q4 también movió las uniones de dimensiones después de la agregación de roles. El benchmark registró cero bloques compartidos leídos en un caché precalentada. Una consulta selectiva separada utilizó el índice parcial de empleados y el índice de cobertura de evaluaciones con cero accesos a la tabla. El [script de referencia](sql/05_performance.sql) registra los búferes reales y verifica resultados equivalentes con `EXCEPT ALL` bidireccional. Recrea sólo sus propios tres índices en la demostración local.

## Inicio rápido (3 comandos)

Utilice Docker Compose v2 y Python 3 con venv en Linux, macOS o WSL. Ejecute desde la raíz del repositorio con un volumen de proyecto nuevo:

```sh
docker compose up -d --wait
sh scripts/bootstrap.sh
docker compose exec -T db psql -X -U people -d people -v ON_ERROR_STOP=1 -f - < sql/04_business_queries.sql
```

Bootstrap instala psycopg, aplica el esquema, carga datos simulados y crea vistas de preparación y análisis. PostgreSQL escucha en `127.0.0.1:5436`. Exporte `POSTGRES_PORT` y `POSTGRES_PASSWORD` si anula los valores predeterminados. `docker compose down` detiene el servicio y conserva el volumen nombrado.

Para ejecutar los controles de demostración y el benchmark:

```sh
for file in sql/checks/02_mock_counts.sql sql/checks/03_reconciliation.sql sql/05_performance.sql; do
  docker compose exec -T db psql -X -U people -d people -v ON_ERROR_STOP=1 -f - < "$file" || break
done
```

### Importar el archivo CSV público

Aplique el esquema en una base de datos nueva e instale `requirements.txt`. Coloque el CSV estilo UTF-8 IBM en `data/raw/`, luego ejecute `python scripts/load_data.py --csv` o pase una ruta con `--csv PATH`. El importador utiliza los encabezados públicos, deriva bandas de niveles de roles a partir de los ingresos mínimos y máximos observados y deriva las fechas de contratación faltantes de la antigüedad completa y la fecha de referencia. Esas bandas son límites de muestra más que una política del empleador. Las columnas de fecha ISO opcionales `HireDate` y `AttritionDate` conservan las fechas cuando se suministran. Utilice `--snapshot-date YYYY-MM-DD` para establecer la fecha de referencia para la imputación. Aplique después los scripts SQL de preparación y del modelo dimensional después de la importación. Los registros originales están excluidos de Git.
