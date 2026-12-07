import unittest
from datetime import date, datetime, timezone

from warehouse import next_expiring_lot, supplier_orders
from weather import forecast_summary


class WarehouseRulesTest(unittest.TestCase):
    def test_partial_and_late_receipts_do_not_make_an_order_on_time(self):
        orders = [{
            "ID": order_id,
            "SupplierId": "supplier",
            "Status": "Open",
            "PlacedDate": "2026-12-01",
            "RequestedDeliveryDate": "2026-12-09",
        } for order_id in ("on-time", "late", "overdue")]
        order_lines = [{
            "ID": order["ID"] + "-line",
            "OrderId": order["ID"],
            "Status": "Active",
            "Quantity": "10",
        } for order in orders]
        shipments = [
            {"ID": "early", "Status": "Delivered", "DeliveryDate": "2026-12-09 16:00:00"},
            {"ID": "late", "Status": "Delivered", "DeliveryDate": "2026-12-10 09:00:00"},
            {"ID": "pending", "Status": "Shipped", "DeliveryDate": ""},
        ]
        shipment_lines = [
            {"ShipmentId": shipment, "OrderLineId": line + "-line", "Quantity": quantity}
            for shipment, line, quantity in (
                ("early", "on-time", "5"), ("early", "on-time", "5"),
                ("early", "late", "5"), ("late", "late", "5"),
                ("early", "overdue", "5"), ("pending", "overdue", "5"),
            )
        ]
        rows = list(supplier_orders(
            orders, order_lines, shipments, shipment_lines, date(2026, 12, 11),
        ))
        self.assertEqual(
            [(row["orderId"], row["onTime"], row["overdue"]) for row in rows],
            [("on-time", 1, 0), ("late", 0, 0), ("overdue", 0, 1)],
        )

    def test_first_lot_after_cutoff_must_be_in_stock_at_the_warehouse(self):
        def lot(uid, expiry, quantity="1", location="warehouse"):
            return {
                "id": uid, "LocationId": location, "ProductId": "a",
                "Quantity": quantity, "ExpirationDate": expiry,
            }

        inventory = [
            lot("later", "2027-01-03 10:00:00"),
            lot("too-soon", "2027-01-01 10:00:00"),
            lot("other-location", "2027-01-02 07:00:00", location="other"),
            lot("empty", "2027-01-02 08:00:00", quantity="0"),
            lot("next", "2027-01-02 09:00:00"),
        ]
        result = next_expiring_lot(inventory, "a", "warehouse", date(2026, 12, 11))
        self.assertEqual(result["id"], "next")
        self.assertIsNone(next_expiring_lot(inventory, "b", "warehouse", date(2026, 12, 11)))

    def test_humidity_uses_only_the_next_24_hours(self):
        now = datetime(2026, 12, 7, 18, 30, tzinfo=timezone.utc)

        def period(start, end, reading):
            return {"startTime": start, "endTime": end, "relativeHumidity": {"value": reading}}

        forecast = {"properties": {"periods": [
            period("2026-12-08T14:00:00-05:00", "2026-12-08T15:00:00-05:00", 99),
            period("2026-12-07T12:00:00-05:00", "2026-12-07T13:00:00-05:00", 98),
            period("2026-12-07T13:00:00-05:00", "2026-12-07T14:00:00-05:00", 72),
            period("2026-12-07T14:00:00-05:00", "2026-12-07T15:00:00-05:00", 85),
        ]}}
        report = forecast_summary(forecast, "warehouse", now, 85)
        self.assertEqual(report["readings"], 2)
        self.assertEqual(report["peakRelativeHumidity"], 85)
        self.assertEqual(report["warning"]["startsAt"], "2026-12-07T19:00:00+00:00")
        self.assertIsNone(forecast_summary(forecast, "warehouse", now, 86)["warning"])


if __name__ == "__main__":
    unittest.main()
