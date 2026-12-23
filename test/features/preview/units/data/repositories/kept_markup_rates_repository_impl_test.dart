import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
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

  void signIn(Map<String, dynamic> preferences) {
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
    repository = Modular.get<KeptMarkupRatesRepository>();
  });

  tearDown(() {
    Modular.destroy();
    authNotifier.dispose();
  });

  group('getKeptRates', () {
    test('returns the rates under the markup key', () async {
      signIn({
        'markup': {
          'overall': {'percent': 18},
        },
      });

      final result = await repository.getKeptRates();

      expect(
        result.getRightOrNull(),
        const KeptMarkupRates(overall: PercentMarkupRate(18)),
      );
    });

    test('returns nothing kept for a profile with no markup key', () async {
      signIn({'theme': 'dark'});

      final result = await repository.getKeptRates();

      expect(result.getRightOrNull(), KeptMarkupRates.none);
    });

    test('fails when nobody is signed in', () async {
      final result = await repository.getKeptRates();

      expect(result.getLeftOrNull(), isA<UserNotFoundFailure>());
    });

    test('fails when the account has no profile', () async {
      signIn(const {});
      authRepository.removeUserProfile(credentialId);

      final result = await repository.getKeptRates();

      expect(result.getLeftOrNull(), isA<UserNotFoundFailure>());
    });

    test('fails when the profile cannot be read', () async {
      signIn(const {});
      authManager.getUserProfileErrorType = AuthErrorType.networkError;

      final result = await repository.getKeptRates();

      expect(result.getLeftOrNull(), isA<AuthFailure>());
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

    test('sends a rate the server refused on the next read', () async {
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
      final kept = await repository.getKeptRates();

      expect(kept.getRightOrNull(), applied);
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
      await repository.getKeptRates();
      authRepository.setUserProfile(
        user({
          'markup': {
            'overall': {'percent': 25},
          },
        }),
      );

      final kept = await repository.getKeptRates();

      expect(
        kept.getRightOrNull(),
        const KeptMarkupRates(overall: PercentMarkupRate(25)),
      );
      expect(authRepository.mergePreferenceCalls, hasLength(1));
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

  group('getKeptRates with the phone unreadable', () {
    test('answers with what the account keeps', () async {
      signIn({'markup': twentyPercent});
      userSpace.shouldThrowOnRead = true;

      final result = await repository.getKeptRates();

      expect(result.getRightOrNull(), applied);
    });
  });
}
