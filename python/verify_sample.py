"""Check the original simulated orders after running audit.py."""
from pathlib import Path
from collections import Counter
import csv

ROOT = Path(__file__).resolve().parents[1]


def read(filename):
    with (ROOT / filename).open(encoding="utf-8", newline="") as source:
        return list(csv.DictReader(source))


def pairs(rows):
    return Counter((r["order_id"], r["issue"]) for r in rows)


def main():
    issues = read("results/exceptions.csv")
    orders = read("results/order_comparison.csv")
    assert pairs(issues) == pairs(read("docs/scenario_key.csv")), "Unexpected issues"
    counts = Counter(r["order_id"] for r in issues)
    assert len(orders) == len({r["order_id"] for r in orders}) == 10000
    assert len(counts) == 510 and len(issues) == 540
    assert Counter(counts.values()) == {1: 480, 2: 30}
    for row in orders:
        n = counts[row["order_id"]]
        assert int(row["findings"]) == n
        assert row["result"] == ("Review" if n else "Clear")
    gaps = [int(r["erp_amount"]) - int(r["shop_amount"]) for r in orders
            if r["shop_amount"] and r["erp_amount"]]
    assert len(gaps) == 9860 and sum(gaps) == 9100
    print("Sample verified. 510 orders with 540 findings. Net gap INR 9,100.")


if __name__ == "__main__":
    main()
