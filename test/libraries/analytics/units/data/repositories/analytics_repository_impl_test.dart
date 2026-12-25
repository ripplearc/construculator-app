// ignore_for_file: no_direct_instantiation

import 'dart:async';
import 'dart:io';

import 'package:construculator/libraries/analytics/current_screen_tracker.dart';
import 'package:construculator/libraries/analytics/data/repositories/analytics_repository_impl.dart';
import 'package:construculator/libraries/analytics/domain/entities/analytics_event.dart';
import 'package:construculator/libraries/analytics/domain/entities/analytics_group.dart';
import 'package:construculator/libraries/analytics/domain/entities/analytics_user_properties.dart';
import 'package:construculator/libraries/analytics/domain/types/analytics_error_type.dart';
import 'package:construculator/libraries/analytics/testing/fake_posthog_wrapper.dart';
import 'package:construculator/libraries/config/env_constants.dart';
import 'package:construculator/libraries/config/testing/fake_env_loader.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/sentry_text_expectations.dart';

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

void _expectRight<L, R>(Either<L, R> result, void Function(R value) assertions) {
  result.fold((_) => fail('Expected Right but got Left'), assertions);
}

void _expectLeft<L, R>(Either<L, R> result, void Function(L error) assertions) {
  result.fold(assertions, (_) => fail('Expected Left but got Right'));
}

void main() {
  group('AnalyticsRepositoryImpl', () {
    const testAppVersion = '1.2.3';

    late FakeEnvLoader fakeEnvLoader;
    late FakePosthogWrapper fakePosthogWrapper;
    late CurrentScreenTracker currentScreenTracker;
    late AnalyticsRepositoryImpl repository;

    Map<String, dynamic> standardProperties({String? screenName}) => {
      'app_version': testAppVersion,
      'platform': 'android',
      'screen_name': screenName,
    };

    setUp(() {
      fakeEnvLoader = FakeEnvLoader();
      fakePosthogWrapper = FakePosthogWrapper();
      currentScreenTracker = CurrentScreenTracker();
      repository = AnalyticsRepositoryImpl(
        envLoader: fakeEnvLoader,
        posthogWrapper: fakePosthogWrapper,
        currentScreenTracker: currentScreenTracker,
        appVersion: testAppVersion,
      );
    });

    tearDown(() {
      fakeEnvLoader.clearEnvVars();
      fakePosthogWrapper.resetFake();
    });

    group('initialize', () {
      test('reads apiKey, host, and debug from EnvLoader, never dotenv',
          () async {
        fakeEnvLoader.setEnvVar(posthogApiKeyKey, 'phc_test_key');
        fakeEnvLoader.setEnvVar(posthogHostKey, 'https://us.i.posthog.com');
        fakeEnvLoader.setEnvVar(posthogDebugKey, 'true');

        final result = await repository.initialize();

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.initializeCalls, [
            const InitializeCall(
              apiKey: 'phc_test_key',
              host: 'https://us.i.posthog.com',
              debug: true,
            ),
          ]);
        });
      });

      test('defaults apiKey and host to empty string when unset', () async {
        final result = await repository.initialize();

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.initializeCalls, [
            const InitializeCall(apiKey: '', host: '', debug: false),
          ]);
        });
      });

      test('treats POSTHOG_DEBUG case-insensitively', () async {
        fakeEnvLoader.setEnvVar(posthogDebugKey, 'True');

        final result = await repository.initialize();

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.initializeCalls, [
            const InitializeCall(apiKey: '', host: '', debug: true),
          ]);
        });
      });

      test('maps errors to a Failure', () async {
        fakePosthogWrapper.errorToThrow = Exception('boom');

        final result = await repository.initialize();

        _expectLeft(result, (failure) => expect(failure, isA<Failure>()));
      });
    });

    group('track', () {
      test('captures the event and returns Right on success', () async {
        const event = AnalyticsEvent(
          name: 'estimation_created',
          properties: {'estimation_id': 'est-1'},
        );

        final result = await repository.track(event);

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.capturedEvents, [
            CaptureCall(
              eventName: 'estimation_created',
              properties: {
                ...standardProperties(),
                'estimation_id': 'est-1',
              },
            ),
          ]);
        });
      });

      test(
        'attaches app_version, platform, and the current screen name to '
        'every event',
        () async {
          currentScreenTracker.screenName = '/details/:estimationId';

          final result = await repository.track(
            const AnalyticsEvent(name: 'estimation_created'),
          );

          _expectRight(result, (_) {
            expect(fakePosthogWrapper.capturedEvents, [
              CaptureCall(
                eventName: 'estimation_created',
                properties: standardProperties(
                  screenName: '/details/:estimationId',
                ),
              ),
            ]);
          });
        },
      );

      test('names every platform the way consent records name it', () async {
        const platformNames = {
          TargetPlatform.iOS: 'ios',
          TargetPlatform.android: 'android',
          TargetPlatform.macOS: 'macos',
          TargetPlatform.windows: 'windows',
          TargetPlatform.linux: 'linux',
          TargetPlatform.fuchsia: 'fuchsia',
        };
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        for (final platform in TargetPlatform.values) {
          debugDefaultTargetPlatformOverride = platform;
          fakePosthogWrapper.resetFake();

          await repository.track(
            const AnalyticsEvent(name: 'estimation_created'),
          );

          expect(
            fakePosthogWrapper.capturedEvents.single.properties!['platform'],
            platformNames[platform],
            reason: '$platform',
          );
        }
      });

      test('event properties override standard properties on key collision',
          () async {
        final result = await repository.track(
          const AnalyticsEvent(
            name: 'estimation_created',
            properties: {'app_version': 'overridden'},
          ),
        );

        _expectRight(result, (_) {
          expect(
            fakePosthogWrapper.capturedEvents.single.properties!['app_version'],
            'overridden',
          );
        });
      });

      test('maps TimeoutException to AnalyticsFailure(timeoutError)',
          () async {
        fakePosthogWrapper.errorToThrow = TimeoutException('timed out');

        final result = await repository.track(
          const AnalyticsEvent(name: 'estimation_created'),
        );

        _expectLeft(result, (failure) {
          expect(
            failure,
            const AnalyticsFailure(errorType: AnalyticsErrorType.timeoutError),
          );
        });
      });

      test('maps SocketException to AnalyticsFailure(connectionError)',
          () async {
        fakePosthogWrapper.errorToThrow = const SocketException(
          'no connection',
        );

        final result = await repository.track(
          const AnalyticsEvent(name: 'estimation_created'),
        );

        _expectLeft(result, (failure) {
          expect(
            failure,
            const AnalyticsFailure(
              errorType: AnalyticsErrorType.connectionError,
            ),
          );
        });
      });

      test('maps unexpected errors to UnexpectedFailure', () async {
        fakePosthogWrapper.errorToThrow = Exception('boom');

        final result = await repository.track(
          const AnalyticsEvent(name: 'estimation_created'),
        );

        _expectLeft(result, (failure) {
          expect(failure, isA<UnexpectedFailure>());
        });
      });

      test('keeps the text of an unexpected error out of Sentry', () async {
        final sentry = captureSentryForThisTest();
        fakePosthogWrapper.errorToThrow = Exception(textQuotingEmail);

        await repository.track(
          const AnalyticsEvent(name: 'estimation_created'),
        );

        expectNoTextReachedSentry(sentry, leakedEmail);
      });
    });

    group('identify', () {
      test('identifies the user and returns Right on success', () async {
        const properties = AnalyticsUserProperties(email: 'a@example.com');

        final result = await repository.identify(
          userId: 'user-1',
          properties: properties,
        );

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.identifyCalls, [
            const IdentifyCall(
              userId: 'user-1',
              userProperties: {'email': 'a@example.com'},
            ),
          ]);
        });
      });

      test('maps errors to a Failure', () async {
        fakePosthogWrapper.errorToThrow = Exception('boom');

        final result = await repository.identify(
          userId: 'user-1',
          properties: const AnalyticsUserProperties(),
        );

        _expectLeft(result, (failure) => expect(failure, isA<Failure>()));
      });
    });

    group('reset', () {
      test('resets identity and returns Right on success', () async {
        final result = await repository.reset();

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.resetCallCount, 1);
        });
      });

      test('sends the queued events before clearing the identity', () async {
        await repository.reset();

        expect(fakePosthogWrapper.flushAndResetSequence, ['flush', 'reset']);
      });

      test('clears the identity when flushing the queued events throws',
          () async {
        fakePosthogWrapper.flushErrorToThrow = StateError('flush failed');

        final result = await repository.reset();

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.resetCallCount, 1);
        });
      });

      test('maps errors to a Failure', () async {
        fakePosthogWrapper.errorToThrow = Exception('boom');

        final result = await repository.reset();

        _expectLeft(result, (failure) => expect(failure, isA<Failure>()));
      });
    });

    group('setUserProperties', () {
      test('updates properties and returns Right on success', () async {
        const properties = AnalyticsUserProperties(role: 'engineer');

        final result = await repository.setUserProperties(properties);

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.setPersonPropertiesCalls, [
            {'role': 'engineer'},
          ]);
        });
      });

      test('maps errors to a Failure', () async {
        fakePosthogWrapper.errorToThrow = Exception('boom');

        final result = await repository.setUserProperties(
          const AnalyticsUserProperties(),
        );

        _expectLeft(result, (failure) => expect(failure, isA<Failure>()));
      });
    });

    group('group', () {
      test('associates the group and returns Right on success', () async {
        final result = await repository.group(
          groupType: 'project',
          groupKey: 'proj-1',
          properties: {'project_name': 'Test Project'},
        );

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.groupCalls, [
            const GroupCall(
              groupType: 'project',
              groupKey: 'proj-1',
              groupProperties: {'project_name': 'Test Project'},
            ),
          ]);
        });
      });

      test('maps errors to a Failure', () async {
        fakePosthogWrapper.errorToThrow = Exception('boom');

        final result = await repository.group(
          groupType: 'project',
          groupKey: 'proj-1',
        );

        _expectLeft(result, (failure) => expect(failure, isA<Failure>()));
      });
    });

    group('setGroups', () {
      const project = AnalyticsGroup(
        groupType: 'project',
        groupKey: 'proj-1',
        properties: {'project_name': 'Test Project'},
      );
      const company = AnalyticsGroup(groupType: 'company', groupKey: 'comp-1');
      const team = AnalyticsGroup(groupType: 'team', groupKey: 'team-1');
      const projectCall = GroupCall(
        groupType: 'project',
        groupKey: 'proj-1',
        groupProperties: {'project_name': 'Test Project'},
      );
      const companyCall = GroupCall(groupType: 'company', groupKey: 'comp-1');

      test('associates every group in list order', () async {
        final result = await repository.setGroups([project, company]);

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.groupCalls, [projectCall, companyCall]);
        });
      });

      test('sends the list as it was when called', () async {
        final groups = [project, company];

        final pending = repository.setGroups(groups);
        groups.add(team);
        final result = await pending;

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.groupCalls, [projectCall, companyCall]);
        });
      });

      test('sends two groups of one type, the later one last', () async {
        const other = AnalyticsGroup(groupType: 'company', groupKey: 'comp-2');

        final result = await repository.setGroups([company, other]);

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.groupCalls, [
            companyCall,
            const GroupCall(groupType: 'company', groupKey: 'comp-2'),
          ]);
        });
      });

      test('stops sending when a reset starts during the call', () async {
        final pending = repository.setGroups([project, company]);
        await repository.reset();
        final result = await pending;

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.groupCalls, [projectCall]);
        });
      });

      test('sends every group after an earlier reset', () async {
        await repository.reset();

        final result = await repository.setGroups([project, company]);

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.groupCalls, [projectCall, companyCall]);
        });
      });

      test('sends nothing when the first group fails', () async {
        fakePosthogWrapper.groupErrors['project'] = Exception('boom');

        final result = await repository.setGroups([project, company]);

        _expectLeft(result, (failure) {
          expect(failure, isA<UnexpectedFailure>());
          expect(fakePosthogWrapper.groupCalls, isEmpty);
        });
      });

      test('sends empty values as they are given', () async {
        const blank = AnalyticsGroup(
          groupType: '',
          groupKey: '',
          properties: {},
        );

        final result = await repository.setGroups([blank]);

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.groupCalls, [
            const GroupCall(groupType: '', groupKey: '', groupProperties: {}),
          ]);
        });
      });

      test('sends nothing for an empty list', () async {
        final result = await repository.setGroups([]);

        _expectRight(result, (_) {
          expect(fakePosthogWrapper.groupCalls, isEmpty);
        });
      });

      test('returns the first failure, keeping the groups before it and not '
          'sending the ones after it', () async {
        fakePosthogWrapper.groupErrors['company'] = TimeoutException(
          'timed out',
        );

        final result = await repository.setGroups([project, company, team]);

        _expectLeft(result, (failure) {
          expect(
            failure,
            const AnalyticsFailure(errorType: AnalyticsErrorType.timeoutError),
          );
          expect(fakePosthogWrapper.groupCalls, [projectCall]);
        });
      });
    });
  });
}
