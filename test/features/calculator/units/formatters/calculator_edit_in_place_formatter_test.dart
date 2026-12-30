import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('a chip tapped while ÷ waits for its divisor reads in the words of '
      'decision tree row 554', () {
    const divisor = CalculatorTypeADivisorFirstToast();
    expect(labels.toastTitle(divisor), 'Type a divisor first');
    expect(labels.toastBody(divisor), 'Or press + to change the ÷');
  });

  test('CA-1623: a digit refused on a reopened fraction and = with nothing '
      'to compute read in the words of decision tree rows 642 and 304', () {
    const notAdded = CalculatorDigitNotAddedToast(digit: '5', value: '3/4in');
    expect(labels.toastTitle(notAdded), '5 was not added to 3/4in');
    expect(
      labels.toastBody(notAdded),
      'A fraction ends the number. Press ⌫ until 3/4in is gone, then type '
      'the new size.',
    );
    const nothing = CalculatorNothingToComputeToast(value: '18ft');
    expect(labels.toastTitle(nothing), 'Nothing to compute yet');
    expect(
      labels.toastBody(nothing),
      '18ft is a value, not a calculation. Press an operator (× ÷ + −) to '
      'start one, or name values with function keys (Length, Width…) and = '
      "answers the strip's top suggestion.",
    );
  });
}
