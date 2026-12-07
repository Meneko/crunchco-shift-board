Class HolidayRush.SupplierOrder Extends %Persistent
{

Property OrderUid As %String(MAXLEN = 64) [ Required ];

Property SupplierId As %String(MAXLEN = 64) [ Required ];

Property DueDate As %Date [ Required ];

Property SnapshotDate As %Date [ Required ];

Property OnTime As %Integer(MAXVAL = 1, MINVAL = 0) [ Required ];

Property Overdue As %Integer(MAXVAL = 1, MINVAL = 0) [ Required ];

Index BySnapshotAndOrder On (SnapshotDate, OrderUid) [ Unique ];

}
