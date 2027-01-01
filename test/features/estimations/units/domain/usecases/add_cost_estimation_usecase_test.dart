import 'package:construculator/features/estimation/domain/usecases/add_cost_estimation_usecase.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/lock_status_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimates_database.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/project/interfaces/current_project_notifier.dart';
import 'package:construculator/libraries/project/testing/fake_current_project_notifier.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../../utils/sentry_text_expectations.dart';
import '../../../../../utils/start_test_session.dart';

void main() {
  group('AddCostEstimationUseCase', () {
    late AddCostEstimationUseCase useCase;
    late FakeSupabaseWrapper fakeSupabaseWrapper;
    final fakePhoneDatabase = FakeCostEstimatesDatabase();
    late FakeClockImpl fakeClock;
    late FakeCurrentProjectNotifier fakeCurrentProjectNotifier;

    const testProjectId = 'test-project-123';
    const testEstimationName = 'Test Estimation';
    const testUserId = 'test-user-123';
    const testCredentialId = 'test-credential-123';
    const testUserEmail = 'test@example.com';

    void seedUserProfile({String? userId = testUserId}) {
      fakeSupabaseWrapper.addTableData('users', [
        {
          'id': userId,
          'credential_id': testCredentialId,
          'email': testUserEmail,
          'phone': null,
          'first_name': 'Test',
          'last_name': 'User',
          'professional_role': 'Developer',
          'profile_photo_url': null,
          'created_at': fakeClock.now().toIso8601String(),
          'updated_at': fakeClock.now().toIso8601String(),
          'user_status': 'active',
          'user_preferences': <String, dynamic>{},
        },
      ]);
    }

    void setCurrentUser() {
      fakeSupabaseWrapper.setCurrentUser(
        FakeUser(
          id: testCredentialId,
          email: testUserEmail,
          createdAt: fakeClock.now().toIso8601String(),
          appMetadata: const {},
          userMetadata: const {},
        ),
      );
    }

    void expectAuthenticationError(Either<Failure, CostEstimate> result) {
      expect(result.isLeft(), true);
      result.fold((failure) {
        expect(failure, isA<EstimationFailure>());
        expect(
          (failure as EstimationFailure).errorType,
          EstimationErrorType.authenticationError,
        );
      }, (estimation) => fail('Expected failure but got success'));
    }

    void expectUnexpectedError(Either<Failure, CostEstimate> result) {
      expect(result.isLeft(), true);
      result.fold((failure) {
        expect(failure, isA<EstimationFailure>());
        expect(
          (failure as EstimationFailure).errorType,
          EstimationErrorType.unexpectedError,
        );
      }, (estimation) => fail('Expected failure but got success'));
    }

    setUpAll(() {
      fakeClock = FakeClockImpl();

      Modular.init(
        EstimationModule(
          FakeAppBootstrapFactory.create(
            supabaseWrapper: FakeSupabaseWrapper(clock: fakeClock),
          ),
        ),
      );
      startTestSession();
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(fakePhoneDatabase);
      Modular.replaceInstance<Clock>(fakeClock);
      fakeSupabaseWrapper =
          Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;

      fakeCurrentProjectNotifier = FakeCurrentProjectNotifier(
        initialProjectId: testProjectId,
      );
      Modular.replaceInstance<CurrentProjectNotifier>(
        fakeCurrentProjectNotifier,
      );

      useCase = Modular.get<AddCostEstimationUseCase>();
    });

    tearDownAll(() {
      Modular.dispose();
      fakePhoneDatabase.dispose();
    });

    setUp(() {
      fakeSupabaseWrapper.reset();
      fakePhoneDatabase.reset();
      fakeCurrentProjectNotifier.reset(projectId: testProjectId);
    });

    test(
      'creates cost estimation successfully with authenticated user',
      () async {
        setCurrentUser();
        seedUserProfile();

        final result = await useCase(estimationName: testEstimationName);

        expect(result.isRight(), true);
        result.fold(
          (failure) => fail('Expected success but got failure: $failure'),
          (estimation) {
            final expectedEstimation = CostEstimate(
              id: estimation.id,
              projectId: testProjectId,
              estimateName: testEstimationName,
              estimateDescription: null,
              creatorUserId: testUserId,
              markupConfiguration: MarkupConfiguration(
                overallType: MarkupType.overall,
                overallValue: MarkupValue(
                  type: MarkupValueType.percentage,
                  value: 0.0,
                ),
              ),
              totalCost: 0,
              lockStatus: const UnlockedStatus(),
              createdAt: fakeClock.now(),
              updatedAt: fakeClock.now(),
            );
            expect(estimation, expectedEstimation);
          },
        );
      },
    );

    final refusals = <String, void Function()>{
      'there is no project': () {
        setCurrentUser();
        seedUserProfile();
        fakeCurrentProjectNotifier.reset(projectId: '');
      },
      'nobody is signed in': () => fakeSupabaseWrapper.setCurrentUser(null),
      'the user has no profile': setCurrentUser,
      'the profile has no id': () {
        seedUserProfile(userId: '');
        setCurrentUser();
      },
    };
    for (final refusal in refusals.entries) {
      test('sends no Sentry event when ${refusal.key}', () async {
        final sentry = captureSentryForThisTest();
        refusal.value();

        final result = await useCase(estimationName: testEstimationName);

        expect(result.isLeft(), isTrue);
        expectWarnedWithoutEvent(sentry);
      });
    }

    final failures = <String, void Function()>{
      'the profile cannot be read': () {
        setCurrentUser();
        fakeSupabaseWrapper.shouldThrowOnSelect = true;
      },
      'the phone cannot save the estimation': () {
        setCurrentUser();
        seedUserProfile();
        fakePhoneDatabase.executeError = Exception('disk full');
      },
    };
    for (final failure in failures.entries) {
      test('sends one Sentry event when ${failure.key}', () async {
        final sentry = captureSentryForThisTest();
        failure.value();

        final result = await useCase(estimationName: testEstimationName);

        expect(result.isLeft(), isTrue);
        expect(sentry.exceptions, hasLength(1));
        expect(sentry.messages, isEmpty);
      });
    }

    test('returns unexpected error when project ID is null', () async {
      setCurrentUser();
      seedUserProfile();
      fakeCurrentProjectNotifier.reset(projectId: null);

      final result = await useCase(estimationName: testEstimationName);

      expectUnexpectedError(result);
    });

    test('returns unexpected error when project ID is empty', () async {
      setCurrentUser();
      seedUserProfile();
      fakeCurrentProjectNotifier.reset(projectId: '');

      final result = await useCase(estimationName: testEstimationName);

      expectUnexpectedError(result);
    });

    test(
      'returns authentication error when user credentials are null',
      () async {
        fakeSupabaseWrapper.setCurrentUser(null);
        seedUserProfile();

        final result = await useCase(estimationName: testEstimationName);

        expectAuthenticationError(result);
      },
    );

    test('returns authentication error when user profile is null', () async {
      fakeSupabaseWrapper.shouldThrowOnSelect = true;
      setCurrentUser();

      final result = await useCase(estimationName: testEstimationName);

      expectAuthenticationError(result);
    });

    test('returns authentication error when user profile is null', () async {
      setCurrentUser();

      final result = await useCase(estimationName: testEstimationName);

      expectAuthenticationError(result);
    });

    test(
      'returns authentication error when get user profile throws an error',
      () async {
        setCurrentUser();
        fakeSupabaseWrapper.shouldThrowOnSelect = true;

        final result = await useCase(estimationName: testEstimationName);

        expectAuthenticationError(result);
      },
    );

    test('returns authentication error when user ID is empty', () async {
      seedUserProfile(userId: '');
      setCurrentUser();

      final result = await useCase(estimationName: testEstimationName);

      expectAuthenticationError(result);
    });

    test(
      'returns the failure when the phone cannot save the estimation',
      () async {
        setCurrentUser();
        seedUserProfile();
        fakePhoneDatabase.executeError = Exception('disk full');

        final result = await useCase(estimationName: testEstimationName);

        expect(result.getLeftOrNull(), isA<UnexpectedFailure>());
      },
    );
  });
}
