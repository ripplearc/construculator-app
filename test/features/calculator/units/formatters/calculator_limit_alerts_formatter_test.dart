import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('a key refused for the limit says why, on the side of zero the bracket '
      'is on (decision tree rows 46, 132, 149, 616 and 734)', () {
    final words = <CalculatorToast, (String, String)>{
      const CalculatorTooLargeToast(): (
        'Too large',
        'A number cannot be above 19,999,999.99. Press ⌫ to change a '
            'number, or C to start again.',
      ),
      const CalculatorTooManyDigitsToast(): (
        'A number can have up to 15 digits',
        'Press an operator or a unit key, or ⌫ to change the number.',
      ),
      const CalculatorBracketTooLargeToast(): (
        'Over 19,999,999.99',
        'Press ⌫ to change the numbers in the bracket.',
      ),
      const CalculatorBracketTooLargeToast(key: 'DMS'): (
        'Last D:M:S press did nothing',
        'The bracket is over 19,999,999.99. Press ⌫ to change the numbers '
            'in it.',
      ),
      const CalculatorBracketTooLargeToast(isBelow: true): (
        'Below -19,999,999.99',
        'Press ⌫ to change the numbers in the bracket.',
      ),
      const CalculatorBracketTooLargeToast(key: 'DMS', isBelow: true): (
        'Last D:M:S press did nothing',
        'The bracket is below -19,999,999.99. Press ⌫ to change the numbers '
            'in it.',
      ),
    };
    for (final MapEntry(key: toast, value: (title, body)) in words.entries) {
      expect(labels.toastTitle(toast), title, reason: '$toast');
      expect(labels.toastBody(toast), body, reason: '$toast');
    }
  });
}
