Class HolidayRush.HumidityForecast Extends %Persistent
{

Property Warehouse As %String(MAXLEN = 64) [ Required ];

Property CheckedAt As %String(MAXLEN = 48) [ Required ];

Property PeakHumidity As %Numeric(MAXVAL = 100, MINVAL = 0, SCALE = 2) [ Required ];

Property Payload As %String(MAXLEN = 4096) [ Required ];

Index ByWarehouse On Warehouse [ Unique ];

}
