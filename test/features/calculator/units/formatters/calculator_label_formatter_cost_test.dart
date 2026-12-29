import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The words of a cost's price and waste pills, of the editors they open and
/// of the Alerts of a write the store refused (CA-1633).
void main() {
  final l10n = AppLocalizationsEn();
  final labels = CalculatorLabelFormatter(l10n);

  group('CalculatorLabelFormatter, the pills under a cost', () {
    test('a cost\'s rate and waste are drawn as editable pills, the rate '
        'alone, each saying what a tap does, and the editor they open '
        'is titled and labelled for its number (CA-1633; row 233)', () {
      const rate = CalculatorCostPill(
        id: DependentKeyId.rate,
        text: '\$12.30/ft²',
        editorValue: '12.3',
      );
      const waste = CalculatorCostPill(
        id: DependentKeyId.waste,
        text: '7%',
        editorValue: '7',
      );
      const stored = CostRate(unit: RateUnit.squareFoot, dollars: 12.3);

      final ratePill = labels.dependentKey(rate, onPressed: () {});
      final wastePill = labels.dependentKey(waste, onPressed: () {});

      expect(ratePill.label, isEmpty);
      expect(ratePill.value, '\$12.30/ft²');
      expect(ratePill.kind, CoreDependentKeyKind.editable);
      expect(ratePill.semanticsHint, l10n.calculatorPillEditRateHint);
      expect(wastePill.label, l10n.calculatorPillWaste);
      expect(wastePill.value, '7%');
      expect(wastePill.semanticsHint, l10n.calculatorPillEditWasteHint);
      expect(labels.costEditorTitle(rate), l10n.calculatorRateEditorTitle);
      expect(
        labels.costEditorField(rate, stored),
        l10n.calculatorRateEditorField('ft²'),
      );
      expect(labels.costEditorTitle(waste), l10n.calculatorWasteEditorTitle);
      expect(
        labels.costEditorField(waste, stored),
        l10n.calculatorWasteEditorField,
      );
    });

    test('the price pill reads "\$12.30/ft²" alone (design owner, 20 '
        'December 2026) and a waste of 0% "Add waste"; the editors are titled '
        '"Edit rate" over "Rate per ft²" and "Edit waste" over "Waste (%)" '
        '(rows 233, 235 and 628)', () {
      const noWaste = CalculatorCostPill(
        id: DependentKeyId.waste,
        text: null,
        editorValue: '0',
      );
      const rate = CalculatorCostPill(
        id: DependentKeyId.rate,
        text: '\$12.30/ft²',
        editorValue: '12.3',
      );
      const stored = CostRate(unit: RateUnit.squareFoot, dollars: 12.3);

      final ratePill = labels.dependentKey(rate, onPressed: () {});
      final addWaste = labels.dependentKey(noWaste, onPressed: () {});

      expect((ratePill.label, ratePill.value), ('', '\$12.30/ft²'));
      expect((addWaste.label, addWaste.value), ('', 'Add waste'));
      expect(addWaste.kind, CoreDependentKeyKind.editable);
      expect(addWaste.semanticsHint, l10n.calculatorPillEditWasteHint);
      expect(labels.costEditorTitle(rate), 'Edit rate');
      expect(labels.costEditorField(rate, stored), 'Rate per ft²');
      expect(labels.costEditorTitle(noWaste), 'Edit waste');
      expect(labels.costEditorField(noWaste, stored), 'Waste (%)');
    });

    test('each editor says why it stays open: an example of its own number '
        'for a field that is no number, one text for a number that is too '
        'large, and nothing for a number it takes', () {
      const rate = CalculatorCostPill(
        id: DependentKeyId.rate,
        text: '\$12.30/ft²',
        editorValue: '12.3',
      );
      const waste = CalculatorCostPill(
        id: DependentKeyId.waste,
        text: '7%',
        editorValue: '7',
      );
      const notANumber = CalculatorCostEntryRefusal.notANumber;
      const tooLarge = CalculatorCostEntryRefusal.tooLarge;

      expect(
        labels.costEditorError(rate, notANumber),
        'Type only a number, for example 2.50.',
      );
      expect(
        labels.costEditorError(waste, notANumber),
        'Type only a number, for example 12.5.',
      );
      for (final pill in const [rate, waste]) {
        expect(
          labels.costEditorError(pill, tooLarge),
          l10n.calculatorCostEditorTooLargeError,
        );
        expect(labels.costEditorError(pill, null), isNull);
      }
    });

    test('"Rate not saved" and "Waste not saved" name the number the store '
        'refused (rows 505 and 525)', () {
      const rate = CalculatorRateNotSavedToast();
      const waste = CalculatorWasteNotSavedToast();

      expect(labels.toastTitle(rate), 'Rate not saved');
      expect(labels.toastBody(rate), 'This rate was not saved. Try again.');
      expect(labels.toastTitle(waste), 'Waste not saved');
      expect(labels.toastBody(waste), 'This waste was not saved. Try again.');
    });
  });
}
