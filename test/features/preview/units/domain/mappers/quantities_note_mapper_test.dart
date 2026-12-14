import 'package:construculator/features/preview/domain/entities/quantities_note_entity.dart';
import 'package:construculator/features/preview/domain/mappers/quantities_note_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mapper = QuantitiesNoteMapper();

  MarkupConfiguration overall(MarkupValueType type, double value) =>
      MarkupConfiguration(
        overallType: MarkupType.overall,
        overallValue: MarkupValue(type: type, value: value),
      );

  MarkupConfiguration granular({
    MarkupValue? material,
    MarkupValue? labor,
    MarkupValue? equipment,
  }) => MarkupConfiguration(
    overallType: MarkupType.granular,
    overallValue: const MarkupValue(
      type: MarkupValueType.percentage,
      value: 15,
    ),
    materialValue: material,
    laborValue: labor,
    equipmentValue: equipment,
  );

  const percent = MarkupValueType.percentage;

  test('a percentage on the whole job names the percentage', () {
    expect(
      mapper.map(overall(percent, 15)),
      const QuantitiesNotePercentMarkup(15),
    );
  });

  test('a dollar amount on the whole job names the amount in cents', () {
    expect(
      mapper.map(overall(MarkupValueType.amount, 500)),
      const QuantitiesNoteAmountMarkup(50000),
    );
  });

  test('a dollar amount with cents is kept to the cent', () {
    expect(
      mapper.map(overall(MarkupValueType.amount, 12.35)),
      const QuantitiesNoteAmountMarkup(1235),
    );
  });

  test('a markup of zero is no markup', () {
    expect(mapper.map(overall(percent, 0)), const QuantitiesNoteNoMarkup());
    expect(
      mapper.map(overall(MarkupValueType.amount, 0)),
      const QuantitiesNoteNoMarkup(),
    );
  });

  test('a markup for each category says so, with one category set', () {
    expect(
      mapper.map(
        granular(equipment: const MarkupValue(type: percent, value: 5)),
      ),
      const QuantitiesNotePerCategoryMarkup(),
    );
    expect(
      mapper.map(granular(labor: const MarkupValue(type: percent, value: 5))),
      const QuantitiesNotePerCategoryMarkup(),
    );
    expect(
      mapper.map(
        granular(material: const MarkupValue(type: percent, value: 5)),
      ),
      const QuantitiesNotePerCategoryMarkup(),
    );
  });

  test('categories with no value or a value of zero are no markup', () {
    expect(mapper.map(granular()), const QuantitiesNoteNoMarkup());
    expect(
      mapper.map(granular(labor: const MarkupValue(type: percent, value: 0))),
      const QuantitiesNoteNoMarkup(),
    );
  });

  test('a category markup too small to print is no markup', () {
    expect(
      mapper.map(
        granular(labor: const MarkupValue(type: percent, value: 0.004)),
      ),
      const QuantitiesNoteNoMarkup(),
    );
    expect(
      mapper.map(
        granular(
          equipment: const MarkupValue(
            type: MarkupValueType.amount,
            value: 0.004,
          ),
        ),
      ),
      const QuantitiesNoteNoMarkup(),
    );
  });

  test('a dollar amount is rounded, not cut, to the cent', () {
    expect(
      mapper.map(overall(MarkupValueType.amount, 1.15)),
      const QuantitiesNoteAmountMarkup(115),
    );
  });

  test('a markup too small to print is no markup', () {
    expect(mapper.map(overall(percent, 0.004)), const QuantitiesNoteNoMarkup());
    expect(
      mapper.map(overall(MarkupValueType.amount, 0.004)),
      const QuantitiesNoteNoMarkup(),
    );
  });

  test('the smallest markup that prints is still named', () {
    expect(
      mapper.map(overall(percent, 0.005)),
      const QuantitiesNotePercentMarkup(0.005),
    );
    expect(
      mapper.map(overall(MarkupValueType.amount, 0.005)),
      const QuantitiesNoteAmountMarkup(1),
    );
  });
}
