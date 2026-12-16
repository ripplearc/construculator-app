import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';

sealed class _Markup {
  const _Markup();
}

final class _PercentMarkup extends _Markup {
  final int basisPoints;

  const _PercentMarkup(this.basisPoints);
}

final class _AmountMarkup extends _Markup {
  final int cents;

  const _AmountMarkup(this.cents);
}

final class _CategoryAmountMarkup extends _Markup {
  final int cents;

  const _CategoryAmountMarkup(this.cents);
}

/// Works out the charge for an estimate from its cost lines and a markup.
///
/// Every number is whole cents, so one calculation gives every total. A
/// percentage rounds each unit price to the cent first, then multiplies by the
/// quantity. A flat amount is split by cost share, and the leftover cents go
/// to the largest remainders, the first line in the list or the first category
/// in [MarkupCategory] order winning a tie. A flat amount on one category then
/// goes through each line's unit price, rounded to the cent, so its markup can
/// differ a little from the amount typed. A line with quantity 0 keeps its
/// cost.
///
/// Amounts must be finite and zero or more, the caller checks them. A rate is
/// kept to 0.01%, a quantity to six decimals and an amount to the cent. Only
/// the type of each [MarkupValue] is read, the `*ValueType` fields of
/// [MarkupConfiguration] are ignored.
class MarkupChargeCalculator {
  static const int _quantityScale = 1000000;
  static const int _centsPerDollar = 100;
  static const int _basisPointsPerPercent = 100;
  static const int _wholeBasisPoints = 10000;

  /// Creates a calculator.
  const MarkupChargeCalculator();

  /// Applies [configuration] to [lines].
  ///
  /// A granular category without a value gets no markup. A flat amount is
  /// only split across the categories or lines that exist, so an estimate
  /// without lines gets none of it. When every part costs nothing, the amount
  /// is split equally.
  MarkupCharge calculate({
    required List<MarkupLine> lines,
    required MarkupConfiguration configuration,
  }) {
    final markups = _markupPerCategory(configuration, lines);
    return MarkupCharge(
      categories: [
        for (final category in MarkupCategory.values)
          MarkupCategoryCharge(
            category: category,
            lines: _applyMarkup(_linesIn(category, lines), markups[category]),
          ),
      ],
    );
  }

  Map<MarkupCategory, _Markup?> _markupPerCategory(
    MarkupConfiguration configuration,
    List<MarkupLine> lines,
  ) {
    if (configuration.overallType == MarkupType.granular) {
      return {
        MarkupCategory.material: _toMarkup(configuration.materialValue),
        MarkupCategory.labor: _toMarkup(configuration.laborValue),
        MarkupCategory.equipment: _toMarkup(configuration.equipmentValue),
      };
    }
    final overall = configuration.overallValue;
    if (overall.type == MarkupValueType.percentage) {
      final markup = _toMarkup(overall);
      return {for (final category in MarkupCategory.values) category: markup};
    }
    final overallCents = _toCents(overall.value);
    if (overallCents == 0) {
      return {for (final category in MarkupCategory.values) category: null};
    }
    final categoriesWithLines = [
      for (final category in MarkupCategory.values)
        if (_linesIn(category, lines).isNotEmpty) category,
    ];
    final shares = _splitByWeight(overallCents, [
      for (final category in categoriesWithLines)
        _costOf(_linesIn(category, lines)),
    ]);
    return {
      for (var i = 0; i < categoriesWithLines.length; i++)
        categoriesWithLines[i]: _AmountMarkup(shares[i]),
    };
  }

  _Markup? _toMarkup(MarkupValue? value) {
    if (value == null) return null;
    return value.type == MarkupValueType.percentage
        ? _PercentMarkup((value.value * _basisPointsPerPercent).round())
        : _CategoryAmountMarkup(_toCents(value.value));
  }

  List<MarkupLineAmount> _applyMarkup(List<MarkupLine> lines, _Markup? markup) {
    final costs = [for (final line in lines) _lineCost(line)];
    final priced = switch (markup) {
      null => [
        for (var i = 0; i < lines.length; i++)
          (amount: costs[i], unitPrice: lines[i].unitPriceCents),
      ],
      _PercentMarkup(:final basisPoints) => [
        for (final line in lines)
          (
            amount: _lineAmount(line, basisPoints),
            unitPrice: _markedUpUnitPrice(line, basisPoints),
          ),
      ],
      _AmountMarkup(:final cents) => [
        for (final amount in _addShares(costs, cents))
          (amount: amount, unitPrice: null),
      ],
      _CategoryAmountMarkup(:final cents) => _addSharesThroughUnitPrice(
        lines,
        costs,
        cents,
      ),
    };
    return [
      for (var i = 0; i < lines.length; i++)
        MarkupLineAmount(
          lineId: lines[i].id,
          costCents: costs[i],
          amountCents: priced[i].amount,
          unitPriceCents: priced[i].unitPrice,
        ),
    ];
  }

  List<int> _addShares(List<int> costs, int amountCents) {
    final shares = _splitByWeight(amountCents, costs);
    return [for (var i = 0; i < costs.length; i++) costs[i] + shares[i]];
  }

  List<({int amount, int? unitPrice})> _addSharesThroughUnitPrice(
    List<MarkupLine> lines,
    List<int> costs,
    int amountCents,
  ) {
    final shares = _splitByWeight(amountCents, costs);
    return [
      for (var i = 0; i < lines.length; i++)
        _scaledQuantity(lines[i]) == 0
            ? (amount: costs[i], unitPrice: lines[i].unitPriceCents)
            : _throughUnitPrice(lines[i], costs[i] + shares[i]),
    ];
  }

  ({int amount, int? unitPrice}) _throughUnitPrice(
    MarkupLine line,
    int amountCents,
  ) {
    final unitPrice = _roundHalfUp(
      BigInt.from(amountCents) * BigInt.from(_quantityScale),
      _scaledQuantity(line),
    );
    return (
      amount: _roundHalfUp(
        BigInt.from(_scaledQuantity(line)) * BigInt.from(unitPrice),
        _quantityScale,
      ),
      unitPrice: unitPrice,
    );
  }

  List<MarkupLine> _linesIn(MarkupCategory category, List<MarkupLine> lines) =>
      lines.where((line) => line.category == category).toList();

  int _costOf(List<MarkupLine> lines) =>
      lines.fold(0, (sum, line) => sum + _lineCost(line));

  int _lineCost(MarkupLine line) => _roundHalfUp(
    BigInt.from(_scaledQuantity(line)) * BigInt.from(line.unitPriceCents),
    _quantityScale,
  );

  int _lineAmount(MarkupLine line, int basisPoints) => _roundHalfUp(
    BigInt.from(_scaledQuantity(line)) *
        BigInt.from(_markedUpUnitPrice(line, basisPoints)),
    _quantityScale,
  );

  int _markedUpUnitPrice(MarkupLine line, int basisPoints) => _roundHalfUp(
    BigInt.from(line.unitPriceCents) *
        BigInt.from(_wholeBasisPoints + basisPoints),
    _wholeBasisPoints,
  );

  int _scaledQuantity(MarkupLine line) =>
      (line.quantity * _quantityScale).round();

  int _toCents(double dollars) => (dollars * _centsPerDollar).round();

  int _roundHalfUp(BigInt numerator, int denominator) {
    final scaledDenominator = BigInt.from(denominator);
    return ((numerator * BigInt.two + scaledDenominator) ~/
            (scaledDenominator * BigInt.two))
        .toInt();
  }

  List<int> _splitByWeight(int amountCents, List<int> weights) {
    final effectiveWeights = weights.every((weight) => weight == 0)
        ? List.filled(weights.length, 1)
        : weights;
    final totalWeight = BigInt.from(
      effectiveWeights.fold<int>(0, (sum, weight) => sum + weight),
    );
    final products = [
      for (final weight in effectiveWeights)
        BigInt.from(amountCents) * BigInt.from(weight),
    ];
    final shares = [
      for (final product in products) (product ~/ totalWeight).toInt(),
    ];
    final byLargestRemainder = List.generate(shares.length, (i) => i)
      ..sort((a, b) {
        final remainderOrder = (products[b] % totalWeight).compareTo(
          products[a] % totalWeight,
        );
        return remainderOrder != 0 ? remainderOrder : a.compareTo(b);
      });
    final leftoverCents = amountCents - shares.fold<int>(0, (a, b) => a + b);
    for (final index in byLargestRemainder.take(leftoverCents)) {
      shares[index]++;
    }
    return shares;
  }
}
