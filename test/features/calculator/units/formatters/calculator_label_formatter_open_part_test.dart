import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('a compound part with no unit yet is titled by its number and told '
      'the key that closes it, "or =" only under a dimension key with an '
      'inch part under 12; = on a part too large keeps the title and names '
      'only the unit key (decision tree rows 77, 101, 337 and 547)', () {
    const bare = CalculatorPartHasNoUnitYetToast(
      number: '5',
      value: '12ft 5in',
      unit: Unit.inch,
      offersEquals: false,
    );
    const named = CalculatorPartHasNoUnitYetToast(
      number: '8',
      value: '10ft 8in',
      unit: Unit.inch,
      offersEquals: true,
    );
    const tooLarge = CalculatorPartHasNoUnitYetToast(
      number: '50',
      value: '9ft 50in',
      unit: Unit.inch,
      offersEquals: false,
    );
    const metric = CalculatorPartHasNoUnitYetToast(
      number: '5',
      value: '1m 5cm',
      unit: Unit.centimetre,
      offersEquals: false,
    );
    const onEquals = CalculatorPartHasNoUnitYetToast(
      number: '55',
      value: '12ft 55in',
      unit: Unit.inch,
      offersEquals: false,
      refusedEquals: true,
    );

    expect(labels.toastTitle(bare), '5 has no unit yet');
    expect(
      labels.toastBody(bare),
      'Press Inch for 12ft 5in. Or press ⌫, then + or ×.',
    );
    expect(labels.toastTitle(named), '8 has no unit yet');
    expect(
      labels.toastBody(named),
      'Press Inch or = for 10ft 8in. Or press ⌫, then + or ×.',
    );
    expect(labels.toastTitle(tooLarge), '50 has no unit yet');
    expect(
      labels.toastBody(tooLarge),
      'Press Inch for 9ft 50in. Or press ⌫, then + or ×.',
    );
    expect(
      labels.toastBody(metric),
      'Press cm for 1m 5cm. Or press ⌫, then + or ×.',
    );
    expect(labels.toastTitle(onEquals), '55 has no unit yet');
    expect(labels.toastBody(onEquals), 'Press Inch for 12ft 55in.');
  });

  test('a metric key on a part typed after feet reads "Can\'t append '
      '<unit> here" / "A value stays in one system. …", and a weight key '
      '"Can\'t add a weight here" / "<typed> is a length. …" (decision '
      'tree rows 69 and 73)', () {
    const metres = CalculatorPartRefusesUnitToast(
      refusedUnit: Unit.metre,
      typed: '12ft 5',
      value: '12ft 5in',
      unit: Unit.inch,
    );
    const centimetres = CalculatorPartRefusesUnitToast(
      refusedUnit: Unit.centimetre,
      typed: '3yd 2',
      value: '3yd 2ft',
      unit: Unit.foot,
    );
    const pounds = CalculatorPartRefusesUnitToast(
      refusedUnit: Unit.pound,
      typed: '12ft 5',
      value: '12ft 5in',
      unit: Unit.inch,
    );

    expect(labels.toastTitle(metres), "Can't append meters here");
    expect(
      labels.toastBody(metres),
      'A value stays in one system. Press Inch to finish 12ft 5in.',
    );
    expect(labels.toastTitle(centimetres), "Can't append centimeters here");
    expect(
      labels.toastBody(centimetres),
      'A value stays in one system. Press Feet to finish 3yd 2ft.',
    );
    expect(labels.toastTitle(pounds), "Can't add a weight here");
    expect(
      labels.toastBody(pounds),
      '12ft 5 is a length. Press Inch to finish 12ft 5in.',
    );
  });

  test('a unit key under Sides names the key and the count, and points at '
      'Diameter, or at = once Diameter or Radius is on the tape (decision '
      'tree row 595; acceptance criterion 7)', () {
    const metres = CalculatorSidesTakesACountToast(
      unit: Unit.metre,
      count: '6',
      hasItsSize: false,
    );
    const boardFeet = CalculatorSidesTakesACountToast(
      unit: Unit.boardFoot,
      count: '12',
      hasItsSize: true,
    );

    expect(labels.toastTitle(metres), 'Last m press did nothing');
    expect(
      labels.toastBody(metres),
      'Sides is a count. 6 means 6 sides. For the size, press Diameter.',
    );
    expect(labels.toastTitle(boardFeet), 'Last Bd Ft press did nothing');
    expect(
      labels.toastBody(boardFeet),
      'Sides is a count. 12 means 12 sides, with no unit. Press = for the '
      'answer.',
    );
  });
}
