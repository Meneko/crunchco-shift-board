"""Holiday Rush warehouse decision rules for the CrunchCo data snapshot."""

import csv
import json
from collections import defaultdict
from datetime import date, datetime, timedelta
from decimal import Decimal
from pathlib import Path


SNAPSHOT = date(2026, 12, 11)
MINIMUM_SHELF_LIFE = timedelta(weeks=3)
INACTIVE = {"canceled", "cancelled", "inactive"}


def read_table(directory, table):
    with (directory / f"{table}.csv").open(encoding="utf-8-sig", newline="") as file:
        return list(csv.DictReader(file))


def date_only(value):
    return date.fromisoformat(value.split()[0].split("T")[0])


def supplier_orders(orders, order_lines, shipments, shipment_lines, as_of):
    """Return one fact per due order. Incomplete orders count as late after their due date."""
    deliveries = {
        row["ID"]: date_only(row["DeliveryDate"])
        for row in shipments
        if row["DeliveryDate"] and row["Status"].casefold() == "delivered"
    }
    receipts = defaultdict(Decimal)
    for row in shipment_lines:
        delivered_on = deliveries.get(row["ShipmentId"])
        if delivered_on and delivered_on <= as_of:
            receipts[row["OrderLineId"], delivered_on] += Decimal(row["Quantity"])

    daily_totals = defaultdict(list)
    for (line_id, day), quantity in receipts.items():
        daily_totals[line_id].append((day, quantity))

    lines_by_order = defaultdict(list)
    for line in order_lines:
        if line["Status"].casefold() not in INACTIVE and Decimal(line["Quantity"]) > 0:
            lines_by_order[line["OrderId"]].append(line)

    for order in orders:
        due = date_only(order["RequestedDeliveryDate"])
        lines = lines_by_order[order["ID"]]
        if due > as_of or date_only(order["PlacedDate"]) > as_of or not lines:
            continue
        if order["Status"].casefold() in INACTIVE:
            continue

        on_time = True
        complete = True
        for line in lines:
            expected = Decimal(line["Quantity"])
            line_receipts = daily_totals[line["ID"]]
            on_time &= sum(qty for day, qty in line_receipts if day <= due) >= expected
            complete &= sum(qty for _, qty in line_receipts) >= expected

        if due == as_of and not complete:
            continue
        yield {
            "orderId": order["ID"],
            "supplierId": order["SupplierId"],
            "dueDate": due.isoformat(),
            "onTime": int(on_time),
            "overdue": int(not complete),
        }


def next_expiring_lot(inventory, item, location, as_of):
    cutoff = as_of + MINIMUM_SHELF_LIFE
    candidates = (
        row for row in inventory
        if row["ProductId"] == item and row["LocationId"] == location
        and Decimal(row["Quantity"]) > 0 and row["ExpirationDate"]
    )
    return min(
        (row for row in candidates if date_only(row["ExpirationDate"]) > cutoff),
        key=lambda row: (datetime.fromisoformat(row["ExpirationDate"]), row["id"]),
        default=None,
    )


def humidity_alert(times, readings, threshold):
    """Return the earliest hour at or above the configured relative humidity threshold."""
    if not 0 < threshold <= 100:
        raise ValueError("Humidity threshold must be between 0 and 100 percent.")
    for time, reading in sorted(zip(times, readings, strict=True)):
        if reading is not None and reading >= threshold:
            return {"startsAt": time, "relativeHumidity": reading, "threshold": threshold}
    return None


def snapshot_report(directory, warehouse, as_of):
    facts = list(supplier_orders(
        read_table(directory, "purchaseOrders"),
        read_table(directory, "purchaseOrderLines"),
        read_table(directory, "supplyShipments"),
        read_table(directory, "supplyShipmentLines"),
        as_of,
    ))
    suppliers = {
        row["ID"]: {"id": row["ID"], "name": row["Name"], "due": 0, "onTime": 0, "overdue": 0}
        for row in read_table(directory, "suppliers")
    }
    for result in facts:
        supplier = suppliers[result["supplierId"]]
        supplier["due"] += 1
        supplier["onTime"] += result["onTime"]
        supplier["overdue"] += result["overdue"]
    for supplier in suppliers.values():
        supplier["onTimePercent"] = (
            round(supplier["onTime"] / supplier["due"] * 100, 1)
            if supplier["due"] else None
        )

    inventory = read_table(directory, "productInventory")
    products = {row["ID"]: row["Name"] for row in read_table(directory, "products")}
    available = [
        row for row in inventory if row["LocationId"] == warehouse and Decimal(row["Quantity"]) > 0
    ]
    expiring = [
        row for row in available if row["ExpirationDate"]
        and date_only(row["ExpirationDate"]) <= as_of + MINIMUM_SHELF_LIFE
    ]
    expiring.sort(key=lambda row: (row["ExpirationDate"], row["id"]))
    next_lots = {}
    for item in sorted({row["ProductId"] for row in available}):
        lot = next_expiring_lot(available, item, warehouse, as_of)
        next_lots[item] = {
            "itemName": products.get(item, item),
            "lot": lot,
        }

    return {
        "asOf": as_of.isoformat(),
        "warehouse": warehouse,
        "shelfLifeDays": MINIMUM_SHELF_LIFE.days,
        "suppliers": list(suppliers.values()),
        "orderFacts": facts,
        "expiringLots": expiring,
        "nextLots": next_lots,
    }


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset", type=Path)
    parser.add_argument("--warehouse", default="LOC-WARE-001")
    parser.add_argument("--as-of", type=date.fromisoformat, default=SNAPSHOT)
    args = parser.parse_args()
    print(json.dumps(snapshot_report(args.dataset, args.warehouse, args.as_of), indent=2))
