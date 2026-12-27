import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CalculatorLabelFormatter.suggestionText: a chip states the stored '
      'fact it used inside it (term 2.10; decision tree rows 231 and 588)', () {
    final labels = CalculatorLabelFormatter(AppLocalizationsEn());

    CalculatorSuggestion offer(
      CalculatorSuggestionKind kind,
      String text, {
      String? basis,
    }) => CalculatorSuggestion(
      key: kind == CalculatorSuggestionKind.cost ? 'Cost' : 'Weight',
      value: const Scalar(1),
      kind: kind,
      text: text,
      basis: basis,
    );

    test('a weight names its material and a cost its rate, in brackets', () {
      expect(
        labels.suggestionText(
          offer(
            CalculatorSuggestionKind.materialWeight,
            '4.05 ton',
            basis: 'concrete',
          ),
        ),
        '4.05 ton (concrete)',
      );
      expect(
        labels.suggestionText(
          offer(
            CalculatorSuggestionKind.cost,
            '\$300.00',
            basis: '\$150.00/yd³',
          ),
        ),
        '\$300.00 (\$150.00/yd³)',
      );
    });

    test('a chip with no stored fact, or an answer, reads its value alone', () {
      expect(
        labels.suggestionText(offer(CalculatorSuggestionKind.cost, '\$300.00')),
        '\$300.00',
      );
      expect(
        labels.suggestionText(
          offer(CalculatorSuggestionKind.answer, '21.93ft', basis: 'x'),
        ),
        '21.93ft',
      );
    });
  });
}
