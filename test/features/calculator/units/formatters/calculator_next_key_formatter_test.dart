import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('after ÷ 0 "{Key} needs a length" starts with the C key, and an '
      'area or a volume key names its own fix (CA-1625; decision tree row '
      '649)', () {
    for (final (key, title, body) in const [
      (
        MaterialsKey.fence,
        'Fence needs a length',
        'Press C to start again. Then type a Length, such as Length 75ft.',
      ),
      (
        MaterialsKey.drywall,
        'Drywall needs an area',
        'Press C to start again. Work out an area first, such as 18ft × 4ft.',
      ),
      (
        MaterialsKey.cost,
        'Cost needs an area',
        'Press C to start again. Work out an area first, such as 18ft × 4ft.',
      ),
      (
        MaterialsKey.weight,
        'Weight needs a volume',
        'Press C to start again. Work out a volume first, such as 18ft × 4ft '
            '× 2ft.',
      ),
    ]) {
      final toast = CalculatorMaterialsKeyNeedsToast(
        key: key,
        afterDivisionByZero: true,
      );
      expect(labels.toastTitle(toast), title);
      expect(labels.toastBody(toast), body);
    }
  });

  test('a digit after a finished value reads "Add an operator first" / '
      '"Press +, −, × or ÷ first." (CA-1625; decision tree rows 47 and '
      '574)', () {
    const toast = CalculatorAddAnOperatorFirstToast();
    expect(labels.toastTitle(toast), 'Add an operator first');
    expect(labels.toastBody(toast), 'Press +, −, × or ÷ first.');
  });
}
