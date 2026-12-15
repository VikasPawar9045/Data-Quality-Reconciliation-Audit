-- Vikas Pawar | Order reconciliation | MySQL 8.0+ and SQLite 3.25+
-- Rebuild the two reporting views. The raw tables stay unchanged.
DROP VIEW IF EXISTS audit_issues;
DROP VIEW IF EXISTS order_comparison;

-- A repeated export must not multiply the number of matched orders.
CREATE VIEW order_comparison AS
WITH shop_ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY updated_at DESC, row_id DESC) AS rn,
           COUNT(*) OVER (PARTITION BY order_id) AS copies
    FROM shop_orders
), erp_ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY updated_at DESC, row_id DESC) AS rn,
           COUNT(*) OVER (PARTITION BY order_id) AS copies
    FROM erp_orders
), all_ids AS (
    SELECT order_id FROM shop_orders
    UNION
    SELECT order_id FROM erp_orders
)
SELECT k.order_id,
       COALESCE(s.copies, 0) AS shop_rows, COALESCE(e.copies, 0) AS erp_rows,
       s.row_id AS shop_row, e.row_id AS erp_row,
       s.order_date AS shop_date, e.order_date AS erp_date,
       s.customer_id AS shop_customer, e.customer_id AS erp_customer,
       s.amount_inr AS shop_amount, e.amount_inr AS erp_amount,
       s.order_status AS shop_status, e.order_status AS erp_status
FROM all_ids k
LEFT JOIN shop_ranked s ON s.order_id = k.order_id AND s.rn = 1
LEFT JOIN erp_ranked  e ON e.order_id = k.order_id AND e.rn = 1;

-- UNION ALL keeps multiple findings on the same order.
-- A missing order produces one presence finding, not a string of missing fields.
CREATE VIEW audit_issues AS
WITH paired AS (
    SELECT * FROM order_comparison WHERE shop_rows > 0 AND erp_rows > 0
)
SELECT order_id, 'Duplicate in shop' AS issue FROM order_comparison WHERE shop_rows > 1
UNION ALL
SELECT order_id, 'Duplicate in ERP' FROM order_comparison WHERE erp_rows > 1
UNION ALL
SELECT order_id, 'Missing in shop' FROM order_comparison WHERE shop_rows = 0
UNION ALL
SELECT order_id, 'Missing in ERP' FROM order_comparison WHERE erp_rows = 0
UNION ALL
SELECT order_id, 'Missing customer' FROM paired WHERE shop_customer IS NULL OR erp_customer IS NULL
UNION ALL
SELECT order_id, 'Missing amount' FROM paired WHERE shop_amount IS NULL OR erp_amount IS NULL
UNION ALL
SELECT order_id, 'Customer mismatch' FROM paired WHERE shop_customer <> erp_customer
UNION ALL
SELECT order_id, 'Amount mismatch' FROM paired WHERE shop_amount <> erp_amount
UNION ALL
SELECT order_id, 'Status mismatch' FROM paired WHERE shop_status <> erp_status
UNION ALL
SELECT order_id, 'Date mismatch' FROM paired WHERE shop_date <> erp_date;
