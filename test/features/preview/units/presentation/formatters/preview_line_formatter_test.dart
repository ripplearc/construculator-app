import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_line_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

PreviewPriceLine _line({
  double quantity = 16,
  String quantityUnit = 'h',
  int? unitPriceCents = 5200,
  String rateUnit = 'h',
  int? deliveryFeeCents,
}) => PreviewPriceLine(
  id: 'line',
  name: 'Line',
  quantity: quantity,
  quantityUnit: quantityUnit,
  amountCents: 0,
  unitPriceCents: unitPriceCents,
  rateUnit: rateUnit,
  deliveryFeeCents: deliveryFeeCents,
);

void main() {
  final l10n = AppLocalizationsEn();

  String format(PreviewPriceLine line) =>
      PreviewLineFormatter.format(line, l10n);

  test('a line with no unit price prints its quantity and unit', () {
    expect(
      format(
        _line(quantity: 410.67, quantityUnit: 'ft²', unitPriceCents: null),
      ),
      '410.67 ft²',
    );
  });

  test('a whole quantity prints without decimals', () {
    expect(
      format(_line(quantity: 3, quantityUnit: 'gal', unitPriceCents: null)),
      '3 gal',
    );
  });

  test('a quantity keeps two decimals at most', () {
    expect(
      format(
        _line(quantity: 13.25, quantityUnit: 'sheets', unitPriceCents: null),
      ),
      '13.25 sheets',
    );
    expect(
      format(_line(quantity: 2.456, quantityUnit: 'h', unitPriceCents: null)),
      '2.46 h',
    );
  });

  test('a thousand separator shows in a large quantity', () {
    expect(
      format(_line(quantity: 1250, quantityUnit: 'ft²', unitPriceCents: null)),
      '1,250 ft²',
    );
  });

  test('a quantity with no unit prints the number alone', () {
    expect(
      format(_line(quantity: 2, quantityUnit: '', unitPriceCents: null)),
      '2',
    );
  });

  test('a line with a unit price prints it after the quantity', () {
    expect(format(_line()), '16 h at \$52.00/h');
  });

  test('a delivery fee prints in the same line', () {
    expect(
      format(
        _line(
          quantity: 4,
          quantityUnit: 'days',
          unitPriceCents: 14500,
          rateUnit: 'day',
          deliveryFeeCents: 8500,
        ),
      ),
      '4 days at \$145.00/day + \$85.00 delivery',
    );
  });

  test('a marked-up unit price prints to the cent', () {
    expect(format(_line(unitPriceCents: 5980)), '16 h at \$59.80/h');
  });

  test('a quantity of 0 prints as 0', () {
    expect(
      format(_line(quantity: 0, quantityUnit: 'h', unitPriceCents: null)),
      '0 h',
    );
  });

  test('a delivery fee shows to the cent', () {
    expect(
      format(_line(deliveryFeeCents: 8505)),
      r'16 h at $52.00/h + $85.05 delivery',
    );
  });
}
