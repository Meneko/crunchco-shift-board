Class HolidayRush.Api Extends %CSP.REST
{

XData UrlMap
{
<Routes>
  <Route Url="/" Method="GET" Call="Dashboard"/>
  <Route Url="/overview" Method="GET" Call="Overview"/>
  <Route Url="/items/:item/next-lot" Method="GET" Call="NextLot"/>
</Routes>
}

ClassMethod Dashboard() As %Status
{
    set path=$get(^HolidayRush.Config("Dashboard"))
    set stream=##class(%Stream.FileCharacter).%New()
    set stream.TranslateTable="UTF8"
    if path="" {
        quit ..Reply("503 Service Unavailable",{"error":"Set the installed dashboard file path."})
    }
    if $system.Status.IsError(stream.LinkToFile(path)) {
        quit ..Reply("503 Service Unavailable",{"error":"The dashboard file could not be opened."})
    }
    set %response.ContentType="text/html; charset=utf-8"
    while 'stream.AtEnd { write stream.Read(10000) }
    quit 1
}

ClassMethod Overview() As %Status
{
    set warehouse=$get(%request.Data("location",1),"LOC-WARE-001")
    set asOf="2026-12-11"
    set cutoff="2027-01-01"
    set suppliers=[]
    set items=[]
    set rows=##class(%SQL.Statement).%ExecDirect(,"SELECT f.SupplierId, s.name, COUNT(*) AS due, SUM(f.OnTime) AS onTime, SUM(f.Overdue) AS overdue FROM HolidayRush.SupplierOrder f LEFT JOIN SC_Data.Supplier s ON s.uid=f.SupplierId WHERE f.SnapshotDate=CAST(? AS DATE) GROUP BY f.SupplierId,s.name ORDER BY overdue DESC,f.SupplierId",asOf)
    if rows.%SQLCODE<0 {
        quit ..Reply("500 Internal Server Error",{"error":"Supplier lookup failed."})
    }
    while rows.%Next() {
        set row={}
        do row.%Set("id",rows.%Get("SupplierId"))
        do row.%Set("name",rows.%Get("name"))
        do row.%Set("due",rows.%Get("due"),"number")
        do row.%Set("onTime",rows.%Get("onTime"),"number")
        do row.%Set("overdue",rows.%Get("overdue"),"number")
        do suppliers.%Push(row)
    }

    set rows=##class(%SQL.Statement).%ExecDirect(,"SELECT i.productId, p.name, SUM(CASE WHEN CAST(i.expirationDate AS DATE) <= CAST(? AS DATE) THEN 1 ELSE 0 END) AS held, SUM(CASE WHEN CAST(i.expirationDate AS DATE) > CAST(? AS DATE) THEN 1 ELSE 0 END) AS eligible FROM SC_Data.ProductInventory i LEFT JOIN SC_Data.Product p ON p.uid=i.productId WHERE i.siteLocationId=? AND (i.quantity-COALESCE(i.quantityReserved,0))>0 GROUP BY i.productId,p.name ORDER BY held DESC,i.productId",cutoff,cutoff,warehouse)
    if rows.%SQLCODE<0 {
        quit ..Reply("500 Internal Server Error",{"error":"Inventory lookup failed."})
    }
    while rows.%Next() {
        set row={}
        do row.%Set("id",rows.%Get("productId"))
        do row.%Set("name",rows.%Get("name"))
        do row.%Set("held",rows.%Get("held"),"number")
        do row.%Set("eligible",rows.%Get("eligible"),"number")
        do items.%Push(row)
    }

    set report={}
    do report.%Set("asOf",asOf)
    do report.%Set("warehouse",warehouse)
    do report.%Set("suppliers",suppliers)
    do report.%Set("items",items)
    set rows=##class(%SQL.Statement).%ExecDirect(,"SELECT Payload FROM HolidayRush.HumidityForecast WHERE Warehouse=?",warehouse)
    if rows.%SQLCODE<0 {
        quit ..Reply("500 Internal Server Error",{"error":"Weather lookup failed."})
    }
    if rows.%Next() {
        do report.%Set("weather",{}.%FromJSON(rows.%Get("Payload")))
    } else {
        do report.%Set("weather",,"null")
    }
    quit ..Reply("200 OK",report)
}

ClassMethod NextLot(item As %String) As %Status
{
    set location=$get(%request.Data("location",1),"LOC-WARE-001")
    set asOf=$get(%request.Data("asOf",1),"2026-12-11")
    set valid=0
    try {
        set day=$zdateh(asOf,3)
        set valid=($zdate(day,3)=asOf)
    } catch error {
        set valid=0
    }
    if 'valid {
        quit ..Reply("400 Bad Request",{"error":"asOf must be an ISO date (YYYY-MM-DD)."})
    }

    set cutoff=$zdate(day+21,3)
    set rows=##class(%SQL.Statement).%ExecDirect(,"SELECT TOP 1 uid, lotNumber, (quantity - COALESCE(quantityReserved, 0)) AS available, quantityUom, expirationDate FROM SC_Data.ProductInventory WHERE productId = ? AND siteLocationId = ? AND (quantity - COALESCE(quantityReserved, 0)) > 0 AND CAST(expirationDate AS DATE) > CAST(? AS DATE) ORDER BY expirationDate, uid",item,location,cutoff)
    if rows.%SQLCODE<0 {
        quit ..Reply("500 Internal Server Error",{"error":"Inventory lookup failed."})
    }

    set result={}
    do result.%Set("productId",item)
    do result.%Set("warehouse",location)
    do result.%Set("asOf",asOf)
    do result.%Set("minimumShelfLifeDays",21,"number")
    if rows.%Next() {
        set lot={}
        do lot.%Set("id",rows.%Get("uid"))
        do lot.%Set("lotNumber",rows.%Get("lotNumber"))
        do lot.%Set("availableQuantity",rows.%Get("available"),"number")
        do lot.%Set("unit",rows.%Get("quantityUom"))
        do lot.%Set("expiresAt",rows.%Get("expirationDate"))
        do result.%Set("lot",lot)
    } else {
        do result.%Set("lot",,"null")
    }
    quit ..Reply("200 OK",result)
}

ClassMethod Reply(status As %String, result As %DynamicObject) As %Status [ Private ]
{
    set %response.Status=status
    set %response.ContentType="application/json; charset=utf-8"
    write result.%ToJSON()
    quit 1
}

}
