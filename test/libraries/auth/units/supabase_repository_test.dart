import 'dart:io';

import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/repositories/supabase_repository_impl.dart';
import 'package:construculator/libraries/auth/testing/auth_test_module.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../utils/sentry_text_expectations.dart';

void main() {
  late FakeSupabaseWrapper fakeSupabaseWrapper;
  late SupabaseRepositoryImpl authRepository;
  late Clock clock;

  setUp(() {
    Modular.init(_TestAppModule());
    fakeSupabaseWrapper = Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
    authRepository =
        Modular.get<AuthRepository>(key: 'authRepositoryWithFakeDep')
            as SupabaseRepositoryImpl;
    clock = Modular.get<Clock>();
  });

  tearDown(() {
    fakeSupabaseWrapper.reset();
    Modular.destroy();
  });

  group('Auth Repository', () {
    group('User Credential Retrieval', () {
      test('getCurrentCredentials returns null when user is null', () {
        fakeSupabaseWrapper.shouldReturnUser = false;
        final credentials = authRepository.getCurrentCredentials();
        expect(credentials, isNull);
      });

      test(
        'getCurrentCredentials should return user if user is already logged in',
        () async {
          fakeSupabaseWrapper.setCurrentUser(
            FakeUser(
              id: 'currentuser123',
              email: 'currentuser@example.com',
              appMetadata: {},
              userMetadata: {},
              createdAt: clock.now().toIso8601String(),
            ),
          );
          expect(
            authRepository.getCurrentCredentials()!.email,
            equals('currentuser@example.com'),
          );
          expect(
            authRepository.getCurrentCredentials()!.id,
            equals('currentuser123'),
          );
        },
      );

      test('getCurrentCredentials should map metadata correctly', () async {
        final now = clock.now();
        final appMetadata = {
          'role': 'admin',
          'permissions': ['read', 'write'],
        };
        final userMetadata = {'name': 'John Doe', 'theme': 'dark'};

        fakeSupabaseWrapper.setCurrentUser(
          FakeUser(
            id: 'user123',
            email: 'user@example.com',
            appMetadata: appMetadata,
            userMetadata: userMetadata,

            createdAt: now.toIso8601String(),
          ),
        );

        final credentials = authRepository.getCurrentCredentials();
        expect(credentials, isNotNull);
        expect(credentials!.id, equals('user123'));
        expect(credentials.email, equals('user@example.com'));
        expect(credentials.metadata['role'], equals('admin'));
        expect(credentials.metadata['permissions'], equals(['read', 'write']));
        expect(credentials.metadata['name'], equals('John Doe'));
        expect(credentials.metadata['theme'], equals('dark'));
        expect(
          credentials.createdAt.toIso8601String(),
          equals(now.toIso8601String()),
        );
      });

      test('getCurrentCredentials should handle empty metadata', () async {
        fakeSupabaseWrapper.setCurrentUser(
          FakeUser(
            id: 'user123',
            email: 'user@example.com',
            appMetadata: {},
            userMetadata: null,

            createdAt: clock.now().toIso8601String(),
          ),
        );

        final credentials = authRepository.getCurrentCredentials();
        expect(credentials, isNotNull);
        expect(credentials!.metadata, isEmpty);
      });
    });
    group('User Profile Management', () {
      group('Retrieve User Profile', () {
        test('should get complete user profile for active user', () async {
          const credentialId = 'cred-123-active-user';
          fakeSupabaseWrapper.addTableData('users', [
            {
              'id': '123',
              'credential_id': credentialId,
              'email': 'project.manager@construction.com',
              'phone': '+1-555-123-4567',
              'first_name': 'Sarah',
              'last_name': 'Johnson',
              'professional_role': 'Project Manager',
              'profile_photo_url':
                  'https://storage.example.com/photos/sarah.jpg',
              'created_at': '2023-01-15T08:30:00Z',
              'updated_at': '2023-12-01T14:22:00Z',
              'user_status': 'active',
              'user_preferences': {
                'theme': 'light',
                'notifications': true,
                'language': 'en',
              },
            },
          ]);

          final result = await authRepository.getUserProfile(credentialId);

          expect(result, isNotNull);
          expect(result!.email, equals('project.manager@construction.com'));
          expect(result.firstName, equals('Sarah'));
          expect(result.lastName, equals('Johnson'));
          expect(result.professionalRole, equals('Project Manager'));
          expect(result.userStatus, equals(UserProfileStatus.active));
          expect(result.userPreferences['theme'], equals('light'));

          final methodCalls = fakeSupabaseWrapper.getMethodCallsFor(
            'selectSingle',
          );
          expect(methodCalls.first['table'], equals('users'));
          expect(methodCalls.first['filterColumn'], equals('credential_id'));
          expect(methodCalls.first['filterValue'], equals(credentialId));
        });

        test(
          'should get complete user profile for active user with string preferences',
          () async {
            const credentialId = 'cred-123-active-user';
            fakeSupabaseWrapper.addTableData('users', [
              {
                'id': '123',
                'credential_id': credentialId,
                'email': 'project.manager@construction.com',
                'phone': '+1-555-123-4567',
                'first_name': 'Sarah',
                'last_name': 'Johnson',
                'professional_role': 'Project Manager',
                'profile_photo_url':
                    'https://storage.example.com/photos/sarah.jpg',
                'created_at': '2023-01-15T08:30:00Z',
                'updated_at': '2023-12-01T14:22:00Z',
                'user_status': 'active',
                'user_preferences': {
                  'theme': 'light',
                  'notifications': true,
                  'language': 'en',
                },
              },
            ]);

            final result = await authRepository.getUserProfile(credentialId);

            expect(result, isNotNull);
            expect(result!.email, equals('project.manager@construction.com'));
            expect(result.firstName, equals('Sarah'));
            expect(result.lastName, equals('Johnson'));
            expect(result.professionalRole, equals('Project Manager'));
            expect(result.userStatus, equals(UserProfileStatus.active));
            expect(result.userPreferences['theme'], equals('light'));

            final methodCalls = fakeSupabaseWrapper.getMethodCallsFor(
              'selectSingle',
            );
            expect(methodCalls.first['table'], equals('users'));
            expect(methodCalls.first['filterColumn'], equals('credential_id'));
            expect(methodCalls.first['filterValue'], equals(credentialId));
          },
        );

        test('should get user profile for inactive user', () async {
          const credentialId = 'cred-456-inactive-user';
          fakeSupabaseWrapper.addTableData('users', [
            {
              'id': '456',
              'credential_id': credentialId,
              'email': 'former.employee@construction.com',
              'phone': null,
              'first_name': 'Mike',
              'last_name': 'Chen',
              'professional_role': 'Former Supervisor',
              'profile_photo_url': null,
              'user_status': 'inactive',
              'created_at': '2022-06-01T00:00:00Z',
              'updated_at': '2023-08-15T00:00:00Z',
              'user_preferences': {
                'theme': 'light',
                'notifications': true,
                'language': 'en',
              },
            },
          ]);

          final result = await authRepository.getUserProfile(credentialId);

          expect(result, isNotNull);
          expect(result!.userStatus, equals(UserProfileStatus.inactive));
          expect(result.userPreferences, isNotEmpty);
          expect(result.phone, isNull);
          expect(result.profilePhotoUrl, isNull);
        });

        test('should return null for non-existent user profile', () async {
          const nonExistentCredentialId = 'cred-999-not-found';

          final result = await authRepository.getUserProfile(
            nonExistentCredentialId,
          );

          expect(result, isNull);
        });

        group('Exception Handling', () {
          test('should throw on network connection failures', () async {
            fakeSupabaseWrapper.shouldThrowOnSelect = true;
            fakeSupabaseWrapper.selectExceptionType =
                SupabaseExceptionType.socket;
            fakeSupabaseWrapper.selectErrorMessage =
                'Network connection failed';

            expect(
              () => authRepository.getUserProfile('any-id'),
              throwsException,
            );
          });

          test('should throw on request timeouts', () async {
            fakeSupabaseWrapper.shouldThrowOnSelect = true;
            fakeSupabaseWrapper.selectExceptionType =
                SupabaseExceptionType.timeout;
            fakeSupabaseWrapper.selectErrorMessage = 'Request timed out';

            expect(
              () => authRepository.getUserProfile('any-id'),
              throwsException,
            );
          });

          test('should throw on Supabase auth errors', () async {
            fakeSupabaseWrapper.shouldThrowOnSelect = true;
            fakeSupabaseWrapper.authErrorCode =
                SupabaseAuthErrorCode.invalidCredentials;
            fakeSupabaseWrapper.selectErrorMessage = 'Invalid credentials';

            expect(
              () => authRepository.getUserProfile('any-id'),
              throwsException,
            );
          });

          test('should throw on Postgres database errors', () async {
            fakeSupabaseWrapper.shouldThrowOnSelect = true;
            fakeSupabaseWrapper.selectExceptionType =
                SupabaseExceptionType.postgrest;
            fakeSupabaseWrapper.postgrestErrorCode =
                PostgresErrorCode.uniqueViolation;
            fakeSupabaseWrapper.selectErrorMessage = 'Unique violation';

            expect(
              () => authRepository.getUserProfile('any-id'),
              throwsException,
            );
          });

          test('should throw on unknown errors', () async {
            fakeSupabaseWrapper.shouldThrowOnSelect = true;
            fakeSupabaseWrapper.selectExceptionType =
                SupabaseExceptionType.type;
            fakeSupabaseWrapper.selectErrorMessage = 'Unknown error';

            expect(
              () => authRepository.getUserProfile('any-id'),
              throwsA(isA<TypeError>()),
            );
          });
        });
      });

      group('Create User Profile', () {
        test('should create new active user profile', () async {
          final newUser = User(
            id: '',
            credentialId: 'cred-new-active-user',
            email: 'new.engineer@construction.com',
            phone: '+1-555-234-5678',
            firstName: 'Alex',
            lastName: 'Rodriguez',
            professionalRole: 'Site Engineer',
            profilePhotoUrl: 'https://storage.example.com/photos/alex.jpg',
            createdAt: clock.now(),
            updatedAt: clock.now(),
            userStatus: UserProfileStatus.active,
            userPreferences: {'theme': 'dark', 'units': 'metric'},
          );

          final result = await authRepository.createUserProfile(newUser);

          expect(result, isNotNull);
          expect(result!.userStatus, equals(UserProfileStatus.active));
          expect(result.email, equals('new.engineer@construction.com'));

          final methodCalls = fakeSupabaseWrapper.getMethodCallsFor('insert');
          expect(methodCalls.first['table'], equals('users'));

          final insertData = methodCalls.first['data'] as Map<String, dynamic>;
          expect(insertData['credential_id'], equals('cred-new-active-user'));
          expect(insertData['email'], equals('new.engineer@construction.com'));
          expect(insertData['user_status'], equals('active'));
          expect(
            insertData['user_preferences'],
            equals({'theme': 'dark', 'units': 'metric'}),
          );
        });

        test('should create new inactive user profile', () async {
          final newUser = User(
            id: '',
            credentialId: 'cred-new-inactive-user',
            email: 'temp.worker@construction.com',
            phone: null,
            firstName: 'Jordan',
            lastName: 'Smith',
            professionalRole: 'Temporary Worker',
            profilePhotoUrl: null,
            createdAt: clock.now(),
            updatedAt: clock.now(),
            userStatus: UserProfileStatus.inactive,
            userPreferences: {},
          );

          final result = await authRepository.createUserProfile(newUser);
          expect(result, isNotNull);
          expect(result!.userStatus, equals(UserProfileStatus.inactive));
          final methodCalls = fakeSupabaseWrapper.getMethodCallsFor('insert');
          final insertData = methodCalls.first['data'] as Map<String, dynamic>;
          expect(insertData['user_status'], equals('inactive'));
        });
      });

      group('Update User Profile', () {
        test('should update existing user profile information', () async {
          const credentialId = 'cred-update-user';
          fakeSupabaseWrapper.addTableData('users', [
            {
              'id': '789',
              'credential_id': credentialId,
              'email': 'old.email@construction.com',
              'user_status': 'inactive',
              'created_at': '2023-01-01T00:00:00Z',
              'updated_at': '2023-01-01T00:00:00Z',
            },
          ]);

          final updatedUser = User(
            id: '789',
            credentialId: credentialId,
            email: 'updated.email@construction.com',
            phone: '+1-555-999-8888',
            firstName: 'Updated',
            lastName: 'Name',
            professionalRole: 'Senior Project Manager',
            profilePhotoUrl: 'https://storage.example.com/photos/updated.jpg',
            createdAt: clock.now().subtract(Duration(days: 365)),
            updatedAt: clock.now(),
            userStatus: UserProfileStatus.active,
            userPreferences: {'theme': 'auto', 'notifications': false},
          );

          final result = await authRepository.updateUserProfile(updatedUser);

          expect(result, isNotNull);
          expect(result!.userStatus, equals(UserProfileStatus.active));
          expect(result.email, equals('updated.email@construction.com'));

          final methodCalls = fakeSupabaseWrapper.getMethodCallsFor('update');
          expect(methodCalls.first['table'], equals('users'));
          expect(methodCalls.first['filterColumn'], equals('credential_id'));
          expect(methodCalls.first['filterValue'], equals(credentialId));

          final updateData = methodCalls.first['data'] as Map<String, dynamic>;
          expect(updateData['email'], equals('updated.email@construction.com'));
          expect(updateData['user_status'], equals('active'));
          expect(
            updateData['user_preferences'],
            equals({'theme': 'auto', 'notifications': false}),
          );
        });
      });

      group('Merge User Preference', () {
        Map<String, dynamic> row(Map<String, dynamic> preferences) => {
          'id': '789',
          'credential_id': 'cred-merge-user',
          'email': 'merge@construction.com',
          'first_name': 'Merge',
          'last_name': 'User',
          'professional_role': 'Estimator',
          'created_at': '2023-01-01T00:00:00Z',
          'updated_at': '2023-01-02T00:00:00Z',
          'user_status': 'active',
          'user_preferences': preferences,
        };

        test('sets the key through the merge function and returns the '
            'updated profile', () async {
          fakeSupabaseWrapper.setRpcResponse('merge_user_preferences', [
            row({
              'theme': 'dark',
              'calculator': {'system': 'metric'},
            }),
          ]);

          final result = await authRepository.mergeUserPreference(
            'calculator',
            {'system': 'metric'},
          );

          expect(result!.userPreferences, {
            'theme': 'dark',
            'calculator': {'system': 'metric'},
          });
          final call = fakeSupabaseWrapper.getMethodCallsFor('rpc').single;
          expect(call['functionName'], 'merge_user_preferences');
          expect(call['params'], {
            'p_key': 'calculator',
            'p_value': {'system': 'metric'},
          });
          expect(fakeSupabaseWrapper.getMethodCallsFor('update'), isEmpty);
        });

        test('answers null when the user has no profile', () async {
          fakeSupabaseWrapper.setRpcResponse('merge_user_preferences', []);

          final result = await authRepository.mergeUserPreference(
            'calculator',
            {'system': 'metric'},
          );

          expect(result, isNull);
        });

        test('rethrows when the call fails', () async {
          fakeSupabaseWrapper.shouldThrowOnRpc = true;
          fakeSupabaseWrapper.rpcExceptionType =
              SupabaseExceptionType.postgrest;
          fakeSupabaseWrapper.rpcErrorMessage = 'merge failed';

          await expectLater(
            authRepository.mergeUserPreference('calculator', {}),
            throwsA(
              isA<PostgrestException>().having(
                (error) => error.message,
                'message',
                'merge failed',
              ),
            ),
          );
        });
      });
    });

    group('User Credentials Update', () {
      test('should update email and password successfully', () async {
        final fakeUser = FakeUser(
          id: 'user-1',
          email: 'old@example.com',
          appMetadata: {'role': 'user'},
          userMetadata: {},
          createdAt: clock.now().toIso8601String(),
        );
        fakeSupabaseWrapper.setCurrentUser(fakeUser);
        fakeSupabaseWrapper.shouldReturnNullUser = false;
        final result = await authRepository.updateUserEmail('new@example.com');
        expect(result, isNotNull);
        expect(result!.email, equals('new@example.com'));
        expect(result.metadata['role'], equals('user'));
      });

      test('should update only email if password is null', () async {
        final fakeUser = FakeUser(
          id: 'user-2',
          email: 'old@example.com',
          appMetadata: {'role': 'user'},
          userMetadata: {},
          createdAt: clock.now().toIso8601String(),
        );
        fakeSupabaseWrapper.setCurrentUser(fakeUser);
        fakeSupabaseWrapper.shouldReturnNullUser = false;
        final result = await authRepository.updateUserEmail('new@example.com');
        expect(result, isNotNull);
        expect(result!.email, equals('new@example.com'));
        expect(result.metadata['role'], equals('user'));
      });

      test('should update only password if email is null', () async {
        final fakeUser = FakeUser(
          id: 'user-3',
          email: 'old@example.com',
          appMetadata: {'role': 'user'},
          userMetadata: {},
          createdAt: clock.now().toIso8601String(),
        );
        fakeSupabaseWrapper.setCurrentUser(fakeUser);
        fakeSupabaseWrapper.shouldReturnNullUser = false;
        final result = await authRepository.updateUserPassword('newpass123');
        expect(result, isNotNull);
        expect(result!.email, equals('old@example.com'));
        expect(result.metadata['role'], equals('user'));
      });

      test('should return null if wrapper returns null user', () async {
        fakeSupabaseWrapper.shouldReturnNullUser = true;
        final result = await authRepository.updateUserPassword('pass');
        expect(result, isNull);
      });

      test('should throw if wrapper throws', () async {
        fakeSupabaseWrapper.shouldThrowOnUpdate = true;
        fakeSupabaseWrapper.updateExceptionType = SupabaseExceptionType.auth;
        fakeSupabaseWrapper.updateErrorMessage = 'Update failed';
        expect(
          () => authRepository.updateUserEmail('fail@example.com'),
          throwsException,
        );
      });

      test(
        'should call updateUser on the wrapper with correct attributes',
        () async {
          final fakeUser = FakeUser(
            id: 'user-4',
            email: 'old@example.com',
            appMetadata: {'role': 'user'},
            userMetadata: {},
            createdAt: clock.now().toIso8601String(),
          );
          fakeSupabaseWrapper.setCurrentUser(fakeUser);
          fakeSupabaseWrapper.shouldReturnNullUser = false;
          await authRepository.updateUserEmail('new@example.com');
          final calls = fakeSupabaseWrapper.getMethodCallsFor('updateUser');
          expect(calls, isNotEmpty);
          final attrs = calls.last['userAttributes'];
          expect(attrs.email, equals('new@example.com'));
        },
      );
    });

    group('Sentry breadcrumbs', () {
      const personalEmail = 'new.engineer@construction.com';
      const logTag = '[SupabaseRepositoryImpl]';
      late FakeSentryWrapper sentryWrapper;

      setUp(() {
        sentryWrapper = FakeSentryWrapper();
        AppLogger.setSentryWrapper(sentryWrapper);
      });

      tearDown(() {
        AppLogger.setSentryWrapper(null);
      });

      User profileFor(String email) => User(
        id: '789',
        credentialId: 'cred-breadcrumb-user',
        email: email,
        firstName: 'Alex',
        lastName: 'Rodriguez',
        professionalRole: 'Site Engineer',
        createdAt: clock.now(),
        updatedAt: clock.now(),
        userStatus: UserProfileStatus.active,
        userPreferences: {},
      );

      List<String> breadcrumbMessages() =>
          sentryWrapper.breadcrumbs.map((b) => b.message).toList();

      void expectNoPersonalValues() {
        for (final message in breadcrumbMessages()) {
          expect(message, isNot(contains(personalEmail)));
          expect(message, isNot(contains('Alex')));
          expect(message, isNot(contains('Rodriguez')));
        }
      }

      group('when the database fails with text that quotes the email', () {
        setUp(() {
          fakeSupabaseWrapper
            ..shouldThrowOnSelect = true
            ..selectExceptionType = SupabaseExceptionType.postgrest
            ..selectErrorMessage = textQuotingEmail
            ..shouldThrowOnInsert = true
            ..insertExceptionType = SupabaseExceptionType.postgrest
            ..insertErrorMessage = textQuotingEmail
            ..shouldThrowOnUpdate = true
            ..updateExceptionType = SupabaseExceptionType.postgrest
            ..updateErrorMessage = textQuotingEmail;
          fakeSupabaseWrapper.setCurrentUser(
            FakeUser(
              id: 'user-1',
              email: 'old@example.com',
              appMetadata: {},
              userMetadata: {},
              createdAt: clock.now().toIso8601String(),
            ),
          );
        });

        final operations = <String, (String, Future<Object?> Function())>{
          'getUserProfile': (
            'Error getting user profile',
            () => authRepository.getUserProfile('cred-1'),
          ),
          'createUserProfile': (
            'Error creating user profile',
            () => authRepository.createUserProfile(profileFor(personalEmail)),
          ),
          'updateUserProfile': (
            'Error updating user profile',
            () => authRepository.updateUserProfile(profileFor(personalEmail)),
          ),
          'updateUserEmail': (
            'Error updating user email',
            () => authRepository.updateUserEmail(personalEmail),
          ),
          'updateUserPassword': (
            'Error updating user password',
            () => authRepository.updateUserPassword('newpass123'),
          ),
        };

        for (final operation in operations.entries) {
          test(
            '${operation.key} reports the error type, not its text',
            () async {
              final (message, run) = operation.value;

              await expectLater(run(), throwsA(isA<PostgrestException>()));

              expect(
                sentryWrapper.exceptions.map(
                  (call) => call.exception.toString(),
                ),
                ['PostgrestException'],
              );
              expect(
                sentryWrapper.exceptions.single.contexts!['log']['message'],
                '$logTag $message: PostgrestException',
              );
              expectNoTextReachedSentry(sentryWrapper, leakedEmail);
            },
          );
        }
      });

      test('a lost connection is a breadcrumb, not a Sentry event', () async {
        fakeSupabaseWrapper
          ..shouldThrowOnSelect = true
          ..selectExceptionType = SupabaseExceptionType.socket;

        await expectLater(
          authRepository.getUserProfile('cred-1'),
          throwsA(isA<SocketException>()),
        );

        expect(sentryWrapper.exceptions, isEmpty);
        expect(
          breadcrumbMessages(),
          contains('$logTag Error getting user profile: SocketException'),
        );
      });

      test('createUserProfile names the operation and outcome only', () async {
        await authRepository.createUserProfile(profileFor(personalEmail));

        expect(breadcrumbMessages(), [
          '$logTag Creating user profile',
          '$logTag User profile created successfully',
        ]);
        expectNoPersonalValues();
      });

      test('updateUserProfile names the operation and outcome only', () async {
        fakeSupabaseWrapper.addTableData('users', [
          {
            'id': '789',
            'credential_id': 'cred-breadcrumb-user',
            'email': 'old.email@construction.com',
            'user_status': 'inactive',
            'created_at': '2023-01-01T00:00:00Z',
            'updated_at': '2023-01-01T00:00:00Z',
          },
        ]);

        await authRepository.updateUserProfile(profileFor(personalEmail));

        expect(breadcrumbMessages(), [
          '$logTag Updating user profile',
          '$logTag User profile updated successfully',
        ]);
        expectNoPersonalValues();
      });

      test('updateUserEmail names the operation without the new email', () async {
        fakeSupabaseWrapper.setCurrentUser(
          FakeUser(
            id: 'user-1',
            email: 'old@example.com',
            appMetadata: {},
            userMetadata: {},
            createdAt: clock.now().toIso8601String(),
          ),
        );

        await authRepository.updateUserEmail(personalEmail);

        expect(breadcrumbMessages(), [
          '$logTag Updating user email',
        ]);
        expectNoPersonalValues();
      });

      test('updateUserPassword names the operation and outcome', () async {
        fakeSupabaseWrapper.setCurrentUser(
          FakeUser(
            id: 'user-1',
            email: 'old@example.com',
            appMetadata: {},
            userMetadata: {},
            createdAt: clock.now().toIso8601String(),
          ),
        );

        await authRepository.updateUserPassword('newpass123');

        expect(breadcrumbMessages(), ['$logTag Updating user password']);
      });

      test('updateUserPassword warns that no user was found', () async {
        fakeSupabaseWrapper.shouldReturnNullUser = true;

        await authRepository.updateUserPassword('newpass123');

        expect(breadcrumbMessages(), [
          '$logTag Updating user password',
          '$logTag No user found for password update',
        ]);
      });

      test(
        'updateUserEmail warns that no user was found without the new email',
        () async {
          fakeSupabaseWrapper.shouldReturnNullUser = true;

          await authRepository.updateUserEmail(personalEmail);

          expect(breadcrumbMessages(), [
            '$logTag Updating user email',
            '$logTag No user found for email update',
          ]);
          expectNoPersonalValues();
        },
      );
    });
  });
}

class _TestAppModule extends Module {
  @override
  List<Module> get imports => [AuthTestModule()];
}
