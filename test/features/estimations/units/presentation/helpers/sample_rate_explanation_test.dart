import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/helpers/sample_rate_explanation.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SampleRateExplanation.text', () {
    final l10n = AppLocalizationsEn();

    test('reads as the hint under the Rate field for a rate with a unit', () {
      expect(
        SampleRateExplanation.text(
          l10n,
          rate: 52,
          unit: Unit.gallons,
          itemName: 'interior paint',
        ),
        r'Saves $52.00 /gal to Your rates — it auto-fills next time you add '
        'interior paint.',
      );
    });

    test('names only the amount when there is no unit', () {
      expect(
        SampleRateExplanation.text(
          l10n,
          rate: 52,
          unit: null,
          itemName: 'interior paint',
        ),
        r'Saves $52.00 to Your rates — it auto-fills next time you add '
        'interior paint.',
      );
    });

    test('names the material in lower case, without the spaces at its '
        'ends', () {
      expect(
        SampleRateExplanation.text(
          l10n,
          rate: 52,
          unit: Unit.gallons,
          itemName: '  Interior Paint  ',
        ),
        endsWith(' next time you add interior paint.'),
      );
    });
  });
}
