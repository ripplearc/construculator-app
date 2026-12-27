import 'dart:async';
import 'dart:convert';

import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/repositories/kept_markup_rates_repository.dart';
import 'package:construculator/features/preview/preview_module.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';

void main() {
  const credentialId = 'credential-1';

  late FakeAuthNotifier authNotifier;
  late FakeAuthRepository authRepository;
  late FakeAuthManager authManager;
  late FakeStorageService userSpace;
  late FakePowerSyncDatabaseWrapper database;
  late KeptMarkupRatesRepository repository;

  User user(Map<String, dynamic> preferences) => User(
    id: 'user-1',
    credentialId: credentialId,
    email: 'jane@example.com',
    firstName: 'Jane',
    lastName: 'Smith',
    professionalRole: 'Estimator',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    userStatus: UserProfileStatus.active,
    userPreferences: preferences,
  );

  void onPhone(Object? preferences) {
    database.stubGetAll('SELECT user_preferences FROM users LIMIT 1', [
      {'user_preferences': preferences},
    ]);
  }

  void signIn(Map<String, dynamic> preferences) {
    onPhone(jsonEncode(preferences));
    final credential = UserCredential(
      id: credentialId,
      email: 'jane@example.com',
      metadata: {},
      createdAt: DateTime(2026, 1, 1),
    );
    authRepository.setUserProfile(user(preferences));
    authRepository.setCurrentCredentials(credential);
    authManager.setCurrentCredential(credential);
  }

  Map<String, dynamic>? storedPreferences() =>
      authRepository.storedProfileOf(credentialId)?.userPreferences;

  setUp(() {
    final clock = FakeClockImpl();
    authNotifier = FakeAuthNotifier();
    authRepository = FakeAuthRepository(clock: clock);
    authManager = FakeAuthManager(
      authNotifier: authNotifier,
      authRepository: authRepository,
      wrapper: FakeSupabaseWrapper(clock: clock),
      clock: clock,
    );
    Modular.init(PreviewModule(FakeAppBootstrapFactory.create()));
    Modular.replaceInstance<AuthManager>(authManager);
    userSpace = FakeStorageService();
    Modular.replaceInstance<StorageService>(userSpace);
    database = FakePowerSyncDatabaseWrapper();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
    repository = Modular.get<KeptMarkupRatesRepository>();
  });

  tearDown(() {
    Modular.destroy();
    authNotifier.dispose();
  });

  group('getKeptRates', () {
    test('returns the rates the phone holds under the markup key', () async {
      onPhone('{"markup":{"overall":{"percent":18}}}');

      final result = await repository.getKeptRates();

      expect(
        result.getRightOrNull(),
        const KeptMarkupRates(overall: PercentMarkupRate(18)),
      );
    });

    test('asks the server for nothing', () async {
      signIn(const {});

      await repository.getKeptRates();

      expect(authRepository.getUserProfileCalls, isEmpty);
    });

    test('returns nothing kept when the phone has no markup', () async {
      for (final preferences in <Object?>[null, '{"theme":"dark"}', '"text"']) {
        onPhone(preferences);

        final result = await repository.getKeptRates();

        expect(result.getRightOrNull(), KeptMarkupRates.none);
      }
    });

    test('returns nothing kept when the phone has no profile', () async {
      final result = await repository.getKeptRates();

      expect(result.getRightOrNull(), KeptMarkupRates.none);
    });

    test('fails when the phone database cannot be read', () async {
      database.getAllError = StateError('closed');

      final result = await repository.getKeptRates();

      expect(result.getLeftOrNull(), UnexpectedFailure());
    });

    test('fails when the stored preferences are not JSON', () async {
      onPhone('{"markup":');

      final result = await repository.getKeptRates();

      expect(result.getLeftOrNull(), UnexpectedFailure());
    });

    test('fails when the unsent rates cannot be read', () async {
      userSpace.shouldThrowOnRead = true;

      final result = await repository.getKeptRates();

      expect(result.getLeftOrNull(), UnexpectedFailure());
    });
  });

  const estimationId = 'estimate-1';
  const before = KeptMarkupRates(overall: PercentMarkupRate(15));
  const applied = KeptMarkupRates(overall: PercentMarkupRate(20));

  Future<Either<Failure, void>> visit({
    KeptMarkupRates from = before,
    KeptMarkupRates to = applied,
  }) async {
    await repository.holdVisit(estimationId, from);
    return repository.keepVisit(estimationId, to);
  }

  Object? markupOf() => storedPreferences()?['markup'];

  const twentyPercent = {
    'overall': {'percent': 20.0},
  };

  group('keepVisit', () {
    test('writes the markup key and no other key', () async {
      signIn({'theme': 'dark'});

      final result = await visit();

      expect(result.isRight(), isTrue);
      expect(authRepository.mergePreferenceCalls.single.key, 'markup');
      expect(storedPreferences(), {'theme': 'dark', 'markup': twentyPercent});
    });

    test('carries over the tab it does not change', () async {
      signIn({
        'markup': {
          'per_category': {
            'labor': {'cents': 20000},
          },
        },
      });

      await visit();

      expect(markupOf(), {
        ...twentyPercent,
        'per_category': {
          'labor': {'cents': 20000},
        },
      });
    });

    test('keeps nothing without a recorded visit', () async {
      signIn(const {});

      final result = await repository.keepVisit(estimationId, applied);

      expect(result.isRight(), isTrue);
      expect(authRepository.mergePreferenceCalls, isEmpty);
    });

    test('keeps nothing when the visit ends where it started', () async {
      signIn(const {});

      await visit(from: applied);

      expect(authRepository.mergePreferenceCalls, isEmpty);
    });

    test('writes nothing when the account already keeps the rate', () async {
      signIn({'markup': twentyPercent});

      await visit();

      expect(authRepository.mergePreferenceCalls, isEmpty);
    });

    test('forgets the visit once it ends', () async {
      signIn(const {});
      await visit(from: applied);

      await repository.keepVisit(estimationId, before);

      expect(authRepository.mergePreferenceCalls, isEmpty);
    });

    test('keeps the first record of a visit, so a restart does not move '
        'it', () async {
      signIn(const {});
      await repository.holdVisit(estimationId, before);
      await repository.holdVisit(estimationId, applied);

      await repository.keepVisit(estimationId, applied);

      expect(markupOf(), twentyPercent);
    });

    test('sends a rate the server refused on the next send', () async {
      signIn(const {});
      authManager.mergeUserPreferenceResult = AuthResult.failure(
        AuthErrorType.networkError,
      );

      final left = await visit();

      expect(
        left.getLeftOrNull(),
        isA<AuthFailure>().having(
          (failure) => failure.errorType,
          'errorType',
          AuthErrorType.networkError,
        ),
      );

      authManager.mergeUserPreferenceResult = null;
      final sent = await repository.sendUnsentRates();

      expect(sent.isRight(), isTrue);
      expect(markupOf(), twentyPercent);
    });

    test('offers an unsent rate even while it still cannot be sent', () async {
      signIn(const {});
      authManager.mergeUserPreferenceResult = AuthResult.failure(
        AuthErrorType.networkError,
      );
      await visit();

      final kept = await repository.getKeptRates();

      expect(kept.getRightOrNull(), applied);
      expect(markupOf(), isNull);
    });

    test('does not send a rate again over a newer one from another '
        'phone', () async {
      signIn(const {});
      authManager.getUserProfileErrorType = AuthErrorType.networkError;
      await visit();
      authManager.getUserProfileErrorType = null;
      await repository.sendUnsentRates();
      authRepository.setUserProfile(
        user({
          'markup': {
            'overall': {'percent': 25},
          },
        }),
      );

      await repository.sendUnsentRates();

      expect(markupOf(), {
        'overall': {'percent': 25},
      });
      expect(authRepository.mergePreferenceCalls, hasLength(1));
    });

    test('keeps both tabs when two visits end at once', () async {
      signIn(const {});
      final read = Completer<void>();
      authRepository.getUserProfileGate = read;
      const rows = KeptMarkupRates(
        perCategory: {MarkupCategory.material: PercentMarkupRate(25)},
      );
      await repository.holdVisit(estimationId, before);
      await repository.holdVisit('estimate-2', before);

      final first = repository.keepVisit(estimationId, applied);
      final second = repository.keepVisit('estimate-2', rows);
      read.complete();
      await Future.wait([first, second]);

      expect(markupOf(), {
        'overall': {'percent': 20.0},
        'per_category': {
          'material': {'percent': 25.0},
        },
      });
      expect(userSpace.valueOf('preview.markup_unsent'), isNull);
    });

    test('records a visit on the phone while an older send hangs', () async {
      signIn(const {});
      authManager.getUserProfileErrorType = AuthErrorType.networkError;
      await visit();
      authManager.getUserProfileErrorType = null;
      final network = Completer<void>();
      authRepository.getUserProfileGate = network;
      const later = KeptMarkupRates(overall: PercentMarkupRate(25));

      final older = repository.sendUnsentRates();
      await repository.holdVisit(estimationId, before);
      final leaving = repository.keepVisit(estimationId, later);
      await repository.holdVisit('estimate-2', before);

      expect(userSpace.valueOf('preview.markup_unsent'), contains('25'));
      network.complete();
      await Future.wait([older, leaving]);
      expect(markupOf(), {
        'overall': {'percent': 25.0},
      });
      expect(userSpace.valueOf('preview.markup_unsent'), isNull);
    });

    test('keeps the unsent rates when the profile row is gone', () async {
      signIn(const {});
      authManager.mergeUserPreferenceResult = AuthResult.success(null);

      final result = await visit();

      expect(result.getLeftOrNull(), isA<UserNotFoundFailure>());
      expect(userSpace.valueOf('preview.markup_unsent'), isNotNull);
    });

    test('fails when the phone refuses the write', () async {
      signIn(const {});
      await repository.holdVisit(estimationId, before);
      userSpace.shouldThrowOnWrite = true;

      final result = await repository.keepVisit(estimationId, applied);

      expect(result.getLeftOrNull(), UnexpectedFailure());
      expect(authRepository.mergePreferenceCalls, isEmpty);
    });
  });

  group('holdVisit', () {
    test('fails when the phone refuses the write', () async {
      userSpace.shouldThrowOnWrite = true;

      final result = await repository.holdVisit(estimationId, before);

      expect(result.getLeftOrNull(), UnexpectedFailure());
    });
  });

  group('sendUnsentRates', () {
    test('keeps the unsent rates while the profile cannot be read', () async {
      signIn(const {});
      authManager.getUserProfileErrorType = AuthErrorType.networkError;
      await visit();

      final result = await repository.sendUnsentRates();

      expect(result.isLeft(), isTrue);
      expect(userSpace.valueOf('preview.markup_unsent'), isNotNull);
    });

    test('does nothing with nothing unsent', () async {
      final result = await repository.sendUnsentRates();

      expect(result.isRight(), isTrue);
      expect(authRepository.getUserProfileCalls, isEmpty);
    });

    test('fails when the phone cannot be read', () async {
      userSpace.shouldThrowOnRead = true;

      final result = await repository.sendUnsentRates();

      expect(result.getLeftOrNull(), UnexpectedFailure());
    });
  });
}
