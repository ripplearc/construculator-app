import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:flutter_test/flutter_test.dart';

/// The text [sentry] recorded: breadcrumb messages and data values, captured
/// exceptions and their contexts, and captured message texts. Tags and stack
/// traces are not included.
List<String> loggedTexts(FakeSentryWrapper sentry) => [
  for (final breadcrumb in sentry.breadcrumbs) ...[
    breadcrumb.message,
    ...?breadcrumb.data?.values.map((value) => '$value'),
  ],
  for (final captured in sentry.exceptions) ...[
    '${captured.exception}',
    '${captured.contexts}',
  ],
  for (final captured in sentry.messages) captured.message,
];

/// Fails when [text] appears in [loggedTexts], in any letter case and also
/// URL-encoded, as it does inside a request URL. Also fails when nothing was
/// logged, so a test cannot pass by never reaching the log call.
void expectNoLoggedText(FakeSentryWrapper sentry, String text) {
  final texts = loggedTexts(sentry);
  expect(texts, isNotEmpty);
  final forbidden = {
    text,
    Uri.encodeComponent(text),
  }.map((variant) => variant.toLowerCase());
  for (final logged in texts) {
    for (final variant in forbidden) {
      expect(logged.toLowerCase(), isNot(contains(variant)));
    }
  }
}
