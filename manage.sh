#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Usage:
  bash manage.sh install SCO_CONTAINER DATASET_DIR IRIS_WEB_URL NETRC_FILE
  bash manage.sh refresh-weather SCO_CONTAINER DATASET_DIR [THRESHOLD]
EOF
  exit 1
}

[[ $# -ge 3 ]] || usage
mode=$1
container=$2
dataset=$3
[[ $container =~ ^[[:alnum:]][[:alnum:]_.-]*$ && -d $dataset ]] || usage
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
stage=$(mktemp -d)
trap 'rmdir "$stage" 2>/dev/null || true' EXIT
app=/home/irisowner/holiday-rush

run_iris() {
  local output
  output=$(docker exec -i "$container" iris session IRIS -U "$1")
  printf '%s\n' "$output"
  [[ $output == *HOLIDAY_RUSH_OK* ]]
}

case "$mode" in
  install)
    [[ $# == 5 && -r $5 ]] || usage
    gateway=${4%/}
    netrc=$5
    python3 "$project/stage.py" "$dataset" "$stage/snapshot.json"
    trap 'rm -f -- "$stage/snapshot.json"; rmdir "$stage"' EXIT

    docker exec "$container" mkdir -p "$app/iris"
    docker cp "$project/iris/." "$container:$app/iris"
    docker cp "$project/dashboard.html" "$container:$app/dashboard.html"
    docker cp "$stage/snapshot.json" "$container:$app/snapshot.json"
    run_iris '%SYS' <<'OBJECTSCRIPT'
new cfg set cfg("NameSpace")="SC",cfg("DispatchClass")="HolidayRush.Api",cfg("AutheEnabled")=32,cfg("UseCookies")=0
set status=1 if '##class(Security.Applications).Exists("/holiday-rush") set status=##class(Security.Applications).Create("/holiday-rush",.cfg)
if $system.Status.IsError(status) do $system.Status.DisplayError(status) halt
zn "SC"
set target="/home/irisowner/holiday-rush"
set classes=$listbuild("HolidayRush.SupplierOrder","HolidayRush.HumidityForecast","HolidayRush.Import","HolidayRush.Api","SC.Workbench.Cube.HolidayRushSuppliers","SC.Workbench.Cube.HolidayRushHumidity")
for i=1:1:$listlength(classes) set status=$system.OBJ.Load(target_"/iris/"_$listget(classes,i)_".cls","ck") if $system.Status.IsError(status) do $system.Status.DisplayError(status) halt
set status=##class(HolidayRush.Import).Snapshot(target_"/snapshot.json") if $system.Status.IsError(status) do $system.Status.DisplayError(status) halt
set status=##class(%DeepSee.Utils).%BuildCube("HolidayRushSuppliers",0,1) if $system.Status.IsError(status) do $system.Status.DisplayError(status) halt
lock
set ^HolidayRush.Config("Dashboard")=target_"/dashboard.html"
write "HOLIDAY_RUSH_OK",!
halt
OBJECTSCRIPT

    base="$gateway/api/sc/scbi/v1/kpi"
    for spec in supplier-on-time outdoor-humidity; do
      file="$project/kpi/$spec.json"
      name=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["name"])' "$file")
      code=$(curl -sS --netrc-file "$netrc" --max-time 30 --output /dev/null --write-out '%{http_code}' "$base/definitions/$name")
      case "$code" in
        200) curl -fsS --netrc-file "$netrc" --max-time 30 -X PUT -H 'Content-Type: application/json' --data-binary "@$file" "$base/definitions/$name" ;;
        404) curl -fsS --netrc-file "$netrc" --max-time 30 -H 'Content-Type: application/json' --data-binary "@$file" "$base/definitions" ;;
        *) printf 'Could not read the KPI definition %s (HTTP %s).\n' "$name" "$code" >&2; exit 1 ;;
      esac
      printf '\n'
    done
    printf '\nDashboard: %s/holiday-rush/\n' "$gateway"
    ;;
  refresh-weather)
    [[ $# -le 4 ]] || usage
    threshold=${4:-85}
    trap 'rm -f -- "$stage/weather.json"; rmdir "$stage"' EXIT
    python3 "$project/stage.py" "$dataset" "$stage/weather.json" --weather --threshold "$threshold"
    docker cp "$stage/weather.json" "$container:$app/weather.json"
    run_iris SC <<'OBJECTSCRIPT'
set status=##class(HolidayRush.Import).Weather("/home/irisowner/holiday-rush/weather.json") if $system.Status.IsError(status) do $system.Status.DisplayError(status) halt
set status=##class(%DeepSee.Utils).%BuildCube("HolidayRushHumidity",0,1) if $system.Status.IsError(status) do $system.Status.DisplayError(status) halt
write "HOLIDAY_RUSH_OK",!
halt
OBJECTSCRIPT
    ;;
  *) usage ;;
esac
