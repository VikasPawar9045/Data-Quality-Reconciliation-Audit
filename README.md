# Data Quality & Reconciliation Audit

**[Vikas Pawar](https://github.com/VikasPawar9045)** · MySQL 8 · Python / pandas · Excel PivotTables

Both order exports contain 10,000 rows. Do they describe the same orders?

I compared a simulated online shop export with its back-office ERP export for **1 January to 14 December 2026**. The row counts matched, yet 100 order IDs appeared in only one source. I kept the input files unchanged and built a review list that shows the evidence for each difference.

![Excel summary showing orders, findings and two PivotTables](docs/audit_preview.png)

## Findings

| Check | Shop | ERP |
|---|---:|---:|
| Input rows | 10,000 | 10,000 |
| Distinct order IDs | 9,940 | 9,960 |
| Extra copies | 60 | 40 |
| IDs exclusive to this source | 40 | 60 |

The two sources shared 9,900 IDs. Across the 10,000 distinct IDs in either source, **9,490 passed all checks and 510 needed review** (5.1%). Of those, 480 had one issue and 30 had two. That gives 540 findings.

| Finding | Count | What I would check first |
|---|---:|---|
| Different values | 250 | Amount definition, status timing, customer mapping and date field |
| Duplicate orders | 100 | Repeated export batches |
| Order absent from one source | 100 | Export filters and rejected imports |
| Required value missing | 90 | Customer ID mapping and currency conversion |

The most common single finding was an **amount mismatch**. Of the 9,860 orders with both amounts present, 120 differed (1.22%). The ERP total was ₹9,100 higher. The sample includes delivery fees on one side. I would verify how each system defines the order total before proposing a correction.

### Trace one case

On 28 February, order **ORD-00018** was ₹299 and *Delivered* in the shop, but ₹378 and *Shipped* in ERP. The ₹79 gap and the status difference require separate checks. Find this ID in [the exception register](results/exceptions.csv) to see both findings. Query 8 in [the review script](sql/03_review.sql) shows the original rows.

## How to explore the project

**Excel** · Open [Order_Audit.xlsx](excel/Order_Audit.xlsx) and start on **Summary**. Filter **Exceptions** by Order ID for individual findings. Filter **Orders** by Review for one row per affected order. The two PivotTables count Order ID by Issue and by Category. Both use the embedded Exceptions sheet. Select **Data → Refresh All** to recount the included rows. The workbook is a snapshot of this sample. The Python script updates the CSV reports only.

**MySQL Workbench** · Connect to MySQL 8 with permission to create a database and views. Run each complete script in order.

1. [01_load_mysql.sql](sql/01_load_mysql.sql) creates a new database called `vp_order_audit_2026` and loads both tables. Run this once. If the name is in use, choose a new name in both opening statements before running.
2. Select that database as the default schema. [02_reconcile.sql](sql/02_reconcile.sql) rebuilds the two audit views in the selected database.
3. [03_review.sql](sql/03_review.sql) returns the counts, differences and source evidence. Query 3 should match the issue PivotTable. Query 6 shows the amount mismatch rate among orders with both amounts present. Query 9 splits the workload into orders with zero, one or two findings.

**Python** · From the project folder in Windows PowerShell, use Python 3.11 or 3.12.

```powershell
py -m pip install -r requirements.txt
py python/audit.py
py python/verify_sample.py
```

The first script reads both CSVs, reconciles them in pandas and runs the SQL views independently in SQLite. It verifies each matched row and each order–issue pair before writing [order comparisons](results/order_comparison.csv), [exceptions](results/exceptions.csv) and [issue counts](results/issue_summary.csv). The optional second script checks the original sample against the known cases. It expects 510 affected orders and 540 findings.

## Matching rules

1. Count copies per order in each source with `COUNT(*) OVER`. Keep the latest row using `ROW_NUMBER()`, with the highest row ID breaking timestamp ties. Count duplicates before matching to prevent a many-to-many join.
2. Combine IDs from both tables with `UNION`. Left join both ranked sources to this list so an order missing on either side stays visible.
3. For paired orders, check customer, amount, date and status. A blank customer or amount gets a missing-value flag. Compare populated fields separately.
4. Combine findings with `UNION ALL` so a second issue on the same order is retained.

See the [audit rules and follow-up checks](docs/audit_notes.md). All orders, customer IDs and causes are simulated for portfolio use.
