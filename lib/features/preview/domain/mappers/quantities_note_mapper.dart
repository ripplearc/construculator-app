import 'package:construculator/features/preview/domain/entities/quantities_note_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';

/// Picks what the blue note of the Quantities level says from the markup that
/// is saved on the estimate.
///
/// A markup that rounds to nothing, under 0.005% or under half a cent, counts
/// as no markup. The note only reads the markup, it never changes it.
class QuantitiesNoteMapper {
  static const int _centsPerDollar = 100;
  static const int _basisPointsPerPercent = 100;

  /// Creates a mapper.
  const QuantitiesNoteMapper();

  /// Maps [configuration] to its note.
  QuantitiesNote map(MarkupConfiguration configuration) {
    if (configuration.overallType == MarkupType.granular) {
      return _hasCategoryMarkup(configuration)
          ? const QuantitiesNotePerCategoryMarkup()
          : const QuantitiesNoteNoMarkup();
    }
    final overall = configuration.overallValue;
    if (!_hasPrintableAmount(overall)) return const QuantitiesNoteNoMarkup();
    return switch (overall.type) {
      MarkupValueType.percentage => QuantitiesNotePercentMarkup(overall.value),
      MarkupValueType.amount => QuantitiesNoteAmountMarkup(
        _toCents(overall.value),
      ),
    };
  }

  int _toCents(double dollars) => (dollars * _centsPerDollar).round();

  bool _hasPrintableAmount(MarkupValue markup) => switch (markup.type) {
    MarkupValueType.percentage =>
      (markup.value * _basisPointsPerPercent).round() > 0,
    MarkupValueType.amount => _toCents(markup.value) > 0,
  };

  bool _hasCategoryMarkup(MarkupConfiguration configuration) => [
    configuration.materialValue,
    configuration.laborValue,
    configuration.equipmentValue,
  ].any((value) => value != null && _hasPrintableAmount(value));
}
