Class HolidayRush.Import Extends %RegisteredObject
{

ClassMethod Snapshot(path As %String) As %Status
{
    set data=..ReadJson(path)
    set failure=1
    tstart
    try {
        do ..Check(##class(%SQL.Statement).%ExecDirect(,"DELETE FROM HolidayRush.SupplierOrder WHERE SnapshotDate = CAST(? AS DATE)",data.snapshotDate))
        set cursor=data.supplierOrders.%GetIterator()
        while cursor.%GetNext(.key,.row) {
            do ..Check(##class(%SQL.Statement).%ExecDirect(,"INSERT INTO HolidayRush.SupplierOrder (OrderUid,SupplierId,DueDate,SnapshotDate,OnTime,Overdue) VALUES (?,?,CAST(? AS DATE),CAST(? AS DATE),?,?)",row.orderId,row.supplierId,row.dueDate,data.snapshotDate,row.onTime,row.overdue))
        }

        set cursor=data.locations.%GetIterator()
        while cursor.%GetNext(.key,.row) {
            do ..Check(##class(%SQL.Statement).%ExecDirect(,"INSERT INTO SC_Data.Location (uid,name,type,status) SELECT ?,?,?,? WHERE NOT EXISTS (SELECT 1 FROM SC_Data.Location WHERE uid = ?)",row.ID,row.Name,row.Type,row.Status,row.ID))
        }

        set cursor=data.products.%GetIterator()
        while cursor.%GetNext(.key,.row) {
            do ..Check(##class(%SQL.Statement).%ExecDirect(,"INSERT INTO SC_Data.Product (uid,name,type) SELECT ?,?,? WHERE NOT EXISTS (SELECT 1 FROM SC_Data.Product WHERE uid = ?)",row.ID,row.Name,row.Type,row.ID))
        }

        set cursor=data.suppliers.%GetIterator()
        while cursor.%GetNext(.key,.row) {
            do ..Check(##class(%SQL.Statement).%ExecDirect(,"INSERT INTO SC_Data.Supplier (uid,name,type) SELECT ?,?,? WHERE NOT EXISTS (SELECT 1 FROM SC_Data.Supplier WHERE uid = ?)",row.ID,row.Name,row.Type,row.ID))
        }

        set cursor=data.inventory.%GetIterator()
        while cursor.%GetNext(.key,.row) {
            do ..Check(##class(%SQL.Statement).%ExecDirect(,"INSERT INTO SC_Data.ProductInventory (uid,lotNumber,siteLocationId,productId,quantity,quantityUom,expirationDate) SELECT ?,?,?,?,?,?,CAST(? AS TIMESTAMP) WHERE NOT EXISTS (SELECT 1 FROM SC_Data.ProductInventory WHERE uid = ?)",row.id,row.id,row.LocationId,row.ProductId,row.Quantity,row.UoM,row.ExpirationDate,row.id))
        }
        tcommit
    } catch error {
        trollback 1
        set failure=error.AsStatus()
    }
    quit failure
}

ClassMethod Weather(path As %String) As %Status
{
    set data=..ReadJson(path)
    set payload=data.%ToJSON()
    set status=1
    tstart
    try {
        do ..Check(##class(%SQL.Statement).%ExecDirect(,"INSERT INTO HolidayRush.HumidityForecast (Warehouse,CheckedAt,PeakHumidity,Payload) SELECT ?,?,?,? WHERE NOT EXISTS (SELECT 1 FROM HolidayRush.HumidityForecast WHERE Warehouse = ?)",data.warehouse,data.checkedAt,data.peakRelativeHumidity,payload,data.warehouse))
        do ..Check(##class(%SQL.Statement).%ExecDirect(,"UPDATE HolidayRush.HumidityForecast SET CheckedAt=?,PeakHumidity=?,Payload=? WHERE Warehouse=? AND CheckedAt < ?",data.checkedAt,data.peakRelativeHumidity,payload,data.warehouse,data.checkedAt))
        if data.%GetTypeOf("warning")'="null" {
            set day=$piece(data.warning.startsAt,"T")
            set uid="holiday-rush-humidity-"_data.warehouse_"-"_day
            set detail="Outdoor relative humidity may reach "_data.peakRelativeHumidity_"% within 24 hours. Inspect indoor humidity and door seals before moving stock."
            do ..Check(##class(%SQL.Statement).%ExecDirect(,"INSERT INTO SC_Data.Issue (uid,description,status,issueCategory,impactedObjectId,impactedObjectType,triggerType,issueData,severity,source) SELECT ?,?,'open','Warehouse humidity',?,'Location','externalEvent',?,2,'US National Weather Service' WHERE NOT EXISTS (SELECT 1 FROM SC_Data.Issue WHERE uid = ?)",uid,detail,data.warehouse,payload,uid))
        }
        tcommit
    } catch error {
        trollback 1
        set status=error.AsStatus()
    }
    quit status
}

ClassMethod ReadJson(path As %String) As %DynamicObject [ Private ]
{
    set stream=##class(%Stream.FileCharacter).%New()
    set stream.TranslateTable="UTF8"
    set status=stream.LinkToFile(path)
    if $system.Status.IsError(status) {
        throw ##class(%Exception.StatusException).CreateFromStatus(status)
    }
    quit {}.%FromJSON(stream)
}

ClassMethod Check(result As %SQL.StatementResult) [ Private ]
{
    if result.%SQLCODE<0 {
        throw ##class(%Exception.General).%New("SQL "_result.%SQLCODE_": "_result.%Message)
    }
}

}
