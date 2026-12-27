import 'package:intl/intl.dart';

/// Formats the dates the Preview page prints, in the phone's time zone.
class PreviewDateFormatter {
  PreviewDateFormatter._();

  /// The send date in the pill and the notice, for example "Apr 22".
  ///
  /// The year is added for a send in an earlier year: "Apr 22, 2025".
  static String shortSendDate(
    DateTime sentAt,
    String locale, {
    required bool includeYear,
  }) {
    final format = includeYear
        ? DateFormat.yMMMd(locale)
        : DateFormat.MMMd(locale);
    return format.format(sentAt.toLocal());
  }

  /// The send date a screen reader says, for example "April 22".
  static String spokenSendDate(
    DateTime sentAt,
    String locale, {
    required bool includeYear,
  }) {
    final format = includeYear
        ? DateFormat.yMMMMd(locale)
        : DateFormat.MMMMd(locale);
    return format.format(sentAt.toLocal());
  }

  /// A date printed in the document, with its year: "Apr 22, 2026".
  static String documentDate(DateTime date, String locale) =>
      DateFormat.yMMMd(locale).format(date.toLocal());
}
