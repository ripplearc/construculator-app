import 'dart:async';

import 'package:construculator/libraries/errors/exceptions.dart';
import 'package:construculator/libraries/project/domain/permission_constants.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_auth_response.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_session.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/clock_test_module.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

FakeUser _restoredUser() =>
    FakeUser(id: 'restored-user', createdAt: '2026-01-01T00:00:00Z');

void main() {
  late FakeSupabaseWrapper fakeWrapper;

  setUp(() {
    Modular.init(_TestAppModule());
    fakeWrapper = Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
  });

  tearDown(() {
    Modular.destroy();
  });
  group('FakeSupabaseWrapper', () {
    group('Table watch streams', () {
      const table = 'projects';
      const primaryKey = ['id'];

      test(
        'watchTable emits initial data and updates on insert/update/delete',
        () async {
          final emissions = <List<Map<String, dynamic>>>[];
          final done = Completer<void>();
          final subscription = fakeWrapper
              .watchTable(table: table, primaryKey: primaryKey)
              .listen(
                (data) {
                  emissions.add(data);
                  if (emissions.length >= 5) done.complete();
                },
                onDone: () => done.complete(),
                onError: (e, s) => done.completeError(e, s),
              );

          await pumpEventQueue();
          await fakeWrapper.insert(
            table: table,
            data: {'name': 'Initial Project'},
          );
          await fakeWrapper.insert(
            table: table,
            data: {'name': 'Second Project'},
          );
          await fakeWrapper.update(
            table: table,
            data: {'name': 'Updated Project'},
            filterColumn: 'id',
            filterValue: '1',
          );
          await fakeWrapper.delete(
            table: table,
            filterColumn: 'id',
            filterValue: '1',
          );

          await done.future;
          await subscription.cancel();

          expect(emissions[0], isEmpty);
          expect(emissions[1], hasLength(1));
          expect(emissions[1].single['name'], 'Initial Project');
          expect(emissions[2], hasLength(2));
          expect(
            emissions[2].every((row) => row['name'] != 'Updated Project'),
            isTrue,
          );
          expect(emissions[3], hasLength(2));
          expect(
            emissions[3].any(
              (row) => row['id'] == '1' && row['name'] == 'Updated Project',
            ),
            isTrue,
          );
          expect(emissions[4], hasLength(1));
          expect(emissions[4].single['name'], 'Second Project');
          expect(emissions[4].single['id'], '2');
        },
      );

      test(
        'watchTableFiltered applies filter, reacts to mutations, and clearAllData emits empty',
        () async {
          await fakeWrapper.insert(
            table: table,
            data: {'name': 'B - published', 'status': 'published'},
          );
          await fakeWrapper.insert(
            table: table,
            data: {'name': 'C - published', 'status': 'published'},
          );

          final emissions = <List<Map<String, dynamic>>>[];
          final done = Completer<void>();
          final subscription = fakeWrapper
              .watchTableFiltered(
                table: table,
                primaryKey: primaryKey,
                filterColumn: 'status',
                filterValue: 'published',
              )
              .listen(
                (data) {
                  emissions.add(data);
                  if (data.isEmpty && !done.isCompleted) done.complete();
                },
                onDone: () {
                  if (!done.isCompleted) done.complete();
                },
                onError: (e, s) => done.completeError(e, s),
              );

          await pumpEventQueue();
          fakeWrapper.clearAllData();
          await done.future;
          await subscription.cancel();

          expect(emissions.first, isNotEmpty);
          expect(
            emissions.first.every((r) => r['status'] == 'published'),
            isTrue,
          );
          expect(emissions.last, isEmpty);
        },
      );

      test(
        'dispose closes table controllers and stops further emissions',
        () async {
          final emissions = <List<Map<String, dynamic>>>[];
          final firstEmission = Completer<void>();
          final subscription = fakeWrapper
              .watchTable(table: table, primaryKey: primaryKey)
              .listen((data) {
                emissions.add(data);
                if (!firstEmission.isCompleted) firstEmission.complete();
              });

          await firstEmission.future;

          final countBeforeDispose = emissions.length;
          fakeWrapper.dispose();

          await fakeWrapper.insert(
            table: table,
            data: {'name': 'Should not be emitted'},
          );
          await subscription.cancel();

          expect(emissions.length, countBeforeDispose);
        },
      );
    });

    group('FakeSupabaseWrapper Authentication Methods', () {
      group('signInWithPassword', () {
        test(
          'returns success with user when configured for successful sign-in',
          () async {
            final result = await fakeWrapper.signInWithPassword(
              email: 'test@example.com',
              password: 'password123',
            );

            expect(result.user, isNotNull);
            expect(result.user!.email, equals('test@example.com'));
            expect(result.session, isNotNull);
            expect(fakeWrapper.currentUser, isNotNull);
            expect(fakeWrapper.isAuthenticated, isTrue);
          },
        );

        test('throws exception when configured to fail sign-in', () async {
          fakeWrapper.shouldThrowOnSignIn = true;
          fakeWrapper.signInErrorMessage = 'Invalid credentials';

          expect(
            () async => await fakeWrapper.signInWithPassword(
              email: 'test@example.com',
              password: 'wrong-password',
            ),
            throwsA(
              isA<supabase.AuthException>().having(
                (e) => e.toString(),
                'message',
                contains('Invalid credentials'),
              ),
            ),
          );
        });

        test(
          'returns null user when configured for null user on sign-in',
          () async {
            fakeWrapper.shouldReturnNullUser = true;

            final result = await fakeWrapper.signInWithPassword(
              email: 'test@example.com',
              password: 'password123',
            );

            expect(result.user, isNull);
            expect(result.session, isNull);
          },
        );
      });

      group('signUp', () {
        test('returns success with new user on successful sign-up', () async {
          final result = await fakeWrapper.signUp(
            email: 'new@example.com',
            password: 'password123',
          );

          expect(result.user, isNotNull);
          expect(result.user!.email, equals('new@example.com'));
          expect(result.session, isNotNull);
          expect(fakeWrapper.currentUser, isNotNull);
          expect(fakeWrapper.isAuthenticated, isTrue);
        });

        test('throws exception when configured to fail sign-up', () async {
          fakeWrapper.shouldThrowOnSignUp = true;
          fakeWrapper.signUpErrorMessage = 'Email already exists';

          expect(
            () async => await fakeWrapper.signUp(
              email: 'existing@example.com',
              password: 'password123',
            ),
            throwsA(
              isA<supabase.AuthException>().having(
                (e) => e.toString(),
                'message',
                contains('Email already exists'),
              ),
            ),
          );
        });
      });

      group('signInWithOtp', () {
        test(
          'completes successfully when configured for OTP sign-in',
          () async {
            expect(
              () async => await fakeWrapper.signInWithOtp(
                email: 'test@example.com',
                shouldCreateUser: true,
              ),
              returnsNormally,
            );
          },
        );

        test('throws exception when configured to fail OTP sign-in', () async {
          fakeWrapper.shouldThrowOnOtp = true;
          fakeWrapper.otpErrorMessage = 'Failed to send OTP';

          expect(
            () async => await fakeWrapper.signInWithOtp(
              email: 'test@example.com',
              shouldCreateUser: true,
            ),
            throwsA(
              isA<supabase.AuthException>().having(
                (e) => e.toString(),
                'message',
                contains('Failed to send OTP'),
              ),
            ),
          );
        });
      });

      group('verifyOTP', () {
        test(
          'returns success with user on successful OTP verification',
          () async {
            final result = await fakeWrapper.verifyOTP(
              email: 'otp@example.com',
              token: '123456',
              type: supabase.OtpType.email,
            );

            expect(result.user, isNotNull);
            expect(result.user!.email, equals('otp@example.com'));
            expect(result.session, isNotNull);
            expect(fakeWrapper.currentUser, isNotNull);
            expect(fakeWrapper.isAuthenticated, isTrue);
          },
        );

        test(
          'throws exception when configured to fail OTP verification',
          () async {
            fakeWrapper.shouldThrowOnVerifyOtp = true;
            fakeWrapper.verifyOtpErrorMessage = 'Invalid OTP code';

            expect(
              () async => await fakeWrapper.verifyOTP(
                email: 'test@example.com',
                token: 'invalid',
                type: supabase.OtpType.email,
              ),
              throwsA(
                isA<supabase.AuthException>().having(
                  (e) => e.toString(),
                  'message',
                  contains('Invalid OTP code'),
                ),
              ),
            );
          },
        );
      });

      group('resetPasswordForEmail', () {
        test(
          'completes successfully when configured for password reset',
          () async {
            expect(
              () async => await fakeWrapper.resetPasswordForEmail(
                'test@example.com',
                redirectTo: null,
              ),
              returnsNormally,
            );
          },
        );

        test(
          'throws exception when configured to fail password reset',
          () async {
            fakeWrapper.shouldThrowOnResetPassword = true;
            fakeWrapper.resetPasswordErrorMessage = 'User not found';

            expect(
              () async => await fakeWrapper.resetPasswordForEmail(
                'notfound@example.com',
                redirectTo: null,
              ),
              throwsA(
                isA<supabase.AuthException>().having(
                  (e) => e.toString(),
                  'message',
                  contains('User not found'),
                ),
              ),
            );
          },
        );
      });

      group('readSavedSession', () {
        test('says nothing is saved until a session is seeded', () async {
          expect(
            await fakeWrapper.readSavedSession(),
            isA<SavedSessionAbsent>(),
          );
        });

        test('returns the seeded session text', () async {
          fakeWrapper.seedSavedSession('{"access_token":"a"}');

          expect(
            await fakeWrapper.readSavedSession(),
            const SavedSessionFound('{"access_token":"a"}'),
          );
        });

        test('says it cannot tell when the read is set to fail', () async {
          fakeWrapper.seedSavedSession('{"access_token":"a"}');
          fakeWrapper.shouldFailReadSavedSession = true;

          expect(
            await fakeWrapper.readSavedSession(),
            isA<SavedSessionUnknown>(),
          );
        });

        test('signing out removes the saved session', () async {
          fakeWrapper.seedSavedSession('{"access_token":"a"}');

          await fakeWrapper.signOut();

          expect(
            await fakeWrapper.readSavedSession(),
            isA<SavedSessionAbsent>(),
          );
        });

        test('keeps returning the old session for the configured number of '
            'reads after a sign-out', () async {
          fakeWrapper.seedSavedSession('{"access_token":"a"}');
          fakeWrapper.savedSessionReadsAfterSignOutBeforeRemoval = 2;

          await fakeWrapper.signOut();

          expect(
            await fakeWrapper.readSavedSession(),
            isA<SavedSessionFound>(),
          );
          expect(
            await fakeWrapper.readSavedSession(),
            isA<SavedSessionFound>(),
          );
          expect(
            await fakeWrapper.readSavedSession(),
            isA<SavedSessionAbsent>(),
          );
        });

        test('calls afterReadSavedSession after every read', () async {
          var calls = 0;
          fakeWrapper.afterReadSavedSession = () => calls++;

          await fakeWrapper.readSavedSession();
          await fakeWrapper.readSavedSession();

          expect(calls, 2);
        });

        test('a sign-out set to fail after ending the session removes the '
            'session and then throws', () async {
          fakeWrapper.setCurrentUser(
            FakeUser(id: 'u1', createdAt: '2026-01-01'),
          );
          fakeWrapper.shouldThrowAfterSignOutEndedSession = true;

          await expectLater(fakeWrapper.signOut(), throwsA(anything));

          expect(fakeWrapper.currentSession, isNull);
        });

        test(
          'a sign-out with a gate ends the session at once and finishes only '
          'when the gate completes',
          () async {
            fakeWrapper.setCurrentUser(
              FakeUser(id: 'u1', createdAt: '2026-01-01'),
            );
            final gate = Completer<void>();
            fakeWrapper.signOutGate = gate;
            var finished = false;

            final signingOut = fakeWrapper.signOut().then(
              (_) => finished = true,
            );

            expect(fakeWrapper.currentSession, isNull);
            expect(finished, isFalse);
            gate.complete();
            await signingOut;
            expect(finished, isTrue);
          },
        );

        test(
          'removeSavedSession removes the session and emits no event',
          () async {
            fakeWrapper.seedSavedSession('{broken');
            final events = <supabase.AuthState>[];
            final subscription = fakeWrapper.onAuthStateChange.listen(
              events.add,
            );

            await fakeWrapper.removeSavedSession();
            await subscription.cancel();

            expect(
              await fakeWrapper.readSavedSession(),
              isA<SavedSessionAbsent>(),
            );
            expect(events, isEmpty);
          },
        );

        test('removeSavedSession throws when set to fail and keeps the '
            'session', () async {
          fakeWrapper.seedSavedSession('{broken');
          fakeWrapper.shouldThrowOnRemoveSavedSession = true;

          await expectLater(fakeWrapper.removeSavedSession(), throwsException);

          expect(
            await fakeWrapper.readSavedSession(),
            isA<SavedSessionFound>(),
          );
        });

        test('reset removes the saved session and the failure', () async {
          fakeWrapper.seedSavedSession('{"access_token":"a"}');
          fakeWrapper.shouldFailReadSavedSession = true;

          fakeWrapper.reset();

          expect(
            await fakeWrapper.readSavedSession(),
            isA<SavedSessionAbsent>(),
          );
        });
      });

      group('fresh sign-in mark', () {
        late List<supabase.AuthState> events;

        setUp(() {
          events = [];
          fakeWrapper.onAuthStateChange.listen(events.add);
        });

        final signIns =
            <
              String,
              ({
                Future<Object?> Function() run,
                void Function() makeThrow,
                bool canReturnNoUser,
              })
            >{
              'signInWithPassword': (
                run: () => fakeWrapper.signInWithPassword(
                  email: 'test@example.com',
                  password: 'password123',
                ),
                makeThrow: () => fakeWrapper.shouldThrowOnSignIn = true,
                canReturnNoUser: true,
              ),
              'signUp': (
                run: () => fakeWrapper.signUp(
                  email: 'test@example.com',
                  password: 'password123',
                ),
                makeThrow: () => fakeWrapper.shouldThrowOnSignUp = true,
                canReturnNoUser: true,
              ),
              'verifyOTP': (
                run: () => fakeWrapper.verifyOTP(
                  email: 'test@example.com',
                  token: '123456',
                  type: supabase.OtpType.email,
                ),
                makeThrow: () => fakeWrapper.shouldThrowOnVerifyOtp = true,
                canReturnNoUser: true,
              ),
              'exchangeCodeForSession': (
                run: () => fakeWrapper.exchangeCodeForSession('auth-code'),
                makeThrow: () => fakeWrapper.shouldThrowOnExchangeCode = true,
                canReturnNoUser: false,
              ),
              'setSession': (
                run: () => fakeWrapper.setSession(
                  'refresh-token',
                  accessToken: 'access-token',
                ),
                makeThrow: () => fakeWrapper.shouldThrowOnSetSession = true,
                canReturnNoUser: false,
              ),
              'signInWithIdToken': (
                run: () => fakeWrapper.signInWithIdToken(
                  provider: supabase.OAuthProvider.google,
                  idToken: 'id-token',
                ),
                makeThrow: () => fakeWrapper.shouldThrowOnIdToken = true,
                canReturnNoUser: false,
              ),
            };

        for (final signIn in signIns.entries) {
          test('${signIn.key} makes its sign-in event fresh', () async {
            await signIn.value.run();

            expect(
              await fakeWrapper.claimFreshSignIn(events.single),
              isNotNull,
            );
          });

          test('${signIn.key} that throws leaves no mark', () async {
            signIn.value.makeThrow();
            await expectLater(
              signIn.value.run(),
              throwsA(isA<supabase.AuthException>()),
            );
            fakeWrapper.setCurrentUser(_restoredUser());

            expect(await fakeWrapper.claimFreshSignIn(events.last), isNull);
          });

          if (signIn.value.canReturnNoUser) {
            test('${signIn.key} that returns no user leaves no mark', () async {
              fakeWrapper.shouldReturnNullUser = true;
              await signIn.value.run();
              fakeWrapper.setCurrentUser(_restoredUser());

              expect(await fakeWrapper.claimFreshSignIn(events.last), isNull);
            });
          }
        }

        test(
          'exchangeCodeForSession that fails with another error leaves no mark',
          () async {
            fakeWrapper.exchangeCodeFailure = StateError('storage failed');
            await expectLater(
              fakeWrapper.exchangeCodeForSession('auth-code'),
              throwsStateError,
            );
            fakeWrapper.setCurrentUser(_restoredUser());

            expect(await fakeWrapper.claimFreshSignIn(events.last), isNull);
          },
        );

        test('signInWithOAuth sets no mark', () async {
          await fakeWrapper.signInWithOAuth(supabase.OAuthProvider.google);
          fakeWrapper.setCurrentUser(_restoredUser());

          expect(await fakeWrapper.claimFreshSignIn(events.last), isNull);
        });

        test('signInWithOAuth that throws reports the failure', () async {
          fakeWrapper.shouldThrowOnOAuth = true;

          await expectLater(
            fakeWrapper.signInWithOAuth(supabase.OAuthProvider.google),
            throwsA(isA<supabase.AuthException>()),
          );
        });

        test('exchangeCodeForSession for a recovery link is fresh', () async {
          fakeWrapper.signInEvent = supabase.AuthChangeEvent.passwordRecovery;

          await fakeWrapper.exchangeCodeForSession('auth-code');

          expect(
            events.single.event,
            supabase.AuthChangeEvent.passwordRecovery,
          );
          expect(await fakeWrapper.claimFreshSignIn(events.single), isNotNull);
        });

        test(
          'setSession with only a refresh token is not a sign-in and keeps no mark',
          () async {
            await fakeWrapper.setSession('refresh-token');
            final renewal = events.single;
            fakeWrapper.setCurrentUser(fakeWrapper.currentUser as FakeUser);

            expect(renewal.event, supabase.AuthChangeEvent.tokenRefreshed);
            expect(await fakeWrapper.claimFreshSignIn(renewal), isNull);
            expect(await fakeWrapper.claimFreshSignIn(events.last), isNull);
          },
        );

        test(
          'setSession returns and sends the access token it was given',
          () async {
            final response = await fakeWrapper.setSession(
              'refresh-token',
              accessToken: 'given-access-token',
            );

            expect(response.session!.accessToken, 'given-access-token');
            expect(events.single.session!.accessToken, 'given-access-token');
          },
        );

        test(
          'setSession with only a refresh token returns the session it sends',
          () async {
            final response = await fakeWrapper.setSession('refresh-token');

            expect(response.session!.accessToken, isNotEmpty);
            expect(
              response.session!.accessToken,
              events.single.session!.accessToken,
            );
          },
        );

        test('setCurrentUser sets no mark', () async {
          fakeWrapper.setCurrentUser(_restoredUser());

          expect(await fakeWrapper.claimFreshSignIn(events.single), isNull);
        });

        test('reset removes marks that were not handled', () async {
          await fakeWrapper.signInWithPassword(
            email: 'test@example.com',
            password: 'password123',
          );

          fakeWrapper.reset();

          expect(await fakeWrapper.claimFreshSignIn(events.single), isNull);
        });

        test(
          'a second sign-in of the same user is fresh after the first was handled',
          () async {
            await fakeWrapper.signInWithPassword(
              email: 'test@example.com',
              password: 'password123',
            );
            final first = await fakeWrapper.claimFreshSignIn(events.last);
            first!.markHandled();

            await fakeWrapper.signInWithPassword(
              email: 'test@example.com',
              password: 'password123',
            );

            expect(await fakeWrapper.claimFreshSignIn(events.last), isNotNull);
          },
        );

        test('a handled sign-in is no longer fresh', () async {
          await fakeWrapper.signInWithPassword(
            email: 'test@example.com',
            password: 'password123',
          );
          final claim = await fakeWrapper.claimFreshSignIn(events.single);

          claim!.markHandled();

          expect(await fakeWrapper.claimFreshSignIn(events.single), isNull);
        });
      });

      group('signOut', () {
        test('completes successfully and clears user session', () async {
          // Sign in a user first to establish a session
          await fakeWrapper.signInWithPassword(
            email: 'test@example.com',
            password: 'password',
          );
          expect(
            fakeWrapper.isAuthenticated,
            isTrue,
            reason: 'User should be authenticated before sign out',
          );

          await fakeWrapper.signOut();

          expect(fakeWrapper.currentUser, isNull);
          expect(fakeWrapper.isAuthenticated, isFalse);
        });

        test('throws exception when configured to fail sign-out', () async {
          fakeWrapper.shouldThrowOnSignOut = true;
          fakeWrapper.signOutErrorMessage = 'Sign out failed';

          expect(
            () async => await fakeWrapper.signOut(),
            throwsA(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains('Sign out failed'),
              ),
            ),
          );
        });
      });
    });
    group('FakeSupabaseWrapper Authentication State', () {
      test('currentUser returns the currently signed-in user', () async {
        await fakeWrapper.signInWithPassword(
          email: 'current@example.com',
          password: 'password',
        );

        final user = fakeWrapper.currentUser;
        expect(user, isNotNull);
        expect(user!.email, equals('current@example.com'));
      });

      test('currentUser returns null when no user is signed in', () {
        final user = fakeWrapper.currentUser;
        expect(user, isNull);
      });

      test('currentSession returns null when no user is signed in', () {
        expect(fakeWrapper.currentSession, isNull);
      });

      test(
        'currentSession returns a FakeSession with correct tokens after sign-in',
        () async {
          await fakeWrapper.signInWithPassword(
            email: 'session@example.com',
            password: 'password',
          );

          final session = fakeWrapper.currentSession;
          expect(session, isA<FakeSession>());
          expect(session!.user.email, equals('session@example.com'));
          expect(
            session.accessToken,
            equals('fake-access-token-${fakeWrapper.currentUser!.id}'),
          );
          expect(session.refreshToken, equals('fake-refresh-token'));
        },
      );

      test('isAuthenticated reflects the current sign-in status', () async {
        // Initially not authenticated
        expect(
          fakeWrapper.isAuthenticated,
          isFalse,
          reason: 'Should not be authenticated initially',
        );

        await fakeWrapper.signInWithPassword(
          email: 'user@example.com',
          password: 'password',
        );
        expect(
          fakeWrapper.isAuthenticated,
          isTrue,
          reason: 'Should be authenticated after sign-in',
        );

        await fakeWrapper.signOut();
        expect(
          fakeWrapper.isAuthenticated,
          isFalse,
          reason: 'Should not be authenticated after sign-out',
        );
      });

      test('onAuthStateChange emits events for sign-in and sign-out', () async {
        final authStateStream = fakeWrapper.onAuthStateChange;
        expectLater(
          authStateStream,
          emitsInOrder([
            predicate<supabase.AuthState>((state) {
              return state.event == supabase.AuthChangeEvent.signedIn &&
                  state.session!.user.email == 'user@example.com';
            }),
            predicate<supabase.AuthState>((state) {
              return state.event == supabase.AuthChangeEvent.signedOut &&
                  state.session == null;
            }),
          ]),
        );
        await fakeWrapper.signInWithPassword(
          email: 'user@example.com',
          password: 'password',
        );

        await fakeWrapper.signOut();
      });

      test('dispose closes the authStateController', () async {
        // Listen to the stream before disposing
        final subscription = fakeWrapper.onAuthStateChange.listen(
          (_) {},
          onError: (_) {},
        );

        fakeWrapper.dispose();

        // Attempting to add an event to a closed controller should throw a StateError
        expect(
          () => fakeWrapper.setAuthStreamError('This should fail'),
          throwsA(isA<StateError>()),
          reason:
              'Simulating auth stream error after dispose should throw StateError because the controller is closed.',
        );
        await subscription.cancel();
      });

      test(
        'setAuthStreamError emits an error on onAuthStateChange stream',
        () async {
          final expectedErrorMessage = 'Simulated auth stream error!';

          // Expect an error to be emitted
          expectLater(
            fakeWrapper.onAuthStateChange,
            emitsError(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains(expectedErrorMessage),
              ),
            ),
          );

          fakeWrapper.setAuthStreamError(expectedErrorMessage);
        },
      );

      test(
        'emitAuthStateError (alias) emits an error on onAuthStateChange stream',
        () async {
          final expectedErrorMessage = 'Alias simulated auth stream error!';

          // Expect an error to be emitted
          expectLater(
            fakeWrapper.onAuthStateChange,
            emitsError(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains(expectedErrorMessage),
              ),
            ),
          );

          fakeWrapper.emitAuthStateError(expectedErrorMessage);
        },
      );
    });

    group('FakeSupabaseWrapper Database Operations', () {
      group('selectSingle', () {
        test('returns data when a matching record exists', () async {
          fakeWrapper.addTableData('users', [
            {'id': '1', 'email': 'test@example.com', 'name': 'Test User'},
          ]);

          final result = await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'email',
            filterValue: 'test@example.com',
          );

          expect(result, isNotNull);
          expect(result!['id'], equals('1'));
          expect(result['email'], equals('test@example.com'));
          expect(result['name'], equals('Test User'));
        });

        test('returns null when no matching record exists', () async {
          final result = await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'email',
            filterValue: 'notfound@example.com',
          );
          expect(result, isNull);
        });

        test(
          'fails a table watch with the configured error when it is listened to',
          () async {
            fakeWrapper.shouldThrowOnWatch = true;
            fakeWrapper.watchExceptionType = SupabaseExceptionType.format;
            fakeWrapper.watchErrorMessage = 'Cannot watch';

            await expectLater(
              fakeWrapper.watchTable(table: 'users', primaryKey: ['id']),
              emitsError(
                isA<FormatException>().having(
                  (e) => e.message,
                  'message',
                  'Cannot watch',
                ),
              ),
            );
            await expectLater(
              fakeWrapper.watchTableFiltered(
                table: 'users',
                primaryKey: ['id'],
                filterColumn: 'id',
                filterValue: '1',
              ),
              emitsError(isA<FormatException>()),
            );
          },
        );

        test('stops failing table watches once reset', () async {
          fakeWrapper.shouldThrowOnWatch = true;
          fakeWrapper.watchExceptionType = SupabaseExceptionType.format;
          fakeWrapper.watchErrorMessage = 'Cannot watch';
          fakeWrapper.reset();

          expect(fakeWrapper.watchExceptionType, isNull);
          expect(fakeWrapper.watchErrorMessage, isNull);

          await expectLater(
            fakeWrapper.watchTable(table: 'users', primaryKey: ['id']),
            emits(isEmpty),
          );
        });

        test(
          'throws a FormatException when configured with the format type',
          () async {
            fakeWrapper.shouldThrowOnSelect = true;
            fakeWrapper.selectExceptionType = SupabaseExceptionType.format;
            fakeWrapper.selectErrorMessage = 'Unexpected character';

            expect(
              () async => await fakeWrapper.selectSingle(
                table: 'users',
                filterColumn: 'id',
                filterValue: '1',
              ),
              throwsA(
                isA<FormatException>().having(
                  (e) => e.message,
                  'message',
                  'Unexpected character',
                ),
              ),
            );
          },
        );

        test(
          'throws exception when configured to fail select operations',
          () async {
            fakeWrapper.shouldThrowOnSelect = true;
            fakeWrapper.selectErrorMessage = 'Database error';

            expect(
              () async => await fakeWrapper.selectSingle(
                table: 'users',
                filterColumn: 'id',
                filterValue: '1',
              ),
              throwsA(
                isA<ServerException>().having(
                  (e) => e.toString(),
                  'message',
                  contains('Database error'),
                ),
              ),
            );
          },
        );

        test('returns null when configured to return null on select', () async {
          fakeWrapper.shouldReturnNullOnSelect = true;

          final result = await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'id',
            filterValue: '1',
          );
          expect(result, isNull);
        });
        test(
          'selectProfessionalRoles returns roles list of professional roles',
          () async {
            fakeWrapper.addTableData('professional_roles', [
              {'id': '1', 'name': 'Test Role'},
            ]);

            final result = await fakeWrapper.selectAllProfessionalRoles();
            expect(result, isNotNull);
            expect(result.length, equals(1));
            expect(result[0]['id'], equals('1'));
            expect(result[0]['name'], equals('Test Role'));
          },
        );
        test(
          'selectProfessionalRoles throws exception when configured to fail',
          () async {
            fakeWrapper.shouldThrowOnSelect = true;
            fakeWrapper.authErrorCode = SupabaseAuthErrorCode.unknown;
            expect(
              () async => await fakeWrapper.selectAllProfessionalRoles(),
              throwsA(
                isA<ServerException>().having(
                  (e) => e.toString(),
                  'message',
                  contains('Select failed'),
                ),
              ),
            );
          },
        );
      });

      group('select', () {
        test('returns list of matching records', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'name': 'Item 1'},
            {'id': '2', 'project_id': 'p2', 'name': 'Item 2'},
            {'id': '3', 'project_id': 'p1', 'name': 'Item 3'},
          ]);

          final result = await fakeWrapper.select(
            table: 'items',
            filterColumn: 'project_id',
            filterValue: 'p1',
          );

          expect(result, isNotEmpty);
          expect(result, hasLength(2));
          expect(
            result,
            equals([
              {'id': '1', 'project_id': 'p1', 'name': 'Item 1'},
              {'id': '3', 'project_id': 'p1', 'name': 'Item 3'},
            ]),
          );
        });

        test('returns empty list when no records exist', () async {
          final result = await fakeWrapper.select(
            table: 'nonexistent',
            filterColumn: 'id',
            filterValue: '1',
          );

          expect(result, isEmpty);
        });

        test('records method call with all parameters', () async {
          fakeWrapper.addTableData('users', []);

          await fakeWrapper.select(
            table: 'users',
            columns: 'id,name,email',
            filterColumn: 'status',
            filterValue: 'active',
          );

          final calls = fakeWrapper.getMethodCallsFor('select');
          expect(calls, hasLength(1));
          final call = calls.first;
          expect(call['table'], equals('users'));
          expect(call['columns'], equals('id,name,email'));
          expect(call['filterColumn'], equals('status'));
          expect(call['filterValue'], equals('active'));
        });

        test('throws exception when configured to fail', () async {
          fakeWrapper.shouldThrowOnSelectMultiple = true;
          fakeWrapper.selectMultipleErrorMessage = 'Select multiple failed';

          expect(
            () async => await fakeWrapper.select(
              table: 'items',
              filterColumn: 'id',
              filterValue: '1',
            ),
            throwsA(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains('Select multiple failed'),
              ),
            ),
          );
        });

        test('returns empty list when configured to return null', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'name': 'Item 1'},
          ]);
          fakeWrapper.shouldReturnNullOnSelectMultiple = true;

          final result = await fakeWrapper.select(
            table: 'items',
            filterColumn: 'id',
            filterValue: '1',
          );

          expect(result, isEmpty);
        });

        test('uses columns parameter correctly', () async {
          fakeWrapper.addTableData('users', []);

          await fakeWrapper.select(
            table: 'users',
            columns: 'id,email',
            filterColumn: 'status',
            filterValue: 'active',
          );

          final calls = fakeWrapper.getMethodCallsFor('select');
          expect(calls.first['columns'], equals('id,email'));
        });

        test('defaults to all columns when columns not specified', () async {
          fakeWrapper.addTableData('users', []);

          await fakeWrapper.select(
            table: 'users',
            filterColumn: 'status',
            filterValue: 'active',
          );

          final calls = fakeWrapper.getMethodCallsFor('select');
          expect(calls.first['columns'], equals('*'));
        });
      });

      group('selectWhereIn', () {
        test('returns list of matching records for values in list', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'name': 'Item 1'},
            {'id': '2', 'project_id': 'p2', 'name': 'Item 2'},
            {'id': '3', 'project_id': 'p3', 'name': 'Item 3'},
          ]);

          final result = await fakeWrapper.selectWhereIn(
            table: 'items',
            filterColumn: 'project_id',
            filterValues: ['p1', 'p3'],
          );

          expect(result, hasLength(2));
          expect(result.map((row) => row['id']).toSet(), equals({'1', '3'}));
        });

        test('returns empty list when no values match', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'name': 'Item 1'},
          ]);

          final result = await fakeWrapper.selectWhereIn(
            table: 'items',
            filterColumn: 'project_id',
            filterValues: ['p2', 'p3'],
          );

          expect(result, isEmpty);
        });

        test('records method call with all parameters', () async {
          fakeWrapper.addTableData('items', []);

          await fakeWrapper.selectWhereIn(
            table: 'items',
            columns: 'id,name',
            filterColumn: 'project_id',
            filterValues: ['p1', 'p2'],
          );

          final calls = fakeWrapper.getMethodCallsFor('selectWhereIn');
          expect(calls, hasLength(1));
          final call = calls.first;
          expect(call['table'], equals('items'));
          expect(call['columns'], equals('id,name'));
          expect(call['filterColumn'], equals('project_id'));
          expect(call['filterValues'], equals(['p1', 'p2']));
        });

        test('throws exception when configured to fail', () async {
          fakeWrapper.shouldThrowOnSelectMultiple = true;
          fakeWrapper.selectMultipleErrorMessage = 'Select where in failed';

          await expectLater(
            fakeWrapper.selectWhereIn(
              table: 'items',
              filterColumn: 'project_id',
              filterValues: ['p1'],
            ),
            throwsA(isA<ServerException>()),
          );
        });
      });

      group('selectPaginated', () {
        test('returns filtered and paginated data', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'created_at': '2024-01-03'},
            {'id': '2', 'project_id': 'p1', 'created_at': '2024-01-01'},
            {'id': '3', 'project_id': 'p2', 'created_at': '2024-01-02'},
            {'id': '4', 'project_id': 'p1', 'created_at': '2024-01-02'},
          ]);

          final result = await fakeWrapper.selectPaginated(
            table: 'items',
            filterColumn: 'project_id',
            filterValue: 'p1',
            orderColumn: 'created_at',
            ascending: false,
            rangeFrom: 0,
            rangeTo: 1,
          );

          expect(result, hasLength(2));
          expect(result[0]['id'], equals('1'));
          expect(result[1]['id'], equals('4'));
        });

        test('returns ascending order when ascending is true', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'created_at': '2024-01-03'},
            {'id': '2', 'project_id': 'p1', 'created_at': '2024-01-01'},
            {'id': '3', 'project_id': 'p1', 'created_at': '2024-01-02'},
          ]);

          final result = await fakeWrapper.selectPaginated(
            table: 'items',
            filterColumn: 'project_id',
            filterValue: 'p1',
            orderColumn: 'created_at',
            ascending: true,
            rangeFrom: 0,
            rangeTo: 2,
          );

          expect(result, hasLength(3));
          expect(result[0]['id'], equals('2'));
          expect(result[1]['id'], equals('3'));
          expect(result[2]['id'], equals('1'));
        });

        test('returns empty list when range exceeds data', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'created_at': '2024-01-01'},
          ]);

          final result = await fakeWrapper.selectPaginated(
            table: 'items',
            filterColumn: 'project_id',
            filterValue: 'p1',
            orderColumn: 'created_at',
            rangeFrom: 5,
            rangeTo: 10,
          );

          expect(result, isEmpty);
        });

        test('records method call with all parameters', () async {
          fakeWrapper.addTableData('items', []);

          await fakeWrapper.selectPaginated(
            table: 'items',
            columns: 'id,name',
            filterColumn: 'project_id',
            filterValue: 'p1',
            orderColumn: 'created_at',
            ascending: false,
            rangeFrom: 0,
            rangeTo: 9,
          );

          final calls = fakeWrapper.getMethodCallsFor('selectPaginated');
          expect(calls, hasLength(1));
          final call = calls.first;
          expect(call['table'], equals('items'));
          expect(call['columns'], equals('id,name'));
          expect(call['filterColumn'], equals('project_id'));
          expect(call['filterValue'], equals('p1'));
          expect(call['orderColumn'], equals('created_at'));
          expect(call['ascending'], isFalse);
          expect(call['rangeFrom'], equals(0));
          expect(call['rangeTo'], equals(9));
        });

        test('throws exception when configured to fail', () async {
          fakeWrapper.shouldThrowOnSelectPaginated = true;
          fakeWrapper.selectPaginatedErrorMessage = 'Paginated failed';

          expect(
            () async => await fakeWrapper.selectPaginated(
              table: 'items',
              filterColumn: 'project_id',
              filterValue: 'p1',
              orderColumn: 'created_at',
              rangeFrom: 0,
              rangeTo: 9,
            ),
            throwsA(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains('Paginated failed'),
              ),
            ),
          );
        });
      });

      group('insert', () {
        test(
          'adds data to table and returns it with generated fields',
          () async {
            final insertData = {'email': 'new@example.com', 'name': 'New User'};

            final result = await fakeWrapper.insert(
              table: 'users',
              data: insertData,
            );

            expect(result['id'], isNotNull);
            expect(result['email'], equals('new@example.com'));
            expect(result['name'], equals('New User'));
            expect(result['created_at'], isNotNull);
            expect(result['updated_at'], isNotNull);
          },
        );

        test(
          'throws exception when configured to fail insert operations',
          () async {
            fakeWrapper.shouldThrowOnInsert = true;
            fakeWrapper.insertErrorMessage = 'Insert failed';

            expect(
              () async => await fakeWrapper.insert(
                table: 'users',
                data: {'email': 'test@example.com'},
              ),
              throwsA(
                isA<ServerException>().having(
                  (e) => e.toString(),
                  'message',
                  contains('Insert failed'),
                ),
              ),
            );
          },
        );

        test('generates sequential IDs for multiple inserts', () async {
          final result1 = await fakeWrapper.insert(
            table: 'users',
            data: {'email': 'user1@example.com'},
          );
          final result2 = await fakeWrapper.insert(
            table: 'users',
            data: {'email': 'user2@example.com'},
          );

          expect(result1['id'], equals('1'));
          expect(result2['id'], equals('2'));
        });
      });

      group('delete', () {
        test('removes record from table', () async {
          fakeWrapper.addTableData('users', [
            {'id': '1', 'email': 'test@example.com', 'name': 'Test User'},
            {'id': '2', 'email': 'other@example.com', 'name': 'Other User'},
          ]);

          await fakeWrapper.delete(
            table: 'users',
            filterColumn: 'id',
            filterValue: '1',
          );

          final deletedUser = await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'id',
            filterValue: '1',
          );
          expect(deletedUser, isNull);

          final remainingUser = await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'id',
            filterValue: '2',
          );
          expect(remainingUser, isNotNull);
          expect(remainingUser!['email'], equals('other@example.com'));
        });

        test(
          'throws exception when configured to fail delete operations',
          () async {
            fakeWrapper.shouldThrowOnDelete = true;
            fakeWrapper.deleteErrorMessage = 'Delete failed';

            expect(
              () async => await fakeWrapper.delete(
                table: 'users',
                filterColumn: 'id',
                filterValue: '1',
              ),
              throwsA(
                isA<ServerException>().having(
                  (e) => e.toString(),
                  'message',
                  contains('Delete failed'),
                ),
              ),
            );
          },
        );

        test('handles delayed operations', () async {
          fakeWrapper.addTableData('users', [
            {'id': '1', 'email': 'test@example.com', 'name': 'Test User'},
          ]);
          fakeWrapper.shouldDelayOperations = true;
          fakeWrapper.completer = Completer();

          final future = fakeWrapper.delete(
            table: 'users',
            filterColumn: 'id',
            filterValue: '1',
          );

          expect(fakeWrapper.getMethodCallsFor('delete'), isEmpty);

          fakeWrapper.completer!.complete();
          await future;

          expect(fakeWrapper.getMethodCallsFor('delete'), hasLength(1));
        });
      });

      group('deleteMatch', () {
        test('throws what deleteMatchErrorBuilder returns for the call', () async {
          fakeWrapper.deleteMatchErrorBuilder = (table, filters) =>
              StateError('$table ${filters['id']}');

          await expectLater(
            () => fakeWrapper.deleteMatch(table: 'items', filters: {'id': '1'}),
            throwsA(
              isA<StateError>().having(
                (error) => error.message,
                'message',
                'items 1',
              ),
            ),
          );
        });

        test('reset clears deleteMatchErrorBuilder', () async {
          fakeWrapper.deleteMatchErrorBuilder = (table, filters) =>
              StateError('failed');

          fakeWrapper.reset();

          await expectLater(
            fakeWrapper.deleteMatch(table: 'items', filters: {'id': '1'}),
            completes,
          );
        });

        test('removes rows matching all filter criteria', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'status': 'active'},
            {'id': '2', 'project_id': 'p1', 'status': 'archived'},
            {'id': '3', 'project_id': 'p2', 'status': 'active'},
          ]);

          await fakeWrapper.deleteMatch(
            table: 'items',
            filters: {'project_id': 'p1', 'status': 'active'},
          );

          final remaining = await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1'},
          );
          expect(remaining, hasLength(1));
          expect(remaining.single['id'], equals('2'));
        });

        test('throws exception independently of shouldThrowOnDelete', () async {
          fakeWrapper.shouldThrowOnDeleteMatch = true;
          fakeWrapper.deleteMatchErrorMessage = 'Delete match failed';

          await expectLater(
            () async =>
                fakeWrapper.deleteMatch(table: 'items', filters: {'id': '1'}),
            throwsA(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains('Delete match failed'),
              ),
            ),
          );
        });

        test('shouldThrowOnDelete does not affect deleteMatch', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1'},
          ]);
          fakeWrapper.shouldThrowOnDelete = true;

          await fakeWrapper.deleteMatch(
            table: 'items',
            filters: {'project_id': 'p1'},
          );

          final result = await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1'},
          );
          expect(
            result,
            isEmpty,
            reason: 'deleteMatch must not be affected by shouldThrowOnDelete',
          );
        });

        test('records call before delay completes', () async {
          fakeWrapper.shouldDelayOperations = true;
          fakeWrapper.completer = Completer();

          final future = fakeWrapper.deleteMatch(
            table: 'items',
            filters: {'id': '1'},
          );

          expect(
            fakeWrapper.getMethodCallsFor('deleteMatch'),
            hasLength(1),
            reason: 'Call must be recorded before the delay resolves',
          );

          fakeWrapper.completer!.complete();
          await future;
        });
      });

      group('update', () {
        test('modifies existing record and returns updated data', () async {
          final initialTime = '2023-01-01T00:00:00Z';
          fakeWrapper.addTableData('users', [
            {
              'id': '1',
              'email': 'test@example.com',
              'name': 'Old Name',
              'created_at': initialTime,
              'updated_at': initialTime,
            },
          ]);

          final result = await fakeWrapper.update(
            table: 'users',
            data: {'name': 'New Name'},
            filterColumn: 'id',
            filterValue: '1',
          );

          expect(result['id'], equals('1'));
          expect(result['email'], equals('test@example.com'));
          expect(result['name'], equals('New Name'));
          expect(
            result['updated_at'],
            isNot(equals(initialTime)),
            reason: 'updated_at should change after update',
          );
        });

        test(
          'throws exception when trying to update a non-existent record',
          () async {
            // No data in the table initially
            expect(
              () async => await fakeWrapper.update(
                table: 'users',
                data: {'name': 'New Name'},
                filterColumn: 'id',
                filterValue: 'nonexistent',
              ),
              throwsA(
                isA<ServerException>().having(
                  (e) => e.toString(),
                  'message',
                  contains('Record not found'),
                ),
              ),
            );
          },
        );

        test(
          'throws exception when configured to fail update operations',
          () async {
            fakeWrapper.shouldThrowOnUpdate = true;
            fakeWrapper.updateErrorMessage = 'Update failed';

            // Ensure a record exists to attempt to update
            fakeWrapper.addTableData('users', [
              {'id': '1', 'email': 'test@example.com', 'name': 'Old Name'},
            ]);

            expect(
              () async => await fakeWrapper.update(
                table: 'users',
                data: {'name': 'New Name'},
                filterColumn: 'id',
                filterValue: '1',
              ),
              throwsA(
                isA<ServerException>().having(
                  (e) => e.toString(),
                  'message',
                  contains('Update failed'),
                ),
              ),
            );
          },
        );
      });

      group('selectMatch', () {
        test('returns rows matching all filter criteria', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'status': 'active'},
            {'id': '2', 'project_id': 'p1', 'status': 'archived'},
            {'id': '3', 'project_id': 'p2', 'status': 'active'},
          ]);

          final result = await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1', 'status': 'active'},
          );

          expect(result, hasLength(1));
          expect(result.single['id'], equals('1'));
        });

        test('returns empty list when no rows match all filters', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'status': 'archived'},
          ]);

          final result = await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1', 'status': 'active'},
          );

          expect(result, isEmpty);
        });

        test('returns empty list when table does not exist', () async {
          final result = await fakeWrapper.selectMatch(
            table: 'nonexistent',
            filters: {'id': '1'},
          );

          expect(result, isEmpty);
        });

        test('records method call with all parameters', () async {
          fakeWrapper.addTableData('items', []);

          await fakeWrapper.selectMatch(
            table: 'items',
            columns: 'id,status',
            filters: {'project_id': 'p1', 'status': 'active'},
            limit: 3,
          );

          final calls = fakeWrapper.getMethodCallsFor('selectMatch');
          expect(calls, hasLength(1));
          final call = calls.first;
          expect(call['table'], equals('items'));
          expect(call['columns'], equals('id,status'));
          expect(
            call['filters'],
            equals({'project_id': 'p1', 'status': 'active'}),
          );
          expect(call['limit'], equals(3));
        });

        test(
          'omits orderBy key from recorded call when orderBy is null',
          () async {
            fakeWrapper.addTableData('items', []);

            await fakeWrapper.selectMatch(
              table: 'items',
              filters: {'project_id': 'p1'},
            );

            final call = fakeWrapper.getMethodCallsFor('selectMatch').first;
            expect(
              call.containsKey('orderBy'),
              isFalse,
              reason:
                  'orderBy must not appear in the recorded call when omitted',
            );
          },
        );

        test('omits limit key from recorded call when limit is null', () async {
          fakeWrapper.addTableData('items', []);

          await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1'},
          );

          final call = fakeWrapper.getMethodCallsFor('selectMatch').first;
          expect(
            call.containsKey('limit'),
            isFalse,
            reason: 'limit must not appear in the recorded call when omitted',
          );
        });

        test('records retry as true by default', () async {
          fakeWrapper.addTableData('items', []);

          await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1'},
          );

          final call = fakeWrapper.getMethodCallsFor('selectMatch').first;
          expect(call['retry'], isTrue);
        });

        test('records retry as false when passed', () async {
          fakeWrapper.addTableData('items', []);

          await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1'},
            retry: false,
          );

          final call = fakeWrapper.getMethodCallsFor('selectMatch').first;
          expect(call['retry'], isFalse);
        });

        test('truncates matching rows to limit after ordering', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1', 'rank': 3},
            {'id': '2', 'project_id': 'p1', 'rank': 1},
            {'id': '3', 'project_id': 'p1', 'rank': 2},
            {'id': '4', 'project_id': 'p2', 'rank': 0},
          ]);

          final result = await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1'},
            orderBy: 'rank',
            limit: 2,
          );

          expect(result, hasLength(2));
          expect(
            result.map((row) => row['id']),
            equals(['2', '3']),
            reason: 'Limit must apply to the ordered rows, not insertion order',
          );
        });

        test('returns all matching rows when limit is null', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1'},
            {'id': '2', 'project_id': 'p1'},
            {'id': '3', 'project_id': 'p1'},
          ]);

          final result = await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1'},
          );

          expect(result, hasLength(3));
        });

        test('records call before delay completes', () async {
          fakeWrapper.addTableData('items', []);
          fakeWrapper.shouldDelayOperations = true;
          fakeWrapper.completer = Completer();

          final future = fakeWrapper.selectMatch(
            table: 'items',
            filters: {'id': '1'},
          );

          expect(
            fakeWrapper.getMethodCallsFor('selectMatch'),
            hasLength(1),
            reason: 'Call must be recorded before the delay resolves',
          );

          fakeWrapper.completer!.complete();
          await future;
        });

        test('waits for selectMatchGate and delays no other call', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1'},
          ]);
          final gate = Completer<void>();
          fakeWrapper.selectMatchGate = gate;

          var answered = false;
          final lookup = fakeWrapper
              .selectMatch(table: 'items', filters: {'id': '1'})
              .then((rows) {
                answered = true;
                return rows;
              });
          await fakeWrapper.upsert(
            table: 'items',
            data: {'id': '2'},
            onConflict: 'id',
          );

          expect(answered, isFalse);

          gate.complete();

          expect(await lookup, [
            {'id': '1'},
          ]);
        });

        test('throws exception when configured to fail', () async {
          fakeWrapper.shouldThrowOnSelectMatch = true;
          fakeWrapper.selectMatchErrorMessage = 'Select match failed';

          await expectLater(
            () async =>
                fakeWrapper.selectMatch(table: 'items', filters: {'id': '1'}),
            throwsA(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains('Select match failed'),
              ),
            ),
          );
        });

        test(
          'returns empty list when shouldReturnEmptyOnSelectMatch is true',
          () async {
            fakeWrapper.addTableData('items', [
              {'id': '1', 'project_id': 'p1'},
            ]);
            fakeWrapper.shouldReturnEmptyOnSelectMatch = true;

            final result = await fakeWrapper.selectMatch(
              table: 'items',
              filters: {'project_id': 'p1'},
            );

            expect(result, isEmpty);
          },
        );

        test('shouldThrowOnSelectMultiple does not affect selectMatch', () async {
          fakeWrapper.addTableData('items', [
            {'id': '1', 'project_id': 'p1'},
          ]);
          fakeWrapper.shouldThrowOnSelectMultiple = true;

          final result = await fakeWrapper.selectMatch(
            table: 'items',
            filters: {'project_id': 'p1'},
          );

          expect(
            result,
            hasLength(1),
            reason:
                'selectMatch must not be affected by shouldThrowOnSelectMultiple',
          );
        });

        test('defaults to all columns when columns not specified', () async {
          fakeWrapper.addTableData('items', []);

          await fakeWrapper.selectMatch(table: 'items', filters: {'id': '1'});

          final call = fakeWrapper.getMethodCallsFor('selectMatch').first;
          expect(call['columns'], equals('*'));
        });
      });

      group('upsert', () {
        test('inserts a new record when no conflict exists', () async {
          await fakeWrapper.upsert(
            table: 'profiles',
            data: {'user_id': 'u1', 'bio': 'Hello'},
            onConflict: 'user_id',
          );

          final result = await fakeWrapper.selectSingle(
            table: 'profiles',
            filterColumn: 'user_id',
            filterValue: 'u1',
          );

          expect(result, isNotNull);
          expect(result!['bio'], equals('Hello'));
          expect(result['created_at'], isNotNull);
          expect(result['updated_at'], isNotNull);
        });

        test('keeps the id the caller gives a new record', () async {
          await fakeWrapper.upsert(
            table: 'profiles',
            data: {'id': 'chosen-id', 'user_id': 'u1'},
            onConflict: 'id',
          );

          final result = await fakeWrapper.selectSingle(
            table: 'profiles',
            filterColumn: 'user_id',
            filterValue: 'u1',
          );

          expect(result!['id'], equals('chosen-id'));
        });

        test('gives a new record an id when the caller gives none', () async {
          await fakeWrapper.upsert(
            table: 'profiles',
            data: {'user_id': 'u2'},
            onConflict: 'user_id',
          );

          final result = await fakeWrapper.selectSingle(
            table: 'profiles',
            filterColumn: 'user_id',
            filterValue: 'u2',
          );

          expect(result!['id'], isNotNull);
        });

        test('updates an existing record when a conflict is found', () async {
          fakeWrapper.addTableData('profiles', [
            {
              'id': '1',
              'user_id': 'u1',
              'bio': 'Old bio',
              'created_at': '2024-01-01T00:00:00Z',
              'updated_at': '2024-01-01T00:00:00Z',
            },
          ]);

          await fakeWrapper.upsert(
            table: 'profiles',
            data: {'user_id': 'u1', 'bio': 'New bio'},
            onConflict: 'user_id',
          );

          final result = await fakeWrapper.selectSingle(
            table: 'profiles',
            filterColumn: 'user_id',
            filterValue: 'u1',
          );

          expect(result!['bio'], equals('New bio'));
        });

        test(
          'preserves created_at on update and only sets it on insert',
          () async {
            const originalCreatedAt = '2024-01-01T00:00:00Z';
            fakeWrapper.addTableData('profiles', [
              {
                'id': '1',
                'user_id': 'u1',
                'bio': 'Old bio',
                'created_at': originalCreatedAt,
                'updated_at': originalCreatedAt,
              },
            ]);

            await fakeWrapper.upsert(
              table: 'profiles',
              data: {'user_id': 'u1', 'bio': 'Updated bio'},
              onConflict: 'user_id',
            );

            final result = await fakeWrapper.selectSingle(
              table: 'profiles',
              filterColumn: 'user_id',
              filterValue: 'u1',
            );

            expect(
              result!['created_at'],
              equals(originalCreatedAt),
              reason: 'created_at must not change on upsert update path',
            );
            expect(
              result['updated_at'],
              isNot(equals(originalCreatedAt)),
              reason: 'updated_at must be refreshed on upsert update path',
            );
          },
        );

        test('does not mutate other rows when upserting on conflict', () async {
          fakeWrapper.addTableData('profiles', [
            {
              'id': '1',
              'user_id': 'u1',
              'bio': 'User 1',
              'created_at': '2024-01-01T00:00:00Z',
            },
            {
              'id': '2',
              'user_id': 'u2',
              'bio': 'User 2',
              'created_at': '2024-01-01T00:00:00Z',
            },
          ]);

          await fakeWrapper.upsert(
            table: 'profiles',
            data: {'user_id': 'u1', 'bio': 'Updated User 1'},
            onConflict: 'user_id',
          );

          final untouched = await fakeWrapper.selectSingle(
            table: 'profiles',
            filterColumn: 'user_id',
            filterValue: 'u2',
          );
          expect(untouched!['bio'], equals('User 2'));
        });

        test('records method call with all parameters', () async {
          await fakeWrapper.upsert(
            table: 'profiles',
            data: {'user_id': 'u1', 'bio': 'Hello'},
            onConflict: 'user_id',
          );

          final calls = fakeWrapper.getMethodCallsFor('upsert');
          expect(calls, hasLength(1));
          final call = calls.first;
          expect(call['table'], equals('profiles'));
          expect(call['data'], equals({'user_id': 'u1', 'bio': 'Hello'}));
          expect(call['onConflict'], equals('user_id'));
        });

        test('records call before delay completes', () async {
          fakeWrapper.shouldDelayOperations = true;
          fakeWrapper.completer = Completer();

          final future = fakeWrapper.upsert(
            table: 'profiles',
            data: {'user_id': 'u1'},
            onConflict: 'user_id',
          );

          expect(
            fakeWrapper.getMethodCallsFor('upsert'),
            hasLength(1),
            reason: 'Call must be recorded before the delay resolves',
          );

          fakeWrapper.completer!.complete();
          await future;
        });

        test('emits updated table data to stream after upsert', () async {
          final stream = fakeWrapper.watchTable(
            table: 'profiles',
            primaryKey: ['user_id'],
          );

          await fakeWrapper.upsert(
            table: 'profiles',
            data: {'user_id': 'u1', 'bio': 'Hello'},
            onConflict: 'user_id',
          );

          await expectLater(
            stream,
            emitsThrough(contains(containsPair('bio', 'Hello'))),
          );
        });

        test('throws exception when configured to fail', () async {
          fakeWrapper.shouldThrowOnUpsert = true;
          fakeWrapper.upsertErrorMessage = 'Upsert failed';

          await expectLater(
            () async => fakeWrapper.upsert(
              table: 'profiles',
              data: {'user_id': 'u1'},
              onConflict: 'user_id',
            ),
            throwsA(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains('Upsert failed'),
              ),
            ),
          );
        });

        test('throws PostgrestException with 42501 on RLS denial', () async {
          fakeWrapper.shouldThrowOnUpsert = true;
          fakeWrapper.upsertExceptionType = SupabaseExceptionType.postgrest;
          fakeWrapper.postgrestErrorCode = PostgresErrorCode.rlsViolation;
          fakeWrapper.upsertErrorMessage =
              'permission denied for table projects';

          await expectLater(
            () async => fakeWrapper.upsert(
              table: 'projects',
              data: {'id': 'p1'},
              onConflict: 'id',
            ),
            throwsA(
              isA<supabase.PostgrestException>()
                  .having((e) => e.code, 'code', '42501')
                  .having(
                    (e) => e.message,
                    'message',
                    'permission denied for table projects',
                  ),
            ),
          );
        });

        test('supports compound conflict columns', () async {
          fakeWrapper.addTableData('memberships', [
            {
              'id': '1',
              'project_id': 'p1',
              'user_id': 'u1',
              'role': 'viewer',
              'created_at': '2024-01-01T00:00:00Z',
            },
          ]);

          await fakeWrapper.upsert(
            table: 'memberships',
            data: {'project_id': 'p1', 'user_id': 'u1', 'role': 'editor'},
            onConflict: 'project_id, user_id',
          );

          final rows = await fakeWrapper.select(
            table: 'memberships',
            filterColumn: 'project_id',
            filterValue: 'p1',
          );

          expect(
            rows,
            hasLength(1),
            reason: 'Compound conflict should update, not insert a duplicate',
          );
          expect(rows.single['role'], equals('editor'));
        });
      });

      group('rpc', () {
        test('returns configured response for successful RPC call', () async {
          fakeWrapper.setRpcResponse('check_email_exists', true);

          final result = await fakeWrapper.rpc<bool>(
            'check_email_exists',
            params: {'email_input': 'test@example.com'},
          );

          expect(result, isTrue);
          expect(fakeWrapper.getMethodCallsFor('rpc'), hasLength(1));
          final rpcCall = fakeWrapper.getMethodCallsFor('rpc').first;
          expect(rpcCall['functionName'], equals('check_email_exists'));
          expect(
            rpcCall['params'],
            equals({'email_input': 'test@example.com'}),
          );
        });

        test('returns false for configured false response', () async {
          fakeWrapper.setRpcResponse('check_email_exists', false);

          final result = await fakeWrapper.rpc<bool>(
            'check_email_exists',
            params: {'email_input': 'unknown@example.com'},
          );

          expect(result, isFalse);
        });

        test('supports different return types (int)', () async {
          fakeWrapper.setRpcResponse('get_user_count', 42);

          final result = await fakeWrapper.rpc<int>('get_user_count');

          expect(result, equals(42));
        });

        test('supports different return types (String)', () async {
          fakeWrapper.setRpcResponse('get_user_role', 'admin');

          final result = await fakeWrapper.rpc<String>(
            'get_user_role',
            params: {'user_id': '123'},
          );

          expect(result, equals('admin'));
        });

        test('supports different return types (Map)', () async {
          final expectedData = {'id': '1', 'name': 'Test User'};
          fakeWrapper.setRpcResponse('get_user_data', expectedData);

          final result = await fakeWrapper.rpc<Map<String, dynamic>>(
            'get_user_data',
            params: {'user_id': '1'},
          );

          expect(result, equals(expectedData));
        });

        test('throws exception when configured to fail', () async {
          fakeWrapper.shouldThrowOnRpc = true;
          fakeWrapper.rpcErrorMessage = 'RPC call failed';

          expect(
            () async => await fakeWrapper.rpc<bool>(
              'check_email_exists',
              params: {'email_input': 'test@example.com'},
            ),
            throwsA(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains('RPC call failed'),
              ),
            ),
          );
        });

        test('throws ServerException when no response is configured', () async {
          expect(
            () async => await fakeWrapper.rpc<bool>(
              'unconfigured_function',
              params: {'param': 'value'},
            ),
            throwsA(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains('No RPC response configured for function'),
              ),
            ),
          );
        });

        test('throws PostgrestException when configured', () async {
          fakeWrapper.shouldThrowOnRpc = true;
          fakeWrapper.rpcErrorMessage = 'Permission denied';
          fakeWrapper.rpcExceptionType = SupabaseExceptionType.postgrest;
          fakeWrapper.postgrestErrorCode = PostgresErrorCode.unknownError;

          expect(
            () async => await fakeWrapper.rpc<bool>(
              'check_email_exists',
              params: {'email_input': 'test@example.com'},
            ),
            throwsA(
              isA<supabase.PostgrestException>().having(
                (e) => e.message,
                'message',
                contains('Permission denied'),
              ),
            ),
          );
        });

        test('records method calls correctly', () async {
          fakeWrapper.setRpcResponse('function1', 'result1');
          fakeWrapper.setRpcResponse('function2', 'result2');

          await fakeWrapper.rpc<String>(
            'function1',
            params: {'param1': 'value1'},
          );
          await fakeWrapper.rpc<String>(
            'function2',
            params: {'param2': 'value2'},
          );

          final rpcCalls = fakeWrapper.getMethodCallsFor('rpc');
          expect(rpcCalls, hasLength(2));
          expect(rpcCalls[0]['functionName'], equals('function1'));
          expect(rpcCalls[0]['params'], equals({'param1': 'value1'}));
          expect(rpcCalls[1]['functionName'], equals('function2'));
          expect(rpcCalls[1]['params'], equals({'param2': 'value2'}));
        });

        test('clearRpcResponses removes all configured responses', () async {
          fakeWrapper.setRpcResponse('function1', true);
          fakeWrapper.setRpcResponse('function2', false);

          final result1 = await fakeWrapper.rpc<bool>('function1');
          expect(result1, isTrue);

          fakeWrapper.clearRpcResponses();

          expect(
            () async => await fakeWrapper.rpc<bool>('function1'),
            throwsA(isA<ServerException>()),
          );
          expect(
            () async => await fakeWrapper.rpc<bool>('function2'),
            throwsA(isA<ServerException>()),
          );
        });

        test('handles delayed operations', () async {
          fakeWrapper.setRpcResponse('delayed_function', true);
          fakeWrapper.shouldDelayOperations = true;
          fakeWrapper.completer = Completer();

          final future = fakeWrapper.rpc<bool>(
            'delayed_function',
            params: {'test': 'value'},
          );

          // Method call should not be recorded yet
          expect(fakeWrapper.getMethodCallsFor('rpc'), isEmpty);

          // Complete the delayed operation
          fakeWrapper.completer!.complete();
          final result = await future;

          expect(result, isTrue);
          expect(fakeWrapper.getMethodCallsFor('rpc'), hasLength(1));
        });

        test('supports RPC calls without parameters', () async {
          fakeWrapper.setRpcResponse('get_server_time', '2023-01-01T00:00:00Z');

          final result = await fakeWrapper.rpc<String>('get_server_time');

          expect(result, equals('2023-01-01T00:00:00Z'));
          final rpcCall = fakeWrapper.getMethodCallsFor('rpc').first;
          expect(rpcCall['params'], isNull);
        });

        test('allows multiple calls to same function', () async {
          fakeWrapper.setRpcResponse('check_email_exists', true);

          final result1 = await fakeWrapper.rpc<bool>(
            'check_email_exists',
            params: {'email_input': 'user1@example.com'},
          );
          final result2 = await fakeWrapper.rpc<bool>(
            'check_email_exists',
            params: {'email_input': 'user2@example.com'},
          );

          expect(result1, isTrue);
          expect(result2, isTrue);
          expect(fakeWrapper.getMethodCallsFor('rpc'), hasLength(2));
        });
      });
    });
    group('FakeSupabaseWrapper Fake Implementations', () {
      group('FakeUser Implementation', () {
        test(
          'constructor sets id, email, and createdAt correctly, with empty/null metadata by default',
          () {
            final user = FakeUser(
              id: 'test-id',
              email: 'test@example.com',
              createdAt: '2023-01-01T00:00:00Z',
            );

            expect(user.id, equals('test-id'));
            expect(user.email, equals('test@example.com'));
            expect(user.createdAt, equals('2023-01-01T00:00:00Z'));
            expect(
              user.appMetadata,
              isEmpty,
              reason: 'Default appMetadata should be empty',
            );
            expect(
              user.userMetadata,
              isNull,
              reason: 'Default userMetadata should be null',
            );
          },
        );

        test(
          'constructor correctly assigns provided appMetadata and userMetadata',
          () {
            final user = FakeUser(
              id: 'test-id',
              email: 'test@example.com',
              createdAt: '2023-01-01T00:00:00Z',
              appMetadata: {'role': 'admin'},
              userMetadata: {'name': 'Test User'},
            );

            expect(user.appMetadata['role'], equals('admin'));
            expect(user.userMetadata!['name'], equals('Test User'));
          },
        );
      });

      group('FakeAuthResponse Implementation', () {
        test('constructor correctly assigns user and session', () {
          final user = FakeUser(
            id: 'test-id',
            email: 'test@example.com',
            createdAt: 'now',
          );
          final session = FakeSession(user: user);

          final response = FakeAuthResponse(user: user, session: session);

          expect(response.user, same(user));
          expect(response.session, same(session));
        });

        test('constructor handles null user and session', () {
          final response = FakeAuthResponse(user: null, session: null);

          expect(response.user, isNull);
          expect(response.session, isNull);
        });
      });

      group('FakeSession Implementation', () {
        test('constructor assigns user and provided tokens correctly', () {
          final user = FakeUser(
            id: 'test-id',
            email: 'test@example.com',
            createdAt: 'now',
          );

          final session = FakeSession(
            user: user,
            accessToken: 'custom-access-token',
            refreshToken: 'custom-refresh-token',
          );

          expect(session.user, same(user));
          expect(session.accessToken, equals('custom-access-token'));
          expect(session.refreshToken, equals('custom-refresh-token'));
        });

        test(
          'constructor uses default tokens if specific ones are not provided',
          () {
            final user = FakeUser(
              id: 'test-id',
              email: 'test@example.com',
              createdAt: 'now',
            );
            final session = FakeSession(user: user);

            expect(session.user, same(user));
            expect(
              session.accessToken,
              equals('fake-access-token'),
              reason: 'Should use default access token',
            );
            expect(
              session.refreshToken,
              equals('fake-refresh-token'),
              reason: 'Should use default refresh token',
            );
          },
        );
      });
    });

    group('FakeSupabaseWrapper Test Utilities', () {
      test(
        'addTableData adds records and clearTableData removes them for a specific table',
        () async {
          fakeWrapper.addTableData('users', [
            {'id': '1', 'name': 'User 1'},
            {'id': '2', 'name': 'User 2'},
          ]);

          // Note: We can't directly access table data, so we test through selectSingle.
          var user1 = await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'id',
            filterValue: '1',
          );
          expect(
            user1,
            isNotNull,
            reason: 'User 1 should be found after addTableData',
          );
          expect(user1!['name'], equals('User 1'));

          fakeWrapper.clearTableData('users');

          user1 = await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'id',
            filterValue: '1',
          );
          expect(
            user1,
            isNull,
            reason: 'User 1 should be null after clearTableData',
          );
        },
      );

      test(
        'clearAllData removes data from all tables and resets auth state',
        () async {
          fakeWrapper.addTableData('users', [
            {'id': '1', 'name': 'User 1'},
          ]);
          fakeWrapper.addTableData('posts', [
            {'id': 'p1', 'title': 'Post 1'},
          ]);
          await fakeWrapper.signInWithPassword(
            email: 'test@example.com',
            password: 'password',
          );

          fakeWrapper.clearAllData();

          expect(
            fakeWrapper.currentUser,
            isNull,
            reason: 'Current user should be null after clearAllData',
          );
          expect(
            fakeWrapper.isAuthenticated,
            isFalse,
            reason: 'Should not be authenticated after clearAllData',
          );

          final userResult = await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'id',
            filterValue: '1',
          );
          expect(userResult, isNull, reason: 'User data should be cleared');

          final postResult = await fakeWrapper.selectSingle(
            table: 'posts',
            filterColumn: 'id',
            filterValue: 'p1',
          );
          expect(postResult, isNull, reason: 'Post data should be cleared');
        },
      );
    });

    group('FakeSupabaseWrapper: Verifying Method Call Recording', () {
      test(
        'getMethodCalls returns empty list initially and all calls after operations',
        () async {
          expect(
            fakeWrapper.getMethodCalls(),
            isEmpty,
            reason: 'Initially, method calls should be empty.',
          );

          await fakeWrapper.signInWithPassword(
            email: 'test@example.com',
            password: 'password',
          );
          await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'id',
            filterValue: 'any',
          );
          fakeWrapper.signOut();

          final calls = fakeWrapper.getMethodCalls();
          expect(calls, hasLength(3));
          expect(calls[0]['method'], equals('signInWithPassword'));
          expect(calls[1]['method'], equals('selectSingle'));
          expect(calls[2]['method'], equals('signOut'));
        },
      );

      test(
        'getLastMethodCall returns null initially and the last call after operations',
        () async {
          expect(fakeWrapper.getLastMethodCall(), isNull);

          await fakeWrapper.signInWithPassword(
            email: 'test@example.com',
            password: 'password',
          );
          var lastCall = fakeWrapper.getLastMethodCall();
          expect(lastCall, isNotNull);
          expect(lastCall!['method'], equals('signInWithPassword'));
          expect(lastCall['email'], equals('test@example.com'));

          await fakeWrapper.selectSingle(
            table: 'items',
            filterColumn: 'id',
            filterValue: '1',
          );
          lastCall = fakeWrapper.getLastMethodCall();
          expect(lastCall, isNotNull);
          expect(lastCall!['method'], equals('selectSingle'));
          expect(lastCall['table'], equals('items'));

          fakeWrapper.signOut();
          lastCall = fakeWrapper.getLastMethodCall();
          expect(lastCall, isNotNull);
          expect(lastCall!['method'], equals('signOut'));
          expect(lastCall['params'], isNull);
        },
      );

      test(
        'getMethodCallsFor returns empty list for uncalled methods and specific calls otherwise',
        () async {
          expect(
            fakeWrapper.getMethodCallsFor('signInWithPassword'),
            isEmpty,
            reason: 'Initially, calls for signInWithPassword should be empty.',
          );
          fakeWrapper.addTableData('users', [
            {'id': '1', 'name': 'User 1'},
          ]);
          await fakeWrapper.signInWithPassword(
            email: 'user1@example.com',
            password: 'password',
          );
          await fakeWrapper.selectSingle(
            table: 'users',
            filterColumn: 'id',
            filterValue: 'any',
          );
          await fakeWrapper.signInWithPassword(
            email: 'user2@example.com',
            password: 'password',
          );
          await fakeWrapper.update(
            table: 'users',
            data: {'name': 'New Name'},
            filterColumn: 'id',
            filterValue: '1',
          );
          await fakeWrapper.signInWithPassword(
            email: 'user3@example.com',
            password: 'password',
          );

          final signInCalls = fakeWrapper.getMethodCallsFor(
            'signInWithPassword',
          );
          expect(
            signInCalls,
            hasLength(3),
            reason: 'Should have 3 signInWithPassword calls.',
          );
          expect(signInCalls[0]['email'], equals('user1@example.com'));
          expect(signInCalls[1]['email'], equals('user2@example.com'));
          expect(signInCalls[2]['email'], equals('user3@example.com'));

          final selectCalls = fakeWrapper.getMethodCallsFor('selectSingle');
          expect(
            selectCalls,
            hasLength(1),
            reason: "Should have 1 'selectSingle' call.",
          );
          expect(selectCalls[0]['table'], equals('users'));

          final updateCalls = fakeWrapper.getMethodCallsFor('update');
          expect(
            updateCalls,
            hasLength(1),
            reason: "Should have 1 'update' call.",
          );
          expect(updateCalls[0]['filterValue'], equals('1'));

          expect(
            fakeWrapper.getMethodCallsFor('nonExistentMethod'),
            isEmpty,
            reason: 'Calls for a non-existent method should be empty.',
          );
        },
      );
      test('clearMethodCalls clears the method calls', () async {
        await fakeWrapper.signInWithPassword(
          email: 'test@example.com',
          password: 'password',
        );
        expect(fakeWrapper.getMethodCalls(), isNotEmpty);
        fakeWrapper.clearMethodCalls();
        expect(fakeWrapper.getMethodCalls(), isEmpty);
      });

      test('initialize throws exception when called', () async {
        expect(
          () async => await fakeWrapper.initialize(),
          throwsA(isA<UnimplementedError>()),
        );
      });
    });

    group('Permission Methods', () {
      const projectId = 'project-123';
      const otherProjectId = 'project-456';

      group('getProjectPermissions', () {
        test('returns empty list when user has no permissions', () {
          final permissions = fakeWrapper.getProjectPermissions(projectId);

          expect(permissions, isEmpty);
          expect(
            fakeWrapper.getMethodCallsFor('getProjectPermissions'),
            hasLength(1),
          );
        });

        test('returns permissions for specific project', () {
          fakeWrapper.setProjectPermissions(projectId, [
            PermissionConstants.editCostEstimation,
            PermissionConstants.getCostEstimations,
            PermissionConstants.lockCostEstimation,
          ]);

          final permissions = fakeWrapper.getProjectPermissions(projectId);

          expect(permissions, hasLength(3));
          expect(permissions, contains(PermissionConstants.editCostEstimation));
          expect(permissions, contains(PermissionConstants.getCostEstimations));
          expect(permissions, contains(PermissionConstants.lockCostEstimation));
        });

        test('does not return permissions from other projects', () {
          fakeWrapper.setProjectPermissions(projectId, ['permission_a']);
          fakeWrapper.setProjectPermissions(otherProjectId, ['permission_b']);

          final permissions = fakeWrapper.getProjectPermissions(projectId);

          expect(permissions, hasLength(1));
          expect(permissions, contains('permission_a'));
          expect(permissions, isNot(contains('permission_b')));
        });

        test('records method call with project ID', () {
          fakeWrapper.getProjectPermissions(projectId);

          final calls = fakeWrapper.getMethodCallsFor('getProjectPermissions');
          expect(calls, hasLength(1));
          expect(calls.first['projectId'], equals(projectId));
        });
      });

      group('hasProjectPermission', () {
        test('returns false when user has no permissions', () {
          final hasPermission = fakeWrapper.hasProjectPermission(
            projectId,
            PermissionConstants.editCostEstimation,
          );

          expect(hasPermission, isFalse);
        });

        test('returns true when user has specific permission', () {
          fakeWrapper.setProjectPermissions(projectId, [
            PermissionConstants.editCostEstimation,
            PermissionConstants.getCostEstimations,
          ]);

          final hasEdit = fakeWrapper.hasProjectPermission(
            projectId,
            PermissionConstants.editCostEstimation,
          );
          final hasGet = fakeWrapper.hasProjectPermission(
            projectId,
            PermissionConstants.getCostEstimations,
          );

          expect(hasEdit, isTrue);
          expect(hasGet, isTrue);
        });

        test('returns false when user lacks specific permission', () {
          fakeWrapper.setProjectPermissions(projectId, [
            PermissionConstants.getCostEstimations,
          ]);

          final hasPermission = fakeWrapper.hasProjectPermission(
            projectId,
            PermissionConstants.editCostEstimation,
          );

          expect(hasPermission, isFalse);
        });

        test('returns false for permissions from other projects', () {
          fakeWrapper.setProjectPermissions(otherProjectId, [
            PermissionConstants.editCostEstimation,
          ]);

          final hasPermission = fakeWrapper.hasProjectPermission(
            projectId,
            PermissionConstants.editCostEstimation,
          );

          expect(hasPermission, isFalse);
        });

        test('records method call with all parameters', () {
          fakeWrapper.hasProjectPermission(
            projectId,
            PermissionConstants.editCostEstimation,
          );

          final calls = fakeWrapper.getMethodCallsFor('hasProjectPermission');
          expect(calls, hasLength(1));
          expect(
            calls,
            equals([
              {
                'method': 'hasProjectPermission',
                'projectId': projectId,
                'permissionKey': PermissionConstants.editCostEstimation,
              },
            ]),
          );
        });
      });

      group('refreshSession', () {
        test('completes successfully by default', () async {
          await fakeWrapper.refreshSession();

          final calls = fakeWrapper.getMethodCallsFor('refreshSession');
          expect(calls, hasLength(1));
        });

        test('throws exception when configured to fail', () async {
          fakeWrapper.shouldThrowOnRefreshSession = true;
          fakeWrapper.refreshSessionErrorMessage = 'Token expired';

          await expectLater(
            fakeWrapper.refreshSession(),
            throwsA(
              isA<ServerException>().having(
                (e) => e.toString(),
                'message',
                contains('Token expired'),
              ),
            ),
          );
        });

        test(
          'throws AuthException when configured with auth error type',
          () async {
            fakeWrapper.shouldThrowOnRefreshSession = true;
            fakeWrapper.refreshSessionErrorMessage = 'Invalid refresh token';
            fakeWrapper.refreshSessionExceptionType =
                SupabaseExceptionType.auth;

            await expectLater(
              fakeWrapper.refreshSession(),
              throwsA(
                isA<supabase.AuthException>().having(
                  (e) => e.message,
                  'message',
                  contains('Invalid refresh token'),
                ),
              ),
            );
          },
        );

        test('supports delayed operations', () async {
          fakeWrapper.shouldDelayOperations = true;
          fakeWrapper.completer = Completer();

          final future = fakeWrapper.refreshSession();

          expect(fakeWrapper.getMethodCallsFor('refreshSession'), isEmpty);

          fakeWrapper.completer!.complete();
          await future;

          expect(fakeWrapper.getMethodCallsFor('refreshSession'), hasLength(1));
        });

        test('records method call even when throwing', () async {
          fakeWrapper.shouldThrowOnRefreshSession = true;

          try {
            await fakeWrapper.refreshSession();
          } catch (_) {}

          expect(fakeWrapper.getMethodCallsFor('refreshSession'), hasLength(1));
        });
      });

      group('getInternalUserId', () {
        test('returns null by default', () {
          final userId = fakeWrapper.getInternalUserId();

          expect(userId, isNull);
        });

        test('returns configured user ID', () {
          const userId = 'user-internal-123';
          fakeWrapper.setInternalUserId(userId);

          final result = fakeWrapper.getInternalUserId();

          expect(result, equals(userId));
        });

        test('can be set to null', () {
          fakeWrapper.setInternalUserId('user-123');
          fakeWrapper.setInternalUserId(null);

          final result = fakeWrapper.getInternalUserId();

          expect(result, isNull);
        });

        test('records method call', () {
          fakeWrapper.getInternalUserId();

          final calls = fakeWrapper.getMethodCallsFor('getInternalUserId');
          expect(calls, hasLength(1));
        });
      });

      group('Permission Test Utilities', () {
        test('setProjectPermissions sets permissions correctly', () {
          fakeWrapper.setProjectPermissions(projectId, ['perm1', 'perm2']);

          final permissions = fakeWrapper.getProjectPermissions(projectId);

          expect(permissions, hasLength(2));
          expect(permissions, containsAll(['perm1', 'perm2']));
        });

        test('setProjectPermissions replaces existing permissions', () {
          fakeWrapper.setProjectPermissions(projectId, ['perm1']);
          fakeWrapper.setProjectPermissions(projectId, ['perm2', 'perm3']);

          final permissions = fakeWrapper.getProjectPermissions(projectId);

          expect(permissions, hasLength(2));
          expect(permissions, containsAll(['perm2', 'perm3']));
          expect(permissions, isNot(contains('perm1')));
        });

        test('clearProjectPermissions removes all permissions', () {
          fakeWrapper.setProjectPermissions(projectId, [
            'perm1',
            'perm2',
            'perm3',
          ]);
          fakeWrapper.clearProjectPermissions(projectId);

          final permissions = fakeWrapper.getProjectPermissions(projectId);

          expect(permissions, isEmpty);
        });

        test('clearProjectPermissions only affects specified project', () {
          fakeWrapper.setProjectPermissions(projectId, ['perm1']);
          fakeWrapper.setProjectPermissions(otherProjectId, ['perm2']);

          fakeWrapper.clearProjectPermissions(projectId);

          expect(fakeWrapper.getProjectPermissions(projectId), isEmpty);
          expect(
            fakeWrapper.getProjectPermissions(otherProjectId),
            contains('perm2'),
          );
        });

        test('setInternalUserId updates user ID', () {
          fakeWrapper.setInternalUserId('user-123');

          expect(fakeWrapper.getInternalUserId(), equals('user-123'));
        });
      });
    });

    group('reset', () {
      test(
        'clears addTableData state so tables are empty after reset',
        () async {
          fakeWrapper.addTableData('projects', [
            {'id': 'p1', 'name': 'Project 1'},
            {'id': 'p2', 'name': 'Project 2'},
          ]);
          final beforeReset = await fakeWrapper.selectWhereIn(
            table: 'projects',
            filterColumn: 'id',
            filterValues: ['p1', 'p2'],
          );
          expect(beforeReset, hasLength(2));

          fakeWrapper.reset();

          final afterReset = await fakeWrapper.selectWhereIn(
            table: 'projects',
            filterColumn: 'id',
            filterValues: ['p1', 'p2'],
          );
          expect(afterReset, isEmpty);
        },
      );

      test('clears all configurations and data', () async {
        fakeWrapper.addTableData('users', [
          {'id': '1', 'name': 'Test User'},
        ]);
        await fakeWrapper.signInWithPassword(
          email: 'test@example.com',
          password: 'password',
        );
        fakeWrapper.shouldThrowOnSignIn = true;
        fakeWrapper.shouldThrowOnSignUp = true;
        fakeWrapper.shouldThrowOnOtp = true;
        fakeWrapper.shouldThrowOnVerifyOtp = true;
        fakeWrapper.shouldThrowOnResetPassword = true;
        fakeWrapper.shouldThrowOnSignOut = true;
        fakeWrapper.shouldThrowOnSelect = true;
        fakeWrapper.shouldThrowOnInsert = true;
        fakeWrapper.shouldThrowOnUpdate = true;
        fakeWrapper.shouldThrowOnSelectMultiple = true;
        fakeWrapper.shouldThrowOnSelectMatch = true;
        fakeWrapper.shouldThrowOnDelete = true;
        fakeWrapper.shouldThrowOnDeleteMatch = true;
        fakeWrapper.shouldThrowOnUpsert = true;
        fakeWrapper.shouldThrowOnRpc = true;
        fakeWrapper.shouldThrowOnRefreshSession = true;
        fakeWrapper.shouldReturnEmptyOnSelectMatch = true;
        fakeWrapper.signInErrorMessage = 'Sign in failed';
        fakeWrapper.signUpErrorMessage = 'Sign up failed';
        fakeWrapper.otpErrorMessage = 'OTP failed';
        fakeWrapper.verifyOtpErrorMessage = 'Verify OTP failed';
        fakeWrapper.resetPasswordErrorMessage = 'Reset password failed';
        fakeWrapper.signOutErrorMessage = 'Sign out failed';
        fakeWrapper.selectErrorMessage = 'Select failed';
        fakeWrapper.selectMatchErrorMessage = 'Select match failed';
        fakeWrapper.upsertErrorMessage = 'Upsert failed';
        fakeWrapper.insertErrorMessage = 'Insert failed';
        fakeWrapper.updateErrorMessage = 'Update failed';
        fakeWrapper.deleteErrorMessage = 'Delete failed';
        fakeWrapper.deleteMatchErrorMessage = 'Delete match failed';
        fakeWrapper.rpcErrorMessage = 'RPC failed';
        fakeWrapper.refreshSessionErrorMessage = 'Refresh session failed';
        fakeWrapper.selectExceptionType = SupabaseExceptionType.postgrest;
        fakeWrapper.selectMultipleExceptionType = SupabaseExceptionType.socket;
        fakeWrapper.selectMatchExceptionType = SupabaseExceptionType.socket;
        fakeWrapper.upsertExceptionType = SupabaseExceptionType.timeout;
        fakeWrapper.insertExceptionType = SupabaseExceptionType.timeout;
        fakeWrapper.updateExceptionType = SupabaseExceptionType.auth;
        fakeWrapper.deleteExceptionType = SupabaseExceptionType.type;
        fakeWrapper.deleteMatchExceptionType = SupabaseExceptionType.type;
        fakeWrapper.rpcExceptionType = SupabaseExceptionType.postgrest;
        fakeWrapper.refreshSessionExceptionType = SupabaseExceptionType.auth;
        fakeWrapper.postgrestErrorCode = PostgresErrorCode.uniqueViolation;
        fakeWrapper.shouldReturnNullUser = true;
        fakeWrapper.shouldReturnNullOnSelect = true;
        fakeWrapper.shouldDelayOperations = true;
        fakeWrapper.completer = Completer();
        fakeWrapper.shouldEmitStreamErrors = true;
        fakeWrapper.shouldReturnUser = true;
        fakeWrapper.shouldThrowOnGetUserProfile = true;
        fakeWrapper.setRpcResponse('test_function', true);

        expect(fakeWrapper.shouldThrowOnDelete, isTrue);
        expect(fakeWrapper.shouldThrowOnRpc, isTrue);
        expect(fakeWrapper.deleteErrorMessage, equals('Delete failed'));
        expect(
          fakeWrapper.deleteExceptionType,
          equals(SupabaseExceptionType.type),
        );
        expect(fakeWrapper.getMethodCalls(), isNotEmpty);
        expect(fakeWrapper.isAuthenticated, isTrue);

        fakeWrapper.reset();

        expect(fakeWrapper.shouldThrowOnSignIn, isFalse);
        expect(fakeWrapper.shouldThrowOnSignUp, isFalse);
        expect(fakeWrapper.shouldThrowOnOtp, isFalse);
        expect(fakeWrapper.shouldThrowOnVerifyOtp, isFalse);
        expect(fakeWrapper.shouldThrowOnResetPassword, isFalse);
        expect(fakeWrapper.shouldThrowOnSignOut, isFalse);
        expect(fakeWrapper.shouldThrowOnSelect, isFalse);
        expect(fakeWrapper.shouldThrowOnInsert, isFalse);
        expect(fakeWrapper.shouldThrowOnUpdate, isFalse);
        expect(fakeWrapper.shouldThrowOnSelectMultiple, isFalse);
        expect(fakeWrapper.shouldThrowOnSelectMatch, isFalse);
        expect(fakeWrapper.shouldThrowOnDelete, isFalse);
        expect(fakeWrapper.shouldThrowOnDeleteMatch, isFalse);
        expect(fakeWrapper.shouldThrowOnUpsert, isFalse);
        expect(fakeWrapper.shouldThrowOnRpc, isFalse);
        expect(fakeWrapper.shouldThrowOnRefreshSession, isFalse);
        expect(fakeWrapper.shouldReturnEmptyOnSelectMatch, isFalse);
        expect(fakeWrapper.signInErrorMessage, isNull);
        expect(fakeWrapper.signUpErrorMessage, isNull);
        expect(fakeWrapper.otpErrorMessage, isNull);
        expect(fakeWrapper.verifyOtpErrorMessage, isNull);
        expect(fakeWrapper.resetPasswordErrorMessage, isNull);
        expect(fakeWrapper.signOutErrorMessage, isNull);
        expect(fakeWrapper.selectErrorMessage, isNull);
        expect(fakeWrapper.selectMatchErrorMessage, isNull);
        expect(fakeWrapper.upsertErrorMessage, isNull);
        expect(fakeWrapper.insertErrorMessage, isNull);
        expect(fakeWrapper.updateErrorMessage, isNull);
        expect(fakeWrapper.deleteErrorMessage, isNull);
        expect(fakeWrapper.deleteMatchErrorMessage, isNull);
        expect(fakeWrapper.rpcErrorMessage, isNull);
        expect(fakeWrapper.refreshSessionErrorMessage, isNull);
        expect(fakeWrapper.selectExceptionType, isNull);
        expect(fakeWrapper.selectMultipleExceptionType, isNull);
        expect(fakeWrapper.selectMatchExceptionType, isNull);
        expect(fakeWrapper.upsertExceptionType, isNull);
        expect(fakeWrapper.insertExceptionType, isNull);
        expect(fakeWrapper.updateExceptionType, isNull);
        expect(fakeWrapper.deleteExceptionType, isNull);
        expect(fakeWrapper.deleteMatchExceptionType, isNull);
        expect(fakeWrapper.rpcExceptionType, isNull);
        expect(fakeWrapper.refreshSessionExceptionType, isNull);
        expect(fakeWrapper.postgrestErrorCode, isNull);
        expect(fakeWrapper.shouldReturnNullUser, isFalse);
        expect(fakeWrapper.shouldReturnNullOnSelect, isFalse);
        expect(fakeWrapper.shouldDelayOperations, isFalse);
        expect(fakeWrapper.completer, isNull);
        expect(fakeWrapper.shouldEmitStreamErrors, isFalse);
        expect(fakeWrapper.shouldReturnUser, isFalse);
        expect(fakeWrapper.shouldThrowOnGetUserProfile, isFalse);
        expect(fakeWrapper.getMethodCalls(), isEmpty);
        expect(fakeWrapper.isAuthenticated, isFalse);

        final userResult = await fakeWrapper.selectSingle(
          table: 'users',
          filterColumn: 'id',
          filterValue: '1',
        );
        expect(userResult, isNull);

        expect(
          () async => await fakeWrapper.rpc<bool>('test_function'),
          throwsA(isA<ServerException>()),
          reason: 'RPC responses should be cleared after reset',
        );
      });
    });

    group('sign-out reasons', () {
      test('signOut emits signedOut with the userInitiated reason', () async {
        final signedOut = expectLater(
          fakeWrapper.onAuthStateChange,
          emits(
            predicate<supabase.AuthState>(
              (state) =>
                  state.event == supabase.AuthChangeEvent.signedOut &&
                  state.signOutReason == supabase.SignOutReason.userInitiated,
            ),
          ),
        );

        await fakeWrapper.signOut();

        await signedOut;
      });

      test('setCurrentUser(null) emits signedOut with the userInitiated '
          'reason', () async {
        final signedOut = expectLater(
          fakeWrapper.onAuthStateChange,
          emits(
            predicate<supabase.AuthState>(
              (state) =>
                  state.event == supabase.AuthChangeEvent.signedOut &&
                  state.signOutReason == supabase.SignOutReason.userInitiated,
            ),
          ),
        );

        fakeWrapper.setCurrentUser(null);

        await signedOut;
      });

      test('endSessionBecause removes the user and emits signedOut with the '
          'given reason', () async {
        fakeWrapper.setCurrentUser(
          FakeUser(id: 'user-1', createdAt: '2026-01-01'),
        );
        final signedOut = expectLater(
          fakeWrapper.onAuthStateChange,
          emits(
            predicate<supabase.AuthState>(
              (state) =>
                  state.event == supabase.AuthChangeEvent.signedOut &&
                  state.signOutReason == supabase.SignOutReason.sessionExpired,
            ),
          ),
        );

        fakeWrapper.endSessionBecause(supabase.SignOutReason.sessionExpired);

        await signedOut;
        expect(fakeWrapper.currentUser, isNull);
      });

      test('renewAccessToken emits tokenRefreshed for the signed-in user with '
          'the given token', () async {
        fakeWrapper.setCurrentUser(
          FakeUser(id: 'user-1', createdAt: '2026-01-01'),
        );
        final renewed = expectLater(
          fakeWrapper.onAuthStateChange,
          emits(
            predicate<supabase.AuthState>(
              (state) =>
                  state.event == supabase.AuthChangeEvent.tokenRefreshed &&
                  state.session!.user.id == 'user-1' &&
                  state.session!.accessToken == 'token-2',
            ),
          ),
        );

        fakeWrapper.renewAccessToken('token-2');

        await renewed;
      });

      test('renewAccessToken throws when nobody is signed in', () {
        expect(() => fakeWrapper.renewAccessToken('token-2'), throwsStateError);
      });
    });
  });
}

class _TestAppModule extends Module {
  @override
  List<Module> get imports => [ClockTestModule()];
  @override
  void binds(Injector i) {
    i.add<SupabaseWrapper>(() => FakeSupabaseWrapper(clock: i()));
  }
}
