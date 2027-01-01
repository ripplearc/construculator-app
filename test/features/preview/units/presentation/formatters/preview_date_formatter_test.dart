import 'package:construculator/features/preview/presentation/formatters/preview_date_formatter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  final sentAt = DateTime(2026, 4, 22, 9, 30);

  setUpAll(() => initializeDateFormatting('en'));

  test('the short send date leaves out the year of this year', () {
    expect(
      PreviewDateFormatter.shortSendDate(sentAt, 'en', includeYear: false),
      'Apr 22',
    );
  });

  test('the short send date adds an earlier year', () {
    expect(
      PreviewDateFormatter.shortSendDate(sentAt, 'en', includeYear: true),
      'Apr 22, 2026',
    );
  });

  test('the spoken send date writes the month out', () {
    expect(
      PreviewDateFormatter.spokenSendDate(sentAt, 'en', includeYear: false),
      'April 22',
    );
  });

  test('the spoken send date adds an earlier year', () {
    expect(
      PreviewDateFormatter.spokenSendDate(sentAt, 'en', includeYear: true),
      'April 22, 2026',
    );
  });

  test('a date in the document always has its year', () {
    expect(PreviewDateFormatter.documentDate(sentAt, 'en'), 'Apr 22, 2026');
  });

  test('a time saved in UTC prints the day it is on the phone', () {
    for (final local in [
      DateTime(2026, 4, 22, 0, 30),
      DateTime(2026, 4, 22, 23, 30),
    ]) {
      expect(
        PreviewDateFormatter.documentDate(local.toUtc(), 'en'),
        'Apr 22, 2026',
      );
    }
  });
}
