# Audit rules and follow-up checks

The [shop](../data/shop_orders.csv) and [ERP](../data/erp_orders.csv) exports use the same schema. One record represents a whole order. A line-item export would need a different matching key.

| Column | Meaning |
|---|---|
| row_id | Unique row number within one export. Use it to trace the selected source record. |
| order_id | Order identifier shared across exports. Repeated IDs within one source trigger review. |
| order_date | Calendar date in YYYY-MM-DD format. |
| customer_id | Simulated customer code. Blank means unknown. |
| amount_inr | Whole rupees. A blank amount remains unknown, even in the gap calculation. |
| order_status | Fulfilment stage recorded by the source. |
| updated_at | Source update time. Both exports use the same clock. |

Order IDs, dates, statuses and update times are populated in this sample. Counts of duplicates describe affected IDs per source. There is one extra copy per repeated ID in these files.

## Review checklist

The causes below were built into the simulation. The exports show the differences. In a real audit, the supporting evidence in the last column would be needed to confirm the cause.

| Issue | Findings | Simulated cause | Evidence to review |
|---|---:|---|---|
| Amount mismatch | 120 | ERP included delivery fees | Invoice breakdown and freight field |
| Status mismatch | 75 | ERP retained an earlier status | Fulfilment events and last sync time |
| Duplicate in shop | 60 | A batch ran twice | Export batch IDs and timestamps |
| Missing in shop | 60 | An export filter excluded orders | Filter criteria and original order list |
| Missing customer | 50 | Shop export omitted customer codes | Customer links on source orders |
| Duplicate in ERP | 40 | An import was retried | Import logs and duplicate protection |
| Missing amount | 40 | ERP conversion returned a blank | Currency inputs and conversion logs |
| Missing in ERP | 40 | Import skipped orders | Reject log and sync queue |
| Customer mismatch | 35 | ERP mapped the wrong customer | Customer cross-reference table |
| Date mismatch | 20 | ERP supplied the posting date | Source order date and posting date |

### Reading the outputs

- In the exception register, **rows** compares source counts. A zero means the order is absent. **(blank)** marks a missing field on an existing order.
- A positive gap means ERP recorded more than the shop. The comparison excludes 100 one-sided orders and 40 paired orders with a missing amount. The remaining 9,860 include both equal and unequal amounts.
- For **ORD-00195**, the shop has two rows. The selected shop record shows ₹14,997 and ERP shows ₹15,096. Counting both shop copies in a join would overstate the difference.
- To close a case, record the source evidence, confirm the correction with the system owner and rerun the check. Keep the raw exports for comparison.

[Scenario key](scenario_key.csv) lists the planted issues and causes for validation. Only the optional verification script reads this file.
