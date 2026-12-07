Class SC.Workbench.Cube.HolidayRushSuppliers Extends %DeepSee.CubeDefinition [ DependsOn = HolidayRush.SupplierOrder, ProcedureBlock ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee" name="HolidayRushSuppliers" displayName="Holiday Rush Supplier Performance" sourceClass="HolidayRush.SupplierOrder" namedFactNums="false">
  <dimension name="SupplierD" displayName="Supplier" hasAll="true" type="data">
    <hierarchy name="H1">
      <level name="Supplier" sourceProperty="SupplierId" useAsFilter="true" factNumber="2"/>
    </hierarchy>
  </dimension>
  <dimension name="SnapshotD" displayName="Snapshot date" hasAll="true" type="time" sourceProperty="SnapshotDate">
    <hierarchy name="H1">
      <level name="SnapshotDay" displayName="Snapshot day" timeFunction="DayMonthYear" useAsFilter="true" factNumber="3"/>
    </hierarchy>
  </dimension>
  <dimension name="OnTimeD" displayName="Delivered on time" hasAll="true" type="data">
    <hierarchy name="H1">
      <level name="OnTime" sourceProperty="OnTime" useAsFilter="true" factNumber="4"/>
    </hierarchy>
  </dimension>
  <measure name="DueOrders" displayName="Due orders" aggregate="COUNT" type="number" sourceExpression="1"/>
  <measure name="OrdersOnTime" displayName="Orders on time" aggregate="SUM" type="number" sourceProperty="OnTime"/>
  <measure name="OrdersOverdue" displayName="Orders still overdue" aggregate="SUM" type="number" sourceProperty="Overdue"/>
</cube>
}

Parameter DOMAIN;

}
