import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('"Already in {unit}" on a result: an area points at ×, a volume at '
      'the key that shows another cubic unit, a length in feet at Inch, and '
      'any other length, a weight, board feet and acres at no key (CA-1624; '
      'decision tree rows 48, 59, 141, 303 and 653)', () {
    for (final (toast, title, body) in const [
      (
        CalculatorAlreadyInUnitToast(
          value: Area(120.0 * 144 * 64 * 64),
          valueText: '120ft²',
          unit: Unit.foot,
        ),
        'Already in square feet',
        'Feet does not turn 120ft² into ft³. For a volume, press ×, then '
            'type the depth.',
      ),
      (
        CalculatorAlreadyInUnitToast(
          value: Area(1, unit: Unit.metre),
          valueText: '6m²',
          unit: Unit.metre,
        ),
        'Already in square meters',
        'm does not turn 6m² into m³. For a volume, press ×, then type the '
            'depth.',
      ),
      (
        CalculatorAlreadyInUnitToast(
          value: Volume(450),
          valueText: '450ft³',
          unit: Unit.foot,
          otherUnit: Unit.yard,
        ),
        'Already in cubic feet',
        '450ft³ is already in cubic feet. Press Yards to see it in cubic '
            'yards.',
      ),
      (
        CalculatorAlreadyInUnitToast(
          value: Length(9600, unit: Unit.footInch),
          valueText: '12ft 6in',
          unit: Unit.foot,
          otherUnit: Unit.inch,
        ),
        'Already in feet',
        '12ft 6in is already in feet and inches. Press Inch to see it in '
            'inches.',
      ),
      (
        CalculatorAlreadyInUnitToast(
          value: Length(9600, unit: Unit.foot),
          valueText: '12.50ft',
          unit: Unit.foot,
          otherUnit: Unit.inch,
        ),
        'Already in feet',
        '12.50ft is already in feet. Press Inch to see it in inches.',
      ),
      (
        CalculatorAlreadyInUnitToast(
          value: Length(15118, unit: Unit.metre),
          valueText: '6m',
          unit: Unit.metre,
        ),
        'Already in meters',
        '6m is already in meters.',
      ),
      (
        CalculatorAlreadyInUnitToast(
          value: Weight(600),
          valueText: '6lbs',
          unit: Unit.pound,
        ),
        'Already in pounds',
        '6lbs is already in pounds.',
      ),
      (
        CalculatorAlreadyInUnitToast(
          value: Volume(12.5, unit: Unit.boardFoot),
          valueText: '150bf',
          unit: Unit.boardFoot,
        ),
        'Already in board feet',
        '150bf is already in board feet.',
      ),
      (
        CalculatorAlreadyInUnitToast(
          value: Area(2 * 43560.0 * 144 * 64 * 64, unit: Unit.acre),
          valueText: '2acre',
          unit: Unit.acre,
        ),
        'Already in acres',
        '2acre is already in acres.',
      ),
    ]) {
      expect(labels.toastTitle(toast), title);
      expect(labels.toastBody(toast), body);
    }
  });

  test('a length key is named as the keyboard writes it', () {
    for (final (unit, body) in const [
      (Unit.foot, 'Feet does not turn 6ft² into ft³.'),
      (Unit.inch, 'Inch does not turn 6in² into in³.'),
      (Unit.yard, 'Yards does not turn 6yd² into yd³.'),
      (Unit.metre, 'm does not turn 6m² into m³.'),
      (Unit.centimetre, 'cm does not turn 6cm² into cm³.'),
      (Unit.millimetre, 'mm does not turn 6mm² into mm³.'),
    ]) {
      expect(
        labels.toastBody(
          CalculatorAlreadyInUnitToast(
            value: Area(1, unit: unit),
            valueText: '6${unit.suffix}²',
            unit: unit,
          ),
        ),
        startsWith(body),
      );
    }
  });

  test('"Already in cubic yards" points at Feet (CA-1625; decision tree row '
      '640)', () {
    const toast = CalculatorAlreadyInUnitToast(
      value: Volume(450, unit: Unit.yard),
      valueText: '16.67yd³',
      unit: Unit.yard,
      otherUnit: Unit.foot,
    );
    expect(labels.toastTitle(toast), 'Already in cubic yards');
    expect(
      labels.toastBody(toast),
      '16.67yd³ is already in cubic yards. Press Feet to see it in cubic '
      'feet.',
    );
  });
}
