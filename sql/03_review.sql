-- Select vp_order_audit_2026 first in MySQL Workbench.
-- 1. Profile each source. COUNT(column) ignores NULL.
SELECT 'Shop' AS source_name, COUNT(*) AS raw_rows, COUNT(DISTINCT order_id) AS ids,
       COUNT(*) - COUNT(DISTINCT order_id) AS extra_rows,
       COUNT(*) - COUNT(customer_id) AS blank_customers,
       COUNT(*) - COUNT(amount_inr) AS blank_amounts
FROM shop_orders
UNION ALL
SELECT 'ERP', COUNT(*), COUNT(DISTINCT order_id),
       COUNT(*) - COUNT(DISTINCT order_id), COUNT(*) - COUNT(customer_id),
       COUNT(*) - COUNT(amount_inr)
FROM erp_orders;

-- 2. Count each ID once. The paired count still includes field errors.
SELECT COUNT(*) AS distinct_orders,
       SUM(CASE WHEN shop_rows > 0 AND erp_rows > 0 THEN 1 ELSE 0 END) AS in_both
FROM order_comparison;

-- 3. This matches the Excel PivotTable.
SELECT issue, COUNT(*) AS findings
FROM audit_issues GROUP BY issue ORDER BY findings DESC, issue;

-- 4. Count findings separately from the orders they affect.
SELECT COUNT(*) AS findings, COUNT(DISTINCT order_id) AS affected_orders,
       COUNT(*) - COUNT(DISTINCT order_id) AS additional_findings
FROM audit_issues;

-- 5. Show orders that need more than one check.
SELECT order_id, COUNT(*) AS findings FROM audit_issues
GROUP BY order_id HAVING COUNT(*) > 1 ORDER BY order_id;

-- 6. Measure only paired, non-null amounts. The gap is not a loss estimate.
SELECT COUNT(*) AS comparable_orders,
       COUNT(CASE WHEN erp_amount <> shop_amount THEN 1 END) AS differing_amounts,
       ROUND(100.0 * COUNT(CASE WHEN erp_amount <> shop_amount THEN 1 END)
             / NULLIF(COUNT(*), 0), 2) AS mismatch_pct,
       SUM(erp_amount - shop_amount) AS net_gap_inr,
       SUM(ABS(erp_amount - shop_amount)) AS absolute_gap_inr
FROM order_comparison
WHERE shop_amount IS NOT NULL AND erp_amount IS NOT NULL;

-- 7. How many distinct orders are clear for this set of rules?
WITH flagged AS (SELECT DISTINCT order_id FROM audit_issues)
SELECT COUNT(*) AS clear_orders FROM order_comparison c
LEFT JOIN flagged f ON c.order_id = f.order_id WHERE f.order_id IS NULL;

-- 8. Inspect any order in both source tables and in the final comparison.
SELECT * FROM shop_orders WHERE order_id = 'ORD-00018' ORDER BY updated_at;
SELECT * FROM erp_orders WHERE order_id = 'ORD-00018' ORDER BY updated_at;
SELECT * FROM order_comparison WHERE order_id = 'ORD-00018';
SELECT * FROM audit_issues WHERE order_id = 'ORD-00018';

-- 9. Count orders once, even when they have two findings.
WITH issue_counts AS (
    SELECT order_id, COUNT(*) AS findings FROM audit_issues GROUP BY order_id
), workload AS (
    SELECT COALESCE(i.findings, 0) AS findings_per_order, COUNT(*) AS orders
    FROM order_comparison c LEFT JOIN issue_counts i ON i.order_id = c.order_id
    GROUP BY COALESCE(i.findings, 0)
)
SELECT findings_per_order, orders, findings_per_order * orders AS findings,
       ROUND(100.0 * orders / NULLIF(SUM(orders) OVER (), 0), 2) AS orders_pct
FROM workload ORDER BY findings_per_order;
