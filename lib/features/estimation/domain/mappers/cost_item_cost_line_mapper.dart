import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';

/// Turns a cost item into the lines other features read.
///
/// The unit price of a labor line is the item total divided by its quantity,
/// so it carries the burden. A labor line with no quantity uses its labor rate.
/// A material line keeps its exact quantity and its waste apart. An equipment
/// delivery fee is its own line with a quantity of 1. The cost of a line is the
/// saved total of its item, so it is the cost the estimate shows. Every amount
/// is whole cents, rounded half up.
class CostItemCostLineMapper {
  static const int _centsPerDollar = 100;
  static const double _halfUpGuard = 1e-7;
  static const String _deliverySuffix = '-delivery';
  static const String _laborRateKey = 'laborRate';

  /// Creates a mapper.
  const CostItemCostLineMapper();

  /// The lines of [item], in the order they print: the item, then its delivery
  /// fee.
  ///
  /// Throws an [UnsupportedError] when an amount is not a finite number.
  List<EstimateCostLine> map(CostItem item) => switch (item) {
    MaterialCostItem() => [_material(item)],
    LaborCostItem() => [_labor(item)],
    EquipmentCostItem() => _equipment(item),
  };

  EstimateCostLine _material(MaterialCostItem item) => EstimateCostLine(
    id: item.id,
    category: CostLineCategory.material,
    name: item.itemName,
    quantity: item.quantity.value,
    unit: _unitOf(item.quantity.unit),
    wastePercent: item.wastePercent ?? 0,
    unitPriceCents: _cents(item.unitPrice.amount),
    costCents: _cents(item.itemTotalCost),
  );

  EstimateCostLine _labor(LaborCostItem item) {
    final (quantity, unit) = switch (item.laborCalcMethod) {
      LaborCalculationMethodType.perHour => (
        item.laborValue.laborHours ?? 0.0,
        CostLineUnit.hours,
      ),
      LaborCalculationMethodType.perDay => (
        item.laborValue.laborDays ?? 0.0,
        CostLineUnit.days,
      ),
      LaborCalculationMethodType.perUnit => (1.0, null),
    };
    return EstimateCostLine(
      id: item.id,
      category: CostLineCategory.labor,
      name: item.itemName,
      quantity: quantity,
      unit: unit,
      unitPriceCents: _cents(
        quantity > 0
            ? item.itemTotalCost / quantity
            : item.calculation[_laborRateKey] ?? 0,
      ),
      costCents: _cents(item.itemTotalCost),
    );
  }

  List<EstimateCostLine> _equipment(EquipmentCostItem item) {
    final isByDay = item.pricingMethod == EquipmentPricingMethod.day;
    final deliveryCents = _cents(item.deliveryFee?.amount ?? 0);
    return [
      EstimateCostLine(
        id: item.id,
        category: CostLineCategory.equipment,
        name: item.itemName,
        quantity: isByDay ? item.duration ?? 0 : 1,
        unit: isByDay ? CostLineUnit.days : null,
        unitPriceCents: _cents(
          (isByDay ? item.dailyRate : item.jobAmount)?.amount ?? 0,
        ),
        costCents: _cents(item.itemTotalCost) - deliveryCents,
      ),
      if (deliveryCents > 0)
        EstimateCostLine(
          id: '${item.id}$_deliverySuffix',
          category: CostLineCategory.equipment,
          name: item.itemName,
          quantity: 1,
          unit: null,
          unitPriceCents: deliveryCents,
          costCents: deliveryCents,
        ),
    ];
  }

  CostLineUnit _unitOf(Unit unit) => CostLineUnit.values.byName(unit.name);

  int _cents(double amount) =>
      (amount * _centsPerDollar + _halfUpGuard).round();
}
