import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('a size already in the list is refused as typed and as the list writes '
      'it, or once when both read the same (rows 496 and 780)', () {
    expect(
      labels.sizeAlreadyListedError(
        const CalculatorListedSize(typed: '4ft x 8ft', listedAs: '48in x 96in'),
      ),
      '4ft x 8ft is already in the list as 48in x 96in.',
    );
    expect(
      labels.sizeAlreadyListedError(
        const CalculatorListedSize(
          typed: '48in x 96in',
          listedAs: '48in x 96in',
        ),
      ),
      '48in x 96in is already in the list.',
    );
  });
}
