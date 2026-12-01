# People analytics findings from the synthetic snapshot

PostgreSQL 16.16, seed 42, 60,000 employee records, 9,741 exits. Amounts are in the demo's reporting units. Replacement cost is a scenario estimate based on annualized pay and job level. This simulation does not measure IBM's workforce.

| Query | Measured output | Interpretation |
| --- | --- | --- |
| Q1 · Internal pay position | Within-role lower-quartile employees had 17.50% attrition (15,004 employees), versus 15.81% among the remaining 44,996. | A peer pay rank is a descriptive flag. It does not establish pay inequity or a causal pay effect. |
| Q2 · Overtime and stagnation | With at least four years since promotion, overtime employees had 27.44% attrition (1,474 of 5,372), compared with 17.13% without overtime. | Compare exposed populations within a tier. The generator associates overtime and stagnation with exit risk. |
| Q3 · Department cost | R&D had estimated replacement cost of 206,510,436.78, the largest department subtotal, with 3,310 exits. Organization cost was 674,949,682.74. | Larger headcount, more exits and higher pay can each raise estimated cost. |
| Q4 · Priority roles | HR Specialist level 1 was first in Human Resources at 17.55% attrition (986 of 5,618) and estimated cost of 22,942,931.70. Level 2 was second at 17.48% with higher cost of 55,659,402.72. | Ranking gives exit rate priority and breaks ties by cost. |
| Q5 · Tenure survival | Estimated retention was 88.44% at year 5 and 78.72% at year 10 (14,485 at risk). Year zero includes 1,269 exits and starts at 97.89%. | The approximation assigns exits and right-censoring at whole observed years. It does not track a real hiring cohort through time. |
| Q6 · Satisfaction matrix | Attrition was 19.24% in the lowest composite quartile and 14.27% in the highest, with 15,000 employees in each. | Each quartile has a work life balance breakdown. Tied composite scores can span quartiles. |
| Q7 · Cost Pareto | 13 of 22 segments (59.09%) accounted for 80.91% of cost. The largest was R&D Research Scientist without overtime, at 63,496,253.58. | Segments pool job levels by normalized role title. The threshold-crossing segment is included. |
| Q8 · Exit-risk score | The top decile contained 1,677 observed exits among 6,000 employees, for 27.95% attrition and 17.22% capture of all exits. | The score excludes the outcome and demographic inputs. Its performance is in-sample on synthetic data and does not validate individual employment decisions. |

## Cross-checks

- Q1 returned 60,000 distinct employees and reconciled monthly income to **385,348,665.65**. Annualized compensation was **4,624,183,987.80**.
- Q2, Q3 and Q7 reconciled to **674,949,682.74** in estimated cost. Q1, Q2, Q3, Q5, the Q6 marginal rows and Q8 reconciled to **9,741 exits**.
- The survival estimate was non-increasing. Each Q6 quartile subtotal had 15,000 employees. Q8 produced ten deciles of 6,000 with scores between zero and 100.
