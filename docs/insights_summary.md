# Hallazgos del análisis de personas a partir de la instantánea sintética

PostgreSQL 16.16, semilla 42, 60,000 registros de empleados, 9,741 salidas. Los montos están en las unidades monetarias de la demostración. El costo de reemplazo es una estimación basada en un escenario basada en el salario anualizado y el nivel de trabajo. Esta simulación no mide la fuerza laboral de IBM.

|Consulta|Salida medida|Interpretación|
| --- | --- | --- |
| Q1 · Posición salarial interna | El cuartil salarial inferior dentro de cada puesto registró 17.50% de rotación (15,004 empleados), frente a 15.81% entre los otros 44,996. | Es una señal descriptiva. No demuestra inequidad salarial ni causalidad. |
|Q2 · Horas extras y estancamiento|Con al menos cuatro años desde la promoción, los empleados que realizaron horas extras tuvieron un 27.44% de rotación (1,474 de 5,372), en comparación con el 17.13% sin horas extras.|La comparación considera poblaciones expuestas dentro de un nivel. El generador asocia horas extras y estancamiento con riesgo de salida.|
| Q3 · Costo por departamento | I+D registró el mayor subtotal de costo estimado de reemplazo, 206,510,436.78, con 3,310 salidas. El costo total de la organización fue 674,949,682.74. | Una plantilla mayor, más salidas y salarios más altos pueden elevar el costo estimado. |
| Q4 · Puestos prioritarios | Especialista de Recursos Humanos, nivel 1, lideró su departamento con 17.55% de rotación (986 de 5,618) y un costo estimado de 22,942,931.70. El nivel 2 fue segundo con 17.48% y un costo mayor, 55,659,402.72. | La clasificación prioriza la tasa de salida y usa el costo para desempatar. |
| Q5 · Supervivencia según antigüedad | La retención estimada fue 88.44% en el año 5 y 78.72% en el año 10 (14,485 personas en riesgo). El año cero incluye 1,269 salidas y comienza en 97.89%. | La aproximación asigna salidas y censura por la derecha a años completos de antigüedad observada. No sigue una cohorte real de contratación. |
| Q6 · Satisfacción y equilibrio | La rotación fue 19.24% en el cuartil de satisfacción más bajo y 14.27% en el más alto, con 15,000 empleados por cuartil. | Cada cuartil se desglosa por equilibrio entre vida laboral y personal. Las puntuaciones empatadas pueden caer en cuartiles distintos. |
| Q7 · Pareto de costos | 13 de 22 segmentos (59.09%) concentraron 80.91% del costo. El mayor fue el de científicos de investigación de I+D sin horas extras, con 63,496,253.58. | Los segmentos agrupan niveles por nombre de puesto normalizado. Se incluye el segmento que supera el umbral. |
| Q8 · Riesgo de salida | El decil superior incluyó 1,677 salidas entre 6,000 empleados: 27.95% de rotación y 17.22% de captura de todas las salidas. | La puntuación excluye el resultado y los datos demográficos. Su rendimiento procede de la misma muestra sintética y no valida decisiones laborales individuales. |

## Verificaciones cruzadas

- Q1 devolvió 60,000 empleados distintos y concilió los ingresos mensuales a **385,348,665.65**. La remuneración anualizada fue de **4,624,183,987.80**.
- Q2, Q3 y Q7 conciliaron **674,949,682.74** en el coste estimado. Q1, Q2, Q3, Q5, las filas marginales de Q6 y Q8 conciliaron **9,741 salidas**.
- La estimación de supervivencia no fue creciente. Cada subtotal del cuartil Q6 tenía 15,000 empleados. Q8 produjo diez deciles de 6,000 con puntuaciones entre cero y 100.
