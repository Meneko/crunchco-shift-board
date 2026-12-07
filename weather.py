"""Read outdoor relative humidity for a warehouse from the US National Weather Service."""

import json
from datetime import datetime, timedelta, timezone
from urllib.parse import urlsplit
from urllib.request import Request, urlopen

from warehouse import humidity_alert, read_table


NWS_HOST = "api.weather.gov"


def fetch_json(url):
    endpoint = urlsplit(url)
    if endpoint.scheme != "https" or endpoint.netloc != NWS_HOST:
        raise ValueError("Expected an HTTPS endpoint on api.weather.gov.")
    request = Request(url, headers={
        "User-Agent": "CrunchCo-Holiday-Rush/0.1",
        "Accept": "application/geo+json",
    })
    with urlopen(request, timeout=12) as response:
        return json.load(response)


def forecast_summary(forecast, warehouse, now, threshold):
    end = now + timedelta(hours=24)
    readings = []
    for period in forecast["properties"]["periods"]:
        starts = datetime.fromisoformat(period["startTime"]).astimezone(timezone.utc)
        ends = datetime.fromisoformat(period["endTime"]).astimezone(timezone.utc)
        humidity = (period.get("relativeHumidity") or {}).get("value")
        if humidity is not None and ends > now and starts < end:
            readings.append((starts.isoformat(), humidity))
    if not readings:
        raise ValueError("The forecast contains no humidity readings for the next 24 hours.")
    times, values = zip(*readings, strict=True)
    alert = humidity_alert(times, values, threshold)
    return {
        "warehouse": warehouse,
        "source": "US National Weather Service hourly outdoor forecast",
        "checkedAt": now.isoformat(),
        "readings": len(readings),
        "peakRelativeHumidity": max(values),
        "warning": alert,
    }


def warehouse_forecast(dataset, warehouse, threshold):
    location = next((row for row in read_table(dataset, "locations") if row["ID"] == warehouse), None)
    if location is None:
        raise ValueError(f"Unknown warehouse: {warehouse}")
    latitude, longitude = (float(part) for part in location["Coordinates"].split(","))
    point = fetch_json(f"https://{NWS_HOST}/points/{latitude:.4f},{longitude:.4f}")
    forecast = fetch_json(point["properties"]["forecastHourly"])
    return forecast_summary(forecast, warehouse, datetime.now(timezone.utc), threshold)


if __name__ == "__main__":
    import argparse
    from pathlib import Path

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset", type=Path)
    parser.add_argument("--warehouse", default="LOC-WARE-001")
    parser.add_argument("--threshold", type=int, default=85)
    args = parser.parse_args()
    print(json.dumps(warehouse_forecast(args.dataset, args.warehouse, args.threshold), indent=2))
