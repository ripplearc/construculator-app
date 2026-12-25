import 'dart:async';

import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/router/guards/auth_guard.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeAuthManager authManager;
  late AuthGuard guard;

  // ignore: no_direct_instantiation, reason: the guard only needs a bare route
  Future<bool> canActivate() => guard.canActivate('/', ParallelRoute.empty());

  setUp(() {
    final clock = FakeClockImpl();
    authManager = FakeAuthManager(
      authNotifier: FakeAuthNotifier(),
      authRepository: FakeAuthRepository(clock: clock),
      wrapper: FakeSupabaseWrapper(clock: clock),
      clock: clock,
    );
    guard = AuthGuard(() => authManager);
  });

  group('AuthGuard', () {
    test(
      'lets a signed-in user through once the sign-in check finished',
      () async {
        authManager.setCurrentCredential(
          UserCredential(
            id: 'user-a',
            email: 'a@example.com',
            metadata: const {},
            createdAt: DateTime(2026),
          ),
        );

        expect(await canActivate(), isTrue);
      },
    );

    test('keeps a signed-in user waiting while the sign-in check runs, then '
        'lets them through', () async {
      authManager.setCurrentCredential(
        UserCredential(
          id: 'user-a',
          email: 'a@example.com',
          metadata: const {},
          createdAt: DateTime(2026),
        ),
      );
      final checkFinished = Completer<void>();
      authManager.checkFinished = checkFinished.future;

      final answers = <bool>[];
      final answered = canActivate().then(answers.add);
      await Future<void>.value();
      expect(answers, isEmpty);

      checkFinished.complete();
      await answered;

      expect(answers, [true]);
    });

    test('turns away a user who is not signed in', () async {
      expect(await canActivate(), isFalse);
    });
  });
}
