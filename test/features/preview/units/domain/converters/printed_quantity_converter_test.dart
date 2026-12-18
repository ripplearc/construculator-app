import 'package:construculator/features/preview/domain/converters/printed_quantity_converter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PrintedQuantityConverter.toHundredths', () {
    final cases = <double, int>{
      0: 0,
      13: 1300,
      13.25: 1325,
      410.67: 41067,
      0.004: 0,
      0.0049: 0,
      0.0050001: 1,
      0.005: 1,
      0.015: 2,
      1.005: 101,
      2.675: 268,
      0.994: 99,
      1240.5: 124050,
    };
    cases.forEach((quantity, hundredths) {
      test('$quantity prints as $hundredths hundredths', () {
        expect(PrintedQuantityConverter.toHundredths(quantity), hundredths);
      });
    });
  });
}
