import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/url_launcher/url_launcher_impl.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/sentry_text_expectations.dart';

void main() {
  group('UrlLauncherImpl', () {
    late List<Uri> launchedUris;

    UrlLauncherImpl launcherWith(LaunchExternalApplication launch) =>
        // ignore: no_direct_instantiation, reason: the test hands in its own launch call, which the module cannot take
        UrlLauncherImpl(launch: launch);

    UrlLauncherImpl launcherThatOpens({required bool opens}) =>
        launcherWith((uri) async {
          launchedUris.add(uri);
          return opens;
        });

    setUp(() => launchedUris = []);

    test('hands the parsed URL to the platform and reports it opened', () async {
      final launcher = launcherThatOpens(opens: true);

      final opened = await launcher.openExternal('https://example.com/terms');

      expect(opened, isTrue);
      expect(launchedUris, [Uri.parse('https://example.com/terms')]);
    });

    test('reports false when no app can open the URL', () async {
      final launcher = launcherThatOpens(opens: false);

      final opened = await launcher.openExternal('https://example.com/terms');

      expect(opened, isFalse);
    });

    test('reports false instead of throwing when the platform fails', () async {
      // ignore: no_direct_instantiation, reason: the test hands in its own launch call, which the module cannot take
      final launcher = UrlLauncherImpl(
        launch: (_) async => throw PlatformException(code: 'ACTIVITY_NOT_FOUND'),
      );

      final opened = await launcher.openExternal('https://example.com/terms');

      expect(opened, isFalse);
    });

    test('reports false instead of throwing when the plugin is missing', () async {
      // ignore: no_direct_instantiation, reason: the test hands in its own launch call, which the module cannot take
      final launcher = UrlLauncherImpl(
        launch: (_) async => throw MissingPluginException('launch'),
      );

      final opened = await launcher.openExternal('https://example.com/terms');

      expect(opened, isFalse);
    });

    test('opens a URL a server row padded with whitespace', () async {
      final launcher = launcherThatOpens(opens: true);

      final opened = await launcher.openExternal(' https://example.com/terms\n');

      expect(opened, isTrue);
      expect(launchedUris, [Uri.parse('https://example.com/terms')]);
    });

    test('rejects a relative URL without reaching the platform', () async {
      final launcher = launcherThatOpens(opens: true);

      final opened = await launcher.openExternal('legal/terms');

      expect(opened, isFalse);
      expect(launchedUris, isEmpty);
    });

    test('rejects a non-web URL without reaching the platform', () async {
      final launcher = launcherThatOpens(opens: true);

      final opened = await launcher.openExternal('file:///etc/hosts');

      expect(opened, isFalse);
      expect(launchedUris, isEmpty);
    });

    test('rejects an unparsable URL without reaching the platform', () async {
      final launcher = launcherThatOpens(opens: true);

      final opened = await launcher.openExternal('https://[::1');

      expect(opened, isFalse);
      expect(launchedUris, isEmpty);
    });

    group('Sentry breadcrumbs', () {
      const privateSegment = 'private-token-4821';
      const logTag = '[UrlLauncherImpl]';
      late FakeSentryWrapper sentry;

      setUp(() {
        sentry = FakeSentryWrapper();
        AppLogger.setSentryWrapper(sentry);
      });

      tearDown(() => AppLogger.setSentryWrapper(null));

      List<String> breadcrumbMessages() =>
          sentry.breadcrumbs.map((b) => b.message).toList();

      test('a non-web URL is logged without the URL', () async {
        await launcherThatOpens(opens: true).openExternal('legal/$privateSegment');

        expect(breadcrumbMessages(), ['$logTag Cannot open link: not a web URL']);
        expectNoTextReachedSentry(sentry, privateSegment);
      });

      test('a URL no app can open is logged without the URL', () async {
        await launcherThatOpens(
          opens: false,
        ).openExternal('https://example.com/$privateSegment');

        expect(breadcrumbMessages(), ['$logTag No app could open the link']);
        expectNoTextReachedSentry(sentry, privateSegment);
      });

      test('a platform failure is logged without the URL', () async {
        await launcherWith(
          (_) async => throw PlatformException(
            code: 'ACTIVITY_NOT_FOUND',
            message:
                'No Activity found to handle Intent { '
                'act=android.intent.action.VIEW '
                'dat=https://example.com/$privateSegment }',
          ),
        ).openExternal('https://example.com/$privateSegment');

        expect(breadcrumbMessages(), [
          '$logTag Opening link failed: ACTIVITY_NOT_FOUND',
        ]);
        expect(sentry.breadcrumbs.single.data, {'error': 'PlatformException'});
        expectNoTextReachedSentry(sentry, privateSegment);
      });

      test('a missing plugin is logged without the URL', () async {
        await launcherWith(
          (_) async => throw MissingPluginException(
            'No implementation found for https://example.com/$privateSegment',
          ),
        ).openExternal('https://example.com/$privateSegment');

        expect(breadcrumbMessages(), [
          '$logTag Opening link failed: plugin missing',
        ]);
        expect(sentry.breadcrumbs.single.data, {
          'error': 'MissingPluginException',
        });
        expectNoTextReachedSentry(sentry, privateSegment);
      });
    });
  });
}
