"""Reconcile the shop and ERP snapshots. Vikas Pawar, December 2026."""
from pathlib import Path
import sqlite3
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "results"
FIELDS = ["order_date", "customer_id", "amount_inr", "order_status"]
NAMES = ["date", "customer", "amount", "status"]


def load(source):
    raw = pd.read_csv(ROOT / "data" / f"{source}_orders.csv",
                      dtype={"amount_inr": "Int64", "customer_id": "string"})
    if raw["order_id"].isna().any() or raw["row_id"].duplicated().any():
        raise ValueError(f"{source} has missing order IDs or repeated row IDs")
    if raw[["order_date", "order_status", "updated_at"]].isna().any().any():
        raise ValueError("This example requires a date, status and timestamp on every row.")
    return raw


def latest(raw, prefix):
    # ISO timestamps sort in time order. Break ties using the larger row ID.
    ordered = raw.sort_values(["updated_at", "row_id"])
    selected = ordered.drop_duplicates("order_id", keep="last").set_index("order_id")
    cols = selected[["row_id"] + FIELDS].copy()
    cols.columns = ["row"] + NAMES
    cols["rows"] = raw.groupby("order_id").size()
    return cols.add_prefix(prefix + "_")


def reconcile(shop, erp):
    data = latest(shop, "shop").join(latest(erp, "erp"), how="outer", validate="1:1")
    for src in ["shop", "erp"]:
        data[src + "_rows"] = data[src + "_rows"].fillna(0).astype(int)
        data[src + "_row"] = data[src + "_row"].astype("Int64")
    both = (data.shop_rows > 0) & (data.erp_rows > 0)
    findings = []

    def flag(mask, issue, field, group):
        part = data.loc[mask, ["shop_" + field, "erp_" + field]].copy()
        part.columns = ["shop_value", "erp_value"]
        part["issue"], part["category"] = issue, group
        part["field"] = field
        findings.append(part.reset_index())

    for src, label in [("shop", "shop"), ("erp", "ERP")]:
        flag(data[src + "_rows"] > 1, "Duplicate in " + label, "rows", "Duplicate")
        flag(data[src + "_rows"] == 0, "Missing in " + label, "rows", "Missing order")
    for field in NAMES:
        left, right = data["shop_" + field], data["erp_" + field]
        blank = left.isna() | right.isna()
        if field in ("customer", "amount"):
            flag(both & blank, "Missing " + field, field, "Missing value")
        flag(both & ~blank & left.ne(right), field.title() + " mismatch", field, "Mismatch")

    issues = pd.concat(findings, ignore_index=True).sort_values(["order_id", "issue"])
    issues = issues[["order_id", "issue", "category", "field", "shop_value", "erp_value"]]
    issues["shop_value"] = issues["shop_value"].fillna("(blank)")
    issues["erp_value"] = issues["erp_value"].fillna("(blank)")
    data["findings"] = issues.groupby("order_id").size().reindex(data.index, fill_value=0)
    data["result"] = data.findings.gt(0).map({True: "Review", False: "Clear"})
    return data.reset_index().sort_values("order_id"), issues.reset_index(drop=True)


def check_sql(shop, erp, comparison, issues):
    # Run the same SQL views as the MySQL version, using Python's built-in SQLite.
    con = sqlite3.connect(":memory:")
    try:
        shop.to_sql("shop_orders", con, index=False)
        erp.to_sql("erp_orders", con, index=False)
        con.executescript((ROOT / "sql/02_reconcile.sql").read_text(encoding="utf-8"))
        pairs = pd.read_sql_query("SELECT * FROM order_comparison ORDER BY order_id", con)
        actual = pd.read_sql_query("SELECT * FROM audit_issues ORDER BY order_id, issue", con)
        # Normalise nullable SQL and pandas values before comparison.
        expected = comparison[pairs.columns].reset_index(drop=True)
        pd.testing.assert_frame_equal(pairs.convert_dtypes(), expected.convert_dtypes(), check_dtype=False)
        pd.testing.assert_frame_equal(actual, issues[["order_id", "issue"]], check_dtype=False)
    finally:
        con.close()


def main():
    shop, erp = load("shop"), load("erp")
    comparison, issues = reconcile(shop, erp)
    check_sql(shop, erp, comparison, issues)
    OUT.mkdir(exist_ok=True)
    report = issues.groupby(["category", "issue"]).size().reset_index(name="findings")
    report = report.sort_values(["findings", "issue"], ascending=[False, True])
    for frame, name in [(comparison, "order_comparison"), (issues, "exceptions"), (report, "issue_summary")]:
        frame.to_csv(OUT / (name + ".csv"), index=False, lineterminator="\n")
    gap = comparison.erp_amount - comparison.shop_amount
    print("SQL and pandas agree on every order and issue.")
    print(report.to_string(index=False))
    print(f"Input rows: {len(shop)+len(erp):,} | Distinct orders: {len(comparison):,}")
    print(f"Findings: {len(issues):,} | Affected orders: {issues.order_id.nunique():,}")
    print(f"Clear: {comparison.result.eq('Clear').sum():,} | Net ERP minus shop: INR {gap.sum():,}")


if __name__ == "__main__":
    main()
