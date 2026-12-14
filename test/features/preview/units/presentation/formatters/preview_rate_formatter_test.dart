import 'package:construculator/features/preview/presentation/formatters/preview_rate_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('prints a whole rate without decimals', () {
    expect(PreviewRateFormatter.format(15, 'en'), '15');
  });

  test('prints up to two decimals', () {
    expect(PreviewRateFormatter.format(12.5, 'en'), '12.5');
    expect(PreviewRateFormatter.format(7.25, 'en'), '7.25');
  });

  test('rounds a longer rate to two decimals', () {
    expect(PreviewRateFormatter.format(7.256, 'en'), '7.26');
  });

  test('groups thousands', () {
    expect(PreviewRateFormatter.format(1250, 'en'), '1,250');
  });
}
