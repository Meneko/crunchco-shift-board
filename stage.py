"""Prepare the official CrunchCo snapshot for the IRIS import."""

import argparse
import json
from pathlib import Path

from warehouse import SNAPSHOT, read_table, snapshot_report
from weather import warehouse_forecast


def build_payload(dataset):
    report = snapshot_report(dataset, "LOC-WARE-001", SNAPSHOT)
    return {
        "snapshotDate": report["asOf"],
        "supplierOrders": report["orderFacts"],
        "suppliers": read_table(dataset, "suppliers"),
        "locations": read_table(dataset, "locations"),
        "products": read_table(dataset, "products"),
        "inventory": read_table(dataset, "productInventory"),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--weather", action="store_true", help="Stage live humidity instead of the snapshot.")
    parser.add_argument("--threshold", type=int, default=85)
    args = parser.parse_args()
    payload = (
        warehouse_forecast(args.dataset, "LOC-WARE-001", args.threshold)
        if args.weather else build_payload(args.dataset)
    )
    args.output.write_text(json.dumps(payload), encoding="utf-8")
