import 'package:construculator/features/preview/presentation/formatters/preview_money_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('prints whole cents as dollars with two decimals', () {
    expect(PreviewMoneyFormatter.format(165423, 'en'), r'$1,654.23');
  });

  test('keeps the zeros of a whole dollar amount', () {
    expect(PreviewMoneyFormatter.format(83200, 'en'), r'$832.00');
  });

  test('prints an amount under one dollar', () {
    expect(PreviewMoneyFormatter.format(5, 'en'), r'$0.05');
  });

  test('prints zero', () {
    expect(PreviewMoneyFormatter.format(0, 'en'), r'$0.00');
  });

  test('groups the thousands of a large amount', () {
    expect(PreviewMoneyFormatter.format(256975306, 'en'), r'$2,569,753.06');
  });
}
