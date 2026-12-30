import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('a fraction typed after feet is titled by the fraction and its body '
      'names the Inch key, the compound it makes and the fraction that ⌫ '
      'takes away (decision tree row 186)', () {
    const half = CalculatorFractionHasNoUnitYetToast(
      fraction: '1/2',
      value: '5ft 1/2in',
    );
    const sixteenth = CalculatorFractionHasNoUnitYetToast(
      fraction: '1/16',
      value: '10.5ft 1/16in',
    );

    expect(labels.toastTitle(half), '1/2 has no unit yet');
    expect(
      labels.toastBody(half),
      'Press Inch for 5ft 1/2in. Or press ⌫ until the 1/2 is gone.',
    );
    expect(labels.toastTitle(sixteenth), '1/16 has no unit yet');
    expect(
      labels.toastBody(sixteenth),
      'Press Inch for 10.5ft 1/16in. Or press ⌫ until the 1/16 is gone.',
    );
  });
}
