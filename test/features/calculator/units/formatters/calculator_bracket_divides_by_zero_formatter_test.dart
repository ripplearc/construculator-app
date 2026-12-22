import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('CA-1600: a bracket that divides by zero reads "Division by zero" '
      'and how to change the 0, the ( ) never split over two lines', () {
    const alert = CalculatorBracketDividesByZeroToast();
    expect(labels.toastTitle(alert), 'Division by zero');
    expect(
      labels.toastBody(alert),
      'Press ⌫ until the 0 is gone. Type another number, then press '
      '(\u00a0).',
    );
  });
}
