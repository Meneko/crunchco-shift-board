Class SC.Workbench.Cube.HolidayRushHumidity Extends %DeepSee.CubeDefinition [ DependsOn = HolidayRush.HumidityForecast, ProcedureBlock ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee" name="HolidayRushHumidity" displayName="Holiday Rush Outdoor Humidity" sourceClass="HolidayRush.HumidityForecast" namedFactNums="false">
  <dimension name="WarehouseD" displayName="Warehouse" hasAll="true" type="data">
    <hierarchy name="H1">
      <level name="Warehouse" sourceProperty="Warehouse" useAsFilter="true" factNumber="2"/>
    </hierarchy>
  </dimension>
  <measure name="PeakHumidity" displayName="Forecast peak humidity" sourceProperty="PeakHumidity" aggregate="MAX" type="number"/>
</cube>
}

Parameter DOMAIN;

}
