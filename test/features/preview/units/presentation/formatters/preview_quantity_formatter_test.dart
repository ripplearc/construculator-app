import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_quantity_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = AppLocalizationsEn();

  String print(double quantity, QuantityUnit unit) =>
      PreviewQuantityFormatter.withUnit(quantity, unit, l10n);

  group('number', () {
    final cases = <double, String>{
      0: '0',
      3: '3',
      13.25: '13.25',
      410.67: '410.67',
      1240.5: '1,240.5',
      1200: '1,200',
      1234567.891: '1,234,567.89',
      0.005: '0.01',
      1.005: '1.01',
      2.675: '2.68',
      0.004: '0',
      12.999: '13',
    };
    cases.forEach((quantity, printed) {
      test('$quantity prints as $printed', () {
        expect(PreviewQuantityFormatter.number(quantity, 'en'), printed);
      });
    });

    test('uses the separators of the locale', () {
      expect(PreviewQuantityFormatter.number(1240.5, 'de'), '1.240,5');
    });
  });

  group('a unit written as a word', () {
    test('is singular only for exactly 1', () {
      expect(print(1, QuantityUnit.sheets), '1 sheet');
      expect(print(1, QuantityUnit.days), '1 day');
      expect(print(1, QuantityUnit.rolls), '1 roll');
      expect(print(1, QuantityUnit.bags), '1 bag');
    });

    test('takes the plural for 0, decimals and larger numbers', () {
      expect(print(0, QuantityUnit.sheets), '0 sheets');
      expect(print(0.5, QuantityUnit.sheets), '0.5 sheets');
      expect(print(1.5, QuantityUnit.days), '1.5 days');
      expect(print(13.25, QuantityUnit.sheets), '13.25 sheets');
      expect(print(2, QuantityUnit.weeks), '2 weeks');
    });

    test('follows the printed number, so 1.004 is still 1 sheet', () {
      expect(print(1.004, QuantityUnit.sheets), '1 sheet');
      expect(print(1.006, QuantityUnit.sheets), '1.01 sheets');
    });
  });

  group('a short form or a symbol', () {
    test('never changes with the number', () {
      expect(print(1, QuantityUnit.hours), '1 h');
      expect(print(1200, QuantityUnit.hours), '1,200 h');
      expect(print(3, QuantityUnit.gallons), '3 gal');
      expect(print(1, QuantityUnit.squareFeet), '1 ft²');
      expect(print(410.67, QuantityUnit.squareFeet), '410.67 ft²');
    });
  });

  test('the order line follows the same plural rule', () {
    expect(
      PreviewQuantityFormatter.orderWithUnit(1, QuantityUnit.sheets, l10n),
      '1 sheet',
    );
    expect(
      PreviewQuantityFormatter.orderWithUnit(1250, QuantityUnit.sheets, l10n),
      '1,250 sheets',
    );
    expect(
      PreviewQuantityFormatter.orderWithUnit(4, QuantityUnit.gallons, l10n),
      '4 gal',
    );
  });

  test('every unit prints its own label for 2', () {
    final labels = {
      QuantityUnit.pieces: '2 pieces',
      QuantityUnit.meters: '2 m',
      QuantityUnit.squareMeters: '2 m²',
      QuantityUnit.cubicMeters: '2 m³',
      QuantityUnit.kilograms: '2 kg',
      QuantityUnit.tons: '2 t',
      QuantityUnit.liters: '2 L',
      QuantityUnit.hours: '2 h',
      QuantityUnit.days: '2 days',
      QuantityUnit.weeks: '2 weeks',
      QuantityUnit.boxes: '2 boxes',
      QuantityUnit.bags: '2 bags',
      QuantityUnit.rolls: '2 rolls',
      QuantityUnit.sheets: '2 sheets',
      QuantityUnit.feet: '2 ft',
      QuantityUnit.inches: '2 in',
      QuantityUnit.yards: '2 yd',
      QuantityUnit.linearFeet: '2 lin ft',
      QuantityUnit.squareFeet: '2 ft²',
      QuantityUnit.squareYards: '2 yd²',
      QuantityUnit.squares: '2 squares',
      QuantityUnit.cubicFeet: '2 ft³',
      QuantityUnit.cubicYards: '2 yd³',
      QuantityUnit.gallons: '2 gal',
      QuantityUnit.pounds: '2 lbs',
      QuantityUnit.shortTons: '2 tn',
      QuantityUnit.pairs: '2 pairs',
      QuantityUnit.dozens: '2 dozens',
      QuantityUnit.bundles: '2 bundles',
      QuantityUnit.pallets: '2 pallets',
      QuantityUnit.tubes: '2 tubes',
    };

    expect(labels.keys.toSet(), QuantityUnit.values.toSet());
    labels.forEach((unit, label) => expect(print(2, unit), label));
  });

  test('every word unit is singular for 1 and plural for 0', () {
    const words = {
      QuantityUnit.pieces: ('piece', 'pieces'),
      QuantityUnit.days: ('day', 'days'),
      QuantityUnit.weeks: ('week', 'weeks'),
      QuantityUnit.boxes: ('box', 'boxes'),
      QuantityUnit.bags: ('bag', 'bags'),
      QuantityUnit.rolls: ('roll', 'rolls'),
      QuantityUnit.sheets: ('sheet', 'sheets'),
      QuantityUnit.pairs: ('pair', 'pairs'),
      QuantityUnit.dozens: ('dozen', 'dozens'),
      QuantityUnit.bundles: ('bundle', 'bundles'),
      QuantityUnit.pallets: ('pallet', 'pallets'),
      QuantityUnit.tubes: ('tube', 'tubes'),
      QuantityUnit.squares: ('square', 'squares'),
    };

    words.forEach((unit, forms) {
      expect(print(1, unit), '1 ${forms.$1}');
      expect(print(0, unit), '0 ${forms.$2}');
    });
  });
}
