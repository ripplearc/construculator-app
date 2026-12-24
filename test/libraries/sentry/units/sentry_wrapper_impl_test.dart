// ignore_for_file: no_direct_instantiation

import 'dart:async';

import 'package:construculator/libraries/config/env_constants.dart';
import 'package:construculator/libraries/config/env_loader_impl.dart';
import 'package:construculator/libraries/config/testing/fake_app_config.dart';
import 'package:construculator/libraries/config/testing/fake_env_loader.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/sentry/sentry_wrapper_impl.dart';
import 'package:construculator/libraries/sentry/testing/fake_sentry_sdk.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  group('SentryWrapperImpl', () {
    const testDsn = 'https://key@sentry.example.com/1';

    late FakeEnvLoader fakeEnvLoader;
    late FakeAppConfig fakeConfig;
    late FakeSentrySdk fakeSentrySdk;
    late SentryWrapperImpl sentryWrapper;

    setUp(() {
      fakeEnvLoader = FakeEnvLoader();
      fakeConfig = FakeAppConfig();
      fakeSentrySdk = FakeSentrySdk();
      sentryWrapper = SentryWrapperImpl(
        envLoader: fakeEnvLoader,
        config: fakeConfig,
        sentrySdk: fakeSentrySdk,
      );
    });

    tearDown(() {
      fakeEnvLoader.clearEnvVars();
      fakeSentrySdk.reset();
    });

    Future<void> initializeWithDsn() async {
      fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);
      await sentryWrapper.initialize(() {});
    }

    group('initialize', () {
      Future<String> consoleOutputOfInitialize() async {
        final lines = <String>[];
        await runZoned(
          () => sentryWrapper.initialize(() {}),
          zoneSpecification: ZoneSpecification(
            print: (self, parent, zone, line) => lines.add(line),
          ),
        );
        return lines.join('\n');
      }

      test('says on the console that Sentry is off when DSN is missing',
          () async {
        final output = await consoleOutputOfInitialize();

        expect(output, contains('Sentry is off: SENTRY_DSN is empty'));
      });

      test('says on the console that Sentry is off when DSN is empty',
          () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, '');

        final output = await consoleOutputOfInitialize();

        expect(output, contains('Sentry is off: SENTRY_DSN is empty'));
      });

      test('stays off when DSN is only spaces', () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, '   ');

        final output = await consoleOutputOfInitialize();

        expect(output, contains('Sentry is off: SENTRY_DSN is empty'));
        expect(fakeSentrySdk.initCallCount, 0);
      });

      test('stays off for the empty DSN line that CI writes', () async {
        dotenv.loadFromString(envString: 'SENTRY_DSN=""');
        addTearDown(dotenv.clean);
        sentryWrapper = SentryWrapperImpl(
          envLoader: EnvLoaderImpl(),
          config: fakeConfig,
          sentrySdk: fakeSentrySdk,
        );

        final output = await consoleOutputOfInitialize();

        expect(output, contains('Sentry is off: SENTRY_DSN is empty'));
        expect(fakeSentrySdk.initCallCount, 0);
      });

      test('passes the DSN to the SDK without spaces around it', () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, ' $testDsn\n');

        await sentryWrapper.initialize(() {});

        expect(fakeSentrySdk.lastConfiguredOptions?.dsn, testDsn);
      });

      test('does not say Sentry is off when DSN is configured', () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);

        final output = await consoleOutputOfInitialize();

        expect(output, isNot(contains('Sentry is off')));
      });

      test('removes URL query strings from breadcrumbs and events', () async {
        await initializeWithDsn();
        final options = fakeSentrySdk.lastConfiguredOptions;
        if (options == null) fail('Sentry was not configured');
        final beforeBreadcrumb = options.beforeBreadcrumb;
        final beforeSend = options.beforeSend;
        if (beforeBreadcrumb == null) fail('beforeBreadcrumb was not set');
        if (beforeSend == null) fail('beforeSend was not set');

        final breadcrumb = beforeBreadcrumb(
          Breadcrumb(message: 'GET https://a.test/t?search_term=eq.jane'),
          Hint(),
        );
        final event = await beforeSend(
          SentryEvent(
            exceptions: [
              SentryException(
                type: 'ClientException',
                value: 'uri=https://a.test/t?search_term=eq.jane',
              ),
            ],
          ),
          Hint(),
        );

        if (breadcrumb == null) fail('the breadcrumb was dropped');
        if (event == null) fail('the event was dropped');
        final exceptions = event.exceptions;
        if (exceptions == null) fail('the event lost its exceptions');
        expect(breadcrumb.message, 'GET https://a.test/t');
        expect(exceptions.single.value, 'uri=https://a.test/t');
      });

      test('skips SDK init and still runs the app when DSN is missing',
          () async {
        var appRunnerCalled = false;

        await sentryWrapper.initialize(() => appRunnerCalled = true);

        expect(appRunnerCalled, isTrue);
        expect(fakeSentrySdk.initCallCount, 0);
      });

      test('skips SDK init and still runs the app when DSN is empty',
          () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, '');
        var appRunnerCalled = false;

        await sentryWrapper.initialize(() => appRunnerCalled = true);

        expect(appRunnerCalled, isTrue);
        expect(fakeSentrySdk.initCallCount, 0);
      });

      test('initializes the SDK with the configured DSN and options',
          () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);
        var appRunnerCalled = false;

        await sentryWrapper.initialize(() => appRunnerCalled = true);

        expect(appRunnerCalled, isTrue);
        expect(fakeSentrySdk.initCallCount, 1);
        final options = fakeSentrySdk.lastConfiguredOptions;
        expect(options, isNotNull);
        expect(options!.dsn, testDsn);
        expect(options.environment, devReadableName);
        expect(options.attachScreenshot, isFalse);
        expect(options.enableAutoSessionTracking, isTrue);
        expect(options.captureFailedRequests, isTrue);
      });

      test('does not copy printed console output into breadcrumbs', () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);

        await sentryWrapper.initialize(() {});

        expect(
          fakeSentrySdk.lastConfiguredOptions!.enablePrintBreadcrumbs,
          isFalse,
        );
      });

      test('reports an isolated message captured while the app runner is '
          'running', () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);

        await sentryWrapper.initialize(() async {
          await sentryWrapper.captureIsolatedErrorMessage('start-up report');
        });

        expect(fakeSentrySdk.capturedMessages, ['start-up report']);
      });

      test(
        'reports an exception captured while the app runner is running',
          () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);
        final startupFailure = StateError('supabase start-up failed');

        await sentryWrapper.initialize(() async {
          await sentryWrapper.captureException(startupFailure);
        });

        expect(fakeSentrySdk.capturedExceptions, [startupFailure]);
      });

      test('does not finish until the async app runner finishes', () {
        fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);
        fakeAsync((async) {
          final appRunnerGate = Completer<void>();
          var initializeFinished = false;
          sentryWrapper
              .initialize(() => appRunnerGate.future)
              .then((_) => initializeFinished = true);

          async.flushMicrotasks();
          expect(initializeFinished, isFalse);

          appRunnerGate.complete();
          async.flushMicrotasks();
          expect(initializeFinished, isTrue);
        });
      });

      test('does not finish until the async app runner finishes when DSN is '
          'missing', () {
        fakeAsync((async) {
          final appRunnerGate = Completer<void>();
          var initializeFinished = false;
          sentryWrapper
              .initialize(() => appRunnerGate.future)
              .then((_) => initializeFinished = true);

          async.flushMicrotasks();
          expect(initializeFinished, isFalse);

          appRunnerGate.complete();
          async.flushMicrotasks();
          expect(initializeFinished, isTrue);
        });
      });

      test('passes on a failure thrown by the app runner when DSN is missing',
          () async {
        await expectLater(
          sentryWrapper.initialize(() async {
            throw StateError('supabase start-up failed');
          }),
          throwsA(isA<StateError>()),
        );
      });

      test(
          'passes on a failure thrown by the app runner and keeps reporting '
          'when DSN is set', () async {
        fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);
        final startupFailure = StateError('supabase start-up failed');

        await expectLater(
          sentryWrapper.initialize(() async {
            throw startupFailure;
          }),
          throwsA(same(startupFailure)),
        );
        await sentryWrapper.captureException(startupFailure);

        expect(fakeSentrySdk.capturedExceptions, [startupFailure]);
      });

      test('samples all transactions on non-prod environments', () async {
        fakeConfig.setEnvironment(Environment.dev);
        fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);

        await sentryWrapper.initialize(() {});

        final options = fakeSentrySdk.lastConfiguredOptions;
        expect(options!.tracesSampleRate, 1.0);
        expect(options.enableAutoPerformanceTracing, isTrue);
      });

      test('samples a reduced fraction of transactions on prod', () async {
        fakeConfig.setEnvironment(Environment.prod);
        fakeEnvLoader.setEnvVar(sentryDsnKey, testDsn);

        await sentryWrapper.initialize(() {});

        final options = fakeSentrySdk.lastConfiguredOptions;
        expect(options!.tracesSampleRate, 0.1);
        expect(options.enableAutoPerformanceTracing, isTrue);
      });
    });

    group('before initialization', () {
      test('addBreadcrumb is a no-op before initialization', () async {
        await sentryWrapper.addBreadcrumb(
          message: 'test',
          level: SentryEventLevel.info,
        );

        expect(fakeSentrySdk.addedBreadcrumbs, isEmpty);
      });

      test('captureException is a no-op before initialization', () async {
        await sentryWrapper.captureException(Exception('boom'));

        expect(fakeSentrySdk.capturedExceptions, isEmpty);
      });

      test('captureMessage is a no-op before initialization', () async {
        await sentryWrapper.captureMessage(
          'test',
          level: SentryEventLevel.error,
        );

        expect(fakeSentrySdk.capturedMessages, isEmpty);
      });

      test(
        'captureIsolatedErrorMessage is a no-op before initialization',
        () async {
          final wasSent = await sentryWrapper.captureIsolatedErrorMessage(
            'test',
          );

          expect(wasSent, isFalse);
          expect(fakeSentrySdk.capturedMessages, isEmpty);
        },
      );

      test('setUser is a no-op before initialization', () async {
        await sentryWrapper.setUser('user-1');

        expect(fakeSentrySdk.configureScopeCallbacks, isEmpty);
      });

      test('stays a no-op after initialize ran with an empty DSN', () async {
        // Empty DSN leaves the wrapper uninitialized, so calls stay no-ops.
        await sentryWrapper.initialize(() {});
        await sentryWrapper.captureMessage(
          'test',
          level: SentryEventLevel.error,
        );

        expect(fakeSentrySdk.capturedMessages, isEmpty);
      });
    });

    group('addBreadcrumb', () {
      test('forwards message, category, and data after initialization',
          () async {
        await initializeWithDsn();

        await sentryWrapper.addBreadcrumb(
          message: 'tapped button',
          level: SentryEventLevel.info,
          category: 'ui',
          data: {'key': 'value'},
        );

        expect(fakeSentrySdk.addedBreadcrumbs, hasLength(1));
        final breadcrumb = fakeSentrySdk.addedBreadcrumbs.single;
        expect(breadcrumb.message, 'tapped button');
        expect(breadcrumb.category, 'ui');
        expect(breadcrumb.data, {'key': 'value'});
        expect(breadcrumb.level, SentryLevel.info);
      });
    });

    group('severity level mapping', () {
      const expectedLevels = {
        SentryEventLevel.debug: SentryLevel.debug,
        SentryEventLevel.info: SentryLevel.info,
        SentryEventLevel.warning: SentryLevel.warning,
        SentryEventLevel.error: SentryLevel.error,
        SentryEventLevel.fatal: SentryLevel.fatal,
      };

      for (final entry in expectedLevels.entries) {
        test('maps SentryEventLevel.${entry.key.name} for captureMessage',
            () async {
          await initializeWithDsn();

          await sentryWrapper.captureMessage('test', level: entry.key);

          expect(fakeSentrySdk.capturedMessageLevels.single, entry.value);
        });

        test('maps SentryEventLevel.${entry.key.name} for addBreadcrumb',
            () async {
          await initializeWithDsn();

          await sentryWrapper.addBreadcrumb(
            message: 'test',
            level: entry.key,
          );

          expect(
            fakeSentrySdk.addedBreadcrumbs.single.level,
            entry.value,
          );
        });
      }
    });

    group('captureException', () {
      test('forwards the exception and stack trace, and applies tags and '
          'contexts to the event scope', () async {
        await initializeWithDsn();
        final exception = Exception('boom');
        final stackTrace = StackTrace.current;

        await sentryWrapper.captureException(
          exception,
          stackTrace: stackTrace,
          tags: {'feature': 'search'},
          contexts: {
            'request': {'id': 'r-1'},
          },
        );

        expect(fakeSentrySdk.capturedExceptions.single, exception);
        expect(fakeSentrySdk.capturedExceptionStackTraces.single, stackTrace);
        final scope = Scope(SentryFlutterOptions());
        await fakeSentrySdk.capturedExceptionScopeCallbacks.single!(scope);
        expect(scope.tags, {'feature': 'search'});
        expect(scope.contexts['request'], {'id': 'r-1'});
      });

      test('leaves the event scope untouched when tags and contexts are '
          'omitted', () async {
        await initializeWithDsn();

        await sentryWrapper.captureException(Exception('boom'));

        final scope = Scope(SentryFlutterOptions());
        await fakeSentrySdk.capturedExceptionScopeCallbacks.single!(scope);
        expect(scope.tags, isEmpty);
      });
    });

    group('captureMessage', () {
      test('forwards the message and applies tags to the event scope',
          () async {
        await initializeWithDsn();

        await sentryWrapper.captureMessage(
          'something happened',
          level: SentryEventLevel.warning,
          tags: {'feature': 'search'},
        );

        expect(fakeSentrySdk.capturedMessages.single, 'something happened');
        final scope = Scope(SentryFlutterOptions());
        await fakeSentrySdk.capturedMessageScopeCallbacks.single!(scope);
        expect(scope.tags, {'feature': 'search'});
      });

      test('leaves the event scope untouched when tags are omitted', () async {
        await initializeWithDsn();

        await sentryWrapper.captureMessage(
          'something happened',
          level: SentryEventLevel.warning,
        );

        final scope = Scope(SentryFlutterOptions());
        await fakeSentrySdk.capturedMessageScopeCallbacks.single!(scope);
        expect(scope.tags, isEmpty);
      });
    });

    group('captureIsolatedErrorMessage', () {
      test('sends the message at error level', () async {
        await initializeWithDsn();

        final wasSent = await sentryWrapper.captureIsolatedErrorMessage(
          'unreadable',
        );

        expect(wasSent, isTrue);
        expect(fakeSentrySdk.capturedMessages.single, 'unreadable');
        expect(fakeSentrySdk.capturedMessageLevels.single, SentryLevel.error);
      });

      test('leaves the user, breadcrumbs, tags and extras of the scope off '
          'the event', () async {
        await initializeWithDsn();
        await sentryWrapper.captureIsolatedErrorMessage('unreadable');
        final scope = Scope(SentryFlutterOptions());
        await scope.setUser(SentryUser(id: 'user-1'));
        await scope.addBreadcrumb(Breadcrumb(message: 'earlier step'));
        await scope.setTag('feature', 'search');
        // ignore: deprecated_member_use
        await scope.setExtra('note', 'earlier');

        await fakeSentrySdk.capturedMessageScopeCallbacks.single!(scope);

        expect(scope.user, isNull);
        expect(scope.breadcrumbs, isEmpty);
        expect(scope.tags, isEmpty);
        expect(scope.extra, isEmpty);
      });

      test('leaves contexts of the scope off the event', () async {
        await initializeWithDsn();
        await sentryWrapper.captureIsolatedErrorMessage(
          'unreadable',
          contexts: {
            'saved_session': {'where': 'app start'},
          },
        );
        final scope = Scope(SentryFlutterOptions());
        await scope.setContexts('request', {'id': 'r-1'});

        await fakeSentrySdk.capturedMessageScopeCallbacks.single!(scope);

        expect(scope.contexts['request'], isNull);
        expect(scope.contexts['saved_session'], {'where': 'app start'});
      });

      test('returns false when the SDK drops the event', () async {
        await initializeWithDsn();
        fakeSentrySdk.dropsMessages = true;

        final wasSent = await sentryWrapper.captureIsolatedErrorMessage(
          'unreadable',
        );

        expect(wasSent, isFalse);
      });

      test('attaches the given contexts to the event scope', () async {
        await initializeWithDsn();

        await sentryWrapper.captureIsolatedErrorMessage(
          'unreadable',
          contexts: {
            'saved_session': {'where': 'app start'},
          },
        );

        final scope = Scope(SentryFlutterOptions());
        await fakeSentrySdk.capturedMessageScopeCallbacks.single!(scope);
        expect(scope.contexts['saved_session'], {'where': 'app start'});
      });

      test('attaches no context when none is given', () async {
        await initializeWithDsn();

        await sentryWrapper.captureIsolatedErrorMessage('unreadable');

        final scope = Scope(SentryFlutterOptions());
        await fakeSentrySdk.capturedMessageScopeCallbacks.single!(scope);
        expect(scope.contexts['saved_session'], isNull);
      });
    });

    group('setUser', () {
      test('sets the scope user after initialization', () async {
        await initializeWithDsn();

        await sentryWrapper.setUser('user-1');

        final scope = Scope(SentryFlutterOptions());
        await fakeSentrySdk.configureScopeCallbacks.single(scope);
        expect(
          scope.user,
          isA<SentryUser>().having((user) => user.id, 'id', 'user-1'),
        );
      });

      test('clears the scope user when passed null', () async {
        await initializeWithDsn();
        final scope = Scope(SentryFlutterOptions());
        await scope.setUser(SentryUser(id: 'stale-user'));

        await sentryWrapper.setUser(null);

        await fakeSentrySdk.configureScopeCallbacks.single(scope);
        expect(scope.user, isNull);
      });
    });

    group('clearBreadcrumbs', () {
      test('removes every breadcrumb from the scope', () async {
        await initializeWithDsn();
        final scope = Scope(SentryFlutterOptions());
        await scope.addBreadcrumb(Breadcrumb(message: 'first'));
        await scope.addBreadcrumb(Breadcrumb(message: 'second'));

        await sentryWrapper.clearBreadcrumbs();

        await fakeSentrySdk.configureScopeCallbacks.single(scope);
        expect(scope.breadcrumbs, isEmpty);
      });

      test('is a no-op before initialization', () async {
        await sentryWrapper.clearBreadcrumbs();

        expect(fakeSentrySdk.configureScopeCallbacks, isEmpty);
      });
    });
  });
}
