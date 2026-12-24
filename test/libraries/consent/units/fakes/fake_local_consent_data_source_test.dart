import 'package:async/async.dart';
import 'package:construculator/libraries/consent/data/models/consent_version_dto.dart';
import 'package:construculator/libraries/consent/data/models/user_consent_dto.dart';
import 'package:construculator/libraries/consent/domain/types/consent_types.dart';
import 'package:construculator/libraries/consent/testing/fake_local_consent_data_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeLocalConsentDataSource', () {
    const type = ConsentType.termsAndPrivacy;
    const userId = 'user-1';

    late FakeLocalConsentDataSource fake;

    setUp(() {
      fake = FakeLocalConsentDataSource();
    });

    tearDown(() => fake.dispose());

    ConsentVersionDto version(int number) => ConsentVersionDto(
      id: 'version-$number',
      consentType: type,
      version: number,
      documentUrl: 'https://example.com/terms/v$number',
      publishedAt: DateTime.utc(2026, 8, 11),
    );

    UserConsentDto record(
      String forUserId,
      ConsentType forType,
      int number,
      ConsentAction action,
    ) => UserConsentDto.stored(
      id: 'record-$number',
      userId: forUserId,
      consentType: forType,
      version: number,
      action: action,
      recordedAt: DateTime.utc(2026, 8, 11),
    );

    group('fetchPublishedVersion', () {
      test('returns null when nothing has been published', () async {
        final result = await fake.fetchPublishedVersion(type);

        expect(result, isNull);
      });

      test('returns the version set on publishedVersions', () async {
        fake.publishedVersions[type] = version(2);

        final result = await fake.fetchPublishedVersion(type);

        expect(result, version(2));
      });

      test('throws the configured publishedVersionReadError', () async {
        fake.publishedVersionReadError = const FormatException('corrupt row');

        expect(
          () => fake.fetchPublishedVersion(type),
          throwsA(isA<FormatException>()),
        );
      });

      test('is not affected by latestConsentReadError', () async {
        fake.publishedVersions[type] = version(2);
        fake.latestConsentReadError = Exception('local read failed');

        final result = await fake.fetchPublishedVersion(type);

        expect(result, version(2));
      });

      test(
        'publishedVersionReadErrorSequence fails one call then clears',
        () async {
          // The whole point of the sequence over the sticky field: the
          // second call must succeed, which is what proves a failed watch
          // tick is superseded rather than permanent.
          fake.publishedVersions[type] = version(2);
          fake.publishedVersionReadErrorSequence.add(
            const FormatException('corrupt row'),
          );

          await expectLater(
            () => fake.fetchPublishedVersion(type),
            throwsA(isA<FormatException>()),
          );
          expect(await fake.fetchPublishedVersion(type), version(2));
        },
      );

      test('a null sequence entry lets that call succeed', () async {
        fake.publishedVersions[type] = version(2);
        fake.publishedVersionReadErrorSequence.addAll([
          null,
          Exception('second call fails'),
        ]);

        expect(await fake.fetchPublishedVersion(type), version(2));
        await expectLater(
          () => fake.fetchPublishedVersion(type),
          throwsA(isA<Exception>()),
        );
      });

      test('falls back to publishedVersionReadError once exhausted', () async {
        fake.publishedVersions[type] = version(2);
        fake.publishedVersionReadErrorSequence.add(null);
        fake.publishedVersionReadError = const FormatException('sticky');

        expect(await fake.fetchPublishedVersion(type), version(2));
        await expectLater(
          () => fake.fetchPublishedVersion(type),
          throwsA(isA<FormatException>()),
        );
      });
    });

    group('fetchLatestUserConsent', () {
      test('returns null when there is no record', () async {
        final result = await fake.fetchLatestUserConsent(userId, type);

        expect(result, isNull);
      });

      test('returns only the record matching the requested user', () async {
        await fake.seedLatestConsent(
          record(userId, type, 1, ConsentAction.accepted),
        );
        await fake.seedLatestConsent(
          record('user-2', type, 2, ConsentAction.accepted),
        );

        final result = await fake.fetchLatestUserConsent(userId, type);

        expect(result!.userId, userId);
        expect(result.version, 1);
      });

      test('returns only the record matching the requested type', () async {
        await fake.seedLatestConsent(
          record(
            userId,
            ConsentType.termsAndPrivacy,
            1,
            ConsentAction.accepted,
          ),
        );
        await fake.seedLatestConsent(
          record(userId, ConsentType.analytics, 2, ConsentAction.accepted),
        );

        final result = await fake.fetchLatestUserConsent(userId, type);

        expect(result!.consentType, ConsentType.termsAndPrivacy);
        expect(result.version, 1);
      });

      test('throws the configured latestConsentReadError', () async {
        fake.latestConsentReadError = const FormatException('corrupt row');

        expect(
          () => fake.fetchLatestUserConsent(userId, type),
          throwsA(isA<FormatException>()),
        );
      });

      test('is not affected by publishedVersionReadError', () async {
        await fake.seedLatestConsent(
          record(userId, type, 1, ConsentAction.accepted),
        );
        fake.publishedVersionReadError = Exception('published read failed');

        final result = await fake.fetchLatestUserConsent(userId, type);

        expect(result!.version, 1);
      });
    });

    group('insertUserConsent', () {
      test('records the inserted dto in insertedRecords', () async {
        final dto = record(userId, type, 3, ConsentAction.accepted);

        await fake.insertUserConsent(dto);

        expect(fake.insertedRecords, [dto]);
      });

      test('excludes records seeded through seedLatestConsent', () async {
        await fake.seedLatestConsent(
          record(userId, type, 1, ConsentAction.accepted),
        );
        await fake.insertUserConsent(
          record(userId, type, 2, ConsentAction.accepted),
        );

        expect(fake.insertedRecords, hasLength(1));
        expect(fake.insertedRecords.single.version, 2);
      });

      // Moved here from in_memory_local_consent_data_source_test when that
      // store was deleted: the id assignment is now this class's own.
      test('assigns an id and preserves the record', () async {
        final dto = record(userId, type, 3, ConsentAction.accepted);

        final stored = await fake.insertUserConsent(dto);

        expect(stored.id, isNotNull);
        expect(stored.userId, dto.userId);
        expect(stored.consentType, dto.consentType);
        expect(stored.version, dto.version);
        expect(stored.action, dto.action);
        expect(stored.recordedAt, dto.recordedAt);
      });

      // Module teardown disposes the store while a write may still be in
      // flight; the notification has nowhere to go, but the write must not
      // throw and the record must still be readable.
      test('after dispose stores without throwing', () async {
        await fake.dispose();

        final stored = await fake.insertUserConsent(
          record(userId, type, 7, ConsentAction.accepted),
        );

        expect(await fake.fetchLatestUserConsent(userId, type), stored);
      });

      test('becomes visible to a subsequent fetchLatestUserConsent', () async {
        await fake.insertUserConsent(
          record(userId, type, 4, ConsentAction.accepted),
        );

        final result = await fake.fetchLatestUserConsent(userId, type);

        expect(result!.version, 4);
      });

      test('returns the newest of several inserts', () async {
        await fake.insertUserConsent(
          record(userId, type, 1, ConsentAction.accepted),
        );
        final withdrawal = await fake.insertUserConsent(
          record(userId, type, 2, ConsentAction.withdrawn),
        );

        final latest = await fake.fetchLatestUserConsent(userId, type);

        expect(latest, withdrawal);
      });

      test('throws the configured writeError without recording', () async {
        fake.writeError = Exception('offline');

        await expectLater(
          () => fake.insertUserConsent(
            record(userId, type, 5, ConsentAction.accepted),
          ),
          throwsException,
        );
        expect(fake.insertedRecords, isEmpty);
      });
    });

    group('watchLatestUserConsent', () {
      test('emits the current record on subscribe', () async {
        await fake.seedLatestConsent(
          record(userId, type, 1, ConsentAction.accepted),
        );

        final result = await fake.watchLatestUserConsent(userId, type).first;

        expect(result!.version, 1);
      });

      test('emits the newest record after insertUserConsent', () async {
        // `emits(...)` alone checked only the first event, which the old
        // subscription race let accidentally already be the post-insert
        // record (the generator often didn't start until after the insert
        // had run). With the race fixed, the subscription is live before
        // the insert, so the genuine first event is the pre-insert `null`.
        final stream = fake.watchLatestUserConsent(userId, type);
        final emitted = expectLater(
          stream,
          emitsInOrder([
            isNull,
            predicate<UserConsentDto?>((r) => r!.version == 6),
          ]),
        );

        await fake.insertUserConsent(
          record(userId, type, 6, ConsentAction.accepted),
        );
        await emitted;
      });

      test('emits watchError ahead of the store events when set', () async {
        // The stream error path is otherwise unreachable through this fake:
        // the wrapped store never errors, so a repository's stream-level
        // error handling had nothing to exercise it.
        fake.watchError = Exception('watch failed');

        final stream = fake.watchLatestUserConsent(userId, type);
        final expectation = expectLater(
          stream,
          emitsInOrder([
            emitsError(isA<Exception>()),
            isNull,
            predicate<UserConsentDto?>((r) => r!.version == 3),
          ]),
        );

        await fake.insertUserConsent(
          record(userId, type, 3, ConsentAction.accepted),
        );

        await expectation;
      });

      test('ignores writes for a different user or type', () async {
        // The sequence has to end on a real matching write to be able to
        // fail. `emitsInOrder([isNull])` alone is satisfied by the initial
        // emission, which is `null` for a watched pair with no record no
        // matter whether identity filtering works, and then ignores every
        // later event. Two matchers consume one event each, so a foreign
        // write leaking through `_latest` lands on the second matcher --
        // version 1 rather than 9 -- and reddens the test.
        final stream = fake.watchLatestUserConsent(userId, type);
        final expectation = expectLater(
          stream,
          emitsInOrder([
            isNull,
            predicate<UserConsentDto?>((r) => r!.version == 9),
          ]),
        );

        await fake.insertUserConsent(
          record('user-2', type, 1, ConsentAction.accepted),
        );
        await fake.insertUserConsent(
          record(userId, ConsentType.analytics, 1, ConsentAction.accepted),
        );
        await fake.insertUserConsent(
          record(userId, type, 9, ConsentAction.accepted),
        );

        await expectation;
      });
    });

    group('watchPublishedVersionChanges', () {
      test(
        'emits on subscribe and again when a version is published',
        () async {
          // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
          final changes = StreamQueue(fake.watchPublishedVersionChanges(type));

          await expectLater(changes, emits(anything));
          fake.publishVersion(version(2));
          await expectLater(changes, emits(anything));

          expect(await fake.fetchPublishedVersion(type), version(2));
          await changes.cancel();
        },
      );

      test('stays quiet for a write that publishes nothing', () async {
        // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
        final changes = StreamQueue(fake.watchPublishedVersionChanges(type));
        await expectLater(changes, emits(anything));

        await fake.insertUserConsent(
          record(userId, type, 1, ConsentAction.accepted),
        );
        final done = expectLater(changes, emitsDone);
        await fake.dispose();

        await done;
      });

      test('emits the configured publishedVersionWatchError', () async {
        fake.publishedVersionWatchError = const FormatException('broke');

        await expectLater(
          fake.watchPublishedVersionChanges(type),
          emitsError(isA<FormatException>()),
        );
      });
    });

    group('dispose', () {
      test('closes the watch stream', () async {
        final stream = fake.watchLatestUserConsent(userId, type);

        await fake.dispose();

        await expectLater(stream.drain<void>(), completes);
      });

      test('throws the configured disposeError instead of closing', () async {
        fake.disposeError = Exception('close failed');

        await expectLater(fake.dispose(), throwsException);

        // Clear it so tearDown's own dispose() call -- which nothing here
        // catches -- succeeds rather than throwing a second time.
        fake.disposeError = null;
      });
    });
  });
}
