import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('reads "Over 19,999,999.99" under a Too large chip, one an edit left '
      'in place of a result included, and Error under the others (CA-1571; '
      'decision tree rows 34 and 147)', () {
    String valueOf(ErrorChip chip) =>
        labels.valueText(CalculatorState(tape: Tape(chips: [chip])));
    expect(
      valueOf(const ErrorChip(CalculationError.outOfRange)),
      'Over 19,999,999.99',
    );
    expect(
      valueOf(
        const ErrorChip(CalculationError.outOfRange, replacesAResult: true),
      ),
      'Over 19,999,999.99',
    );
    expect(valueOf(const ErrorChip(CalculationError.dimensionError)), 'Error');
  });

  test('a chain below the limit reads "Below -19,999,999.99" on the display '
      'and on its card, with the keys in front (CA-1571; decision tree row '
      '707)', () {
    final below = _pressed('0−19999999×2=');
    expect(
      labels.valueText(CalculatorState(tape: below)),
      'Below -19,999,999.99',
    );
    expect(
      labels.toastHighlight(CalculatorState(bankedTape: below).toast!),
      '0 − 19999999 × 2 = Below -19,999,999.99',
    );
  });

  test('the card of a chain that fails for another reason names that reason, '
      'not the limit: 5 ÷ 0 + 2 (CA-1571)', () {
    final failed = _pressed('5÷0+2=');
    expect(failed.chips.last, isA<ErrorChip>());

    expect(
      labels.toastHighlight(CalculatorState(bankedTape: failed).toast!),
      '5 ÷ 0 + 2 = Division by zero',
    );
  });
}

Tape _pressed(String keys) {
  var tape = const Tape();
  for (final key in keys.split('')) {
    final outcome = switch (key) {
      '−' => tape.pressOperator(Operator.subtract),
      '×' => tape.pressOperator(Operator.multiply),
      '÷' => tape.pressOperator(Operator.divide),
      '+' => tape.pressOperator(Operator.add),
      '=' => tape.pressEquals(),
      _ => tape.typeDigit(key),
    };
    if (outcome case TapeChanged(tape: final next)) tape = next;
  }
  return tape;
}
