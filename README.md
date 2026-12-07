# CrunchCo warehouse shift board

**TL;DR:** Start the InterSystems Supply Chain Orchestrator Community Edition, run the installer with the official CrunchCo dataset, and open `/holiday-rush/`. The board identifies overdue purchase orders, finds the oldest eligible lot to pick, and flags outdoor humidity that warrants a warehouse check.

![The warehouse shift board showing supplier performance and the result of a lot lookup](crunchco-shift-board.png)

## Install

The project targets SCO Community Edition `2026.1-1.7.3` in the `SC` namespace. The host needs Bash, Docker, Python 3.10 or later, and curl.

1. Follow the [official contest setup](https://openexchange.intersystems.com/package/sc-developer-contest-setup) to start the SCO container and Web Gateway and obtain the CrunchCo `dataset` directory. Determine the SCO container name with `docker ps`.
2. Provide an authenticated SCO account with rights to manage KPI definitions in a private curl netrc file. Set its permissions to `0600`. Use the host name of the gateway as the machine name in that file. Keep the gateway bound to localhost for local HTTP or use HTTPS for a remote gateway.
3. Install the classes, import the snapshot, build the supplier cube, and register both Business KPIs. Replace the first two arguments and netrc path to match your setup.

   ```bash
   bash manage.sh install sco /path/to/contest/dataset http://127.0.0.1:52773 /path/to/iris.netrc
   bash manage.sh refresh-weather sco /path/to/contest/dataset
   ```

4. Open [the warehouse board](http://127.0.0.1:52773/holiday-rush/) and sign in with an IRIS account with access to the `SC` namespace. In SCO Workbench, find the two Holiday Rush cubes under **Analytics Cubes** and the two definitions under **Business KPIs**.

The second command fetches current public weather from the US National Weather Service, stores the 24-hour humidity summary in IRIS, and rebuilds the humidity cube. Rerun it to refresh the forecast. It raises a Warehouse humidity issue when the configured threshold is reached. The default is 85% and you can supply another threshold as the third argument after `refresh-weather`. Keep the registered KPI's warning threshold in sync if you change the operational default.

The installer can be rerun. It replaces the computed order facts for the same snapshot and inserts the supplied SCO inventory rows only when their IDs are absent. It keeps existing warehouse and product records. One humidity issue can be opened per warehouse and UTC alert date. The supplied forecast can be newer or older than the simulated warehouse snapshot. The board displays the two timestamps separately.

## What Sam does at the start of a shift

1. **Check overdue orders.** The board sorts suppliers by current overdue orders. The on-time KPI counts an order only when the received quantities cover every active line by the requested date. Receipt quantities from separate deliveries are added before judging the order.
2. **Pick the next eligible lot.** Select **Find lot** on an item row to query SCO inventory for the earliest expiry with unreserved stock and more than 21 days of shelf life. The endpoint also accepts explicit warehouse and ISO as-of parameters. For example, `GET /holiday-rush/items/PART001/next-lot?location=LOC-WARE-001&asOf=2026-12-11`.
3. **Check the weather warning.** The forecast is outdoor relative humidity. If it reaches the threshold, the native SCO issue asks the warehouse team to check the indoor reading and door seals before moving stock. The issue keeps the original forecast summary for review.

## Verification

```bash
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v
```

With the official snapshot, the supplier cube has 1,258 assessed order facts, with 1,006 fully received on time and 23 still overdue. The SCO inventory import contains 120 lots, and the board flags 62 in-stock lots on hold at the Harrisburg warehouse. The forecast values will change when the source updates.

Weather source is the [US National Weather Service API](https://www.weather.gov/documentation/services-web-api). The CrunchCo data comes from the official contest setup and must be obtained separately.
