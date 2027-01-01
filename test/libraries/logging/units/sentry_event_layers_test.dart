import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Matches a logger call that sends a Sentry event, also when the call is
/// split over lines. `Toast.error` and `Future.error` do not match.
final _sentryEventCall = RegExp(
  r'([lL]ogger(\(\))?|\.tag\([^)]*\))\s*\.(error|omg)\(',
);

void main() {
  test('no domain or presentation file sends a Sentry event, because the data '
      'layer already reported the failure', () {
    final upperLayers = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where(
          (file) =>
              file.path.contains('/domain/') ||
              file.path.contains('/presentation/'),
        );
    expect(upperLayers, isNotEmpty);

    final offenders = [
      for (final file in upperLayers)
        if (_sentryEventCall.hasMatch(file.readAsStringSync())) file.path,
    ];

    expect(offenders, isEmpty);
  });

  test('the check finds every way to write such a call', () {
    for (final call in [
      "_logger.error('x')",
      "_logger\n    .omg('x')",
      "AppLogger().error('x')",
      "AppLogger().tag('A').error('x')",
    ]) {
      expect(_sentryEventCall.hasMatch(call), isTrue, reason: call);
    }
    for (final call in ["Toast.error(context, 'x')", "Future.error('x')"]) {
      expect(_sentryEventCall.hasMatch(call), isFalse, reason: call);
    }
  });
}
