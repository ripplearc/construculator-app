import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  test('"Not saved to history" and "Still in history" name the tape as '
      'its card does, and an unfinished one as typed (CA-1555; decision '
      'tree row 600)', () {
    const area = CalculatorTapeName(
      card: CalculatorSavedToHistoryToast(
        resultKey: 'Area',
        resultText: '120ft²',
        carriedForward: false,
      ),
      steps: [],
    );
    const unfinished = CalculatorTapeName(
      card: CalculatorSavedToHistoryToast(
        resultKey: null,
        resultText: null,
        carriedForward: false,
      ),
      steps: [
        CalculatorTypedStep(text: '12'),
        CalculatorTypedStep(operator: Operator.multiply, text: '5'),
        CalculatorTypedStep(operator: Operator.add, text: ''),
      ],
    );
    const notSaved = CalculatorNotSavedToHistoryToast(area);
    expect(labels.toastTitle(notSaved), 'Not saved to history');
    expect(
      labels.toastBody(notSaved),
      'Area 120ft² is not in history. Write it down if you need it.',
    );
    expect(
      labels.toastBody(const CalculatorNotSavedToHistoryToast(unfinished)),
      '12 × 5 + is not in history. Write it down if you need it.',
    );
    expect(
      labels.toastBody(
        const CalculatorNotSavedToHistoryToast(
          CalculatorTapeName(
            card: CalculatorSavedToHistoryToast(
              resultKey: null,
              resultText: null,
              carriedForward: false,
            ),
            steps: [CalculatorTypedStep(key: 'Length', text: '12ft')],
          ),
        ),
      ),
      'Length 12ft is not in history. Write it down if you need it.',
    );
    expect(labels.toastHighlight(notSaved), isNull);
    const stillIn = CalculatorStillInHistoryToast(area);
    expect(labels.toastTitle(stillIn), 'Still in history');
    expect(
      labels.toastBody(stillIn),
      'Area 120ft² is back on screen. It is also still in history.',
    );
    expect(notSaved, isNot(const CalculatorNotSavedToHistoryToast(unfinished)));
    expect(stillIn, isNot(const CalculatorStillInHistoryToast(unfinished)));
  });
}
