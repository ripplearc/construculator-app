import 'package:construculator/libraries/supabase/fresh_sign_in/fresh_sign_in_marks.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_auth_state.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_session.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

var _tokenCount = 0;

supabase.AuthState _event(
  supabase.AuthChangeEvent event, {
  String? userId = 'user-1',
  String? accessToken,
}) => FakeAuthState(
  event: event,
  session: userId == null
      ? null
      : FakeSession(
          user: FakeUser(id: userId, createdAt: '2026-01-01T00:00:00Z'),
          accessToken: accessToken ?? 'token-${_tokenCount++}',
        ),
);

void main() {
  group('FreshSignInMarks', () {
    late FreshSignInMarks marks;

    setUp(() {
      // ignore: no_direct_instantiation, reason: the registry under test is built by hand
      marks = FreshSignInMarks();
    });

    group('events that can use a mark', () {
      test('a signedIn event after a finished attempt is fresh', () async {
        marks.begin().finish(userId: 'user-1');

        final claim = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn),
        );

        expect(claim, isNotNull);
      });

      test(
        'a passwordRecovery event after a finished attempt is fresh',
        () async {
          marks.begin().finish(userId: 'user-1');

          final claim = await marks.claim(
            _event(supabase.AuthChangeEvent.passwordRecovery),
          );

          expect(claim, isNotNull);
        },
      );

      for (final event in [
        supabase.AuthChangeEvent.initialSession,
        supabase.AuthChangeEvent.tokenRefreshed,
        supabase.AuthChangeEvent.userUpdated,
        supabase.AuthChangeEvent.signedOut,
      ]) {
        test(
          'a ${event.name} event is never fresh, even with a mark',
          () async {
            marks.begin().finish(userId: 'user-1');

            final claim = await marks.claim(_event(event));

            expect(claim, isNull);
          },
        );
      }

      test('a signedIn event that carries no session is not fresh', () async {
        marks.begin().finish(userId: 'user-1');

        final claim = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn, userId: null),
        );

        expect(claim, isNull);
      });

      test('a signedIn event with no attempt at all is not fresh', () async {
        final claim = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn),
        );

        expect(claim, isNull);
      });
    });

    group('matching an event to a mark', () {
      test('a mark with a known user does not match another user', () async {
        marks.begin().finish(userId: 'user-1');

        final claim = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn, userId: 'user-2'),
        );

        expect(claim, isNull);
      });

      test('a mark for another user stays for its own user', () async {
        marks.begin().finish(userId: 'user-1');
        await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn, userId: 'user-2'),
        );

        final claim = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn, userId: 'user-1'),
        );

        expect(claim, isNotNull);
      });

      test('two overlapping attempts have two marks', () async {
        final firstAttempt = marks.begin();
        final secondAttempt = marks.begin();
        firstAttempt.finish(userId: 'user-1');
        secondAttempt.finish(userId: 'user-1');

        final first = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn),
        );
        final second = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn),
        );
        final third = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn),
        );

        expect([first, second, third].map((claim) => claim != null), [
          true,
          true,
          false,
        ]);
      });
    });

    group('an attempt that is still running', () {
      test('the event waits for the attempt to finish', () {
        fakeAsync((async) {
          final attempt = marks.begin();
          FreshSignInClaim? claim;
          var hasAnswered = false;
          marks.claim(_event(supabase.AuthChangeEvent.signedIn)).then((value) {
            claim = value;
            hasAnswered = true;
          });

          async.flushMicrotasks();
          expect(hasAnswered, isFalse);

          attempt.finish(userId: 'user-1');
          async.flushMicrotasks();
          expect(claim, isNotNull);
        });
      });

      test(
        'an attempt that starts while the event waits is not used',
        () async {
          final first = marks.begin();
          final claiming = marks.claim(
            _event(supabase.AuthChangeEvent.signedIn),
          );
          marks.begin();

          first.finish(userId: 'user-2');

          expect(await claiming, isNull);
        },
      );

      test('the event is not fresh when the attempt then fails', () async {
        final attempt = marks.begin();
        final claiming = marks.claim(_event(supabase.AuthChangeEvent.signedIn));

        attempt.discard();

        expect(await claiming, isNull);
      });

      test('the event waits for every running attempt', () {
        fakeAsync((async) {
          final first = marks.begin();
          final second = marks.begin();
          FreshSignInClaim? claim;
          var hasAnswered = false;
          marks
              .claim(
                _event(supabase.AuthChangeEvent.signedIn, userId: 'user-2'),
              )
              .then((value) {
                claim = value;
                hasAnswered = true;
              });

          first.finish(userId: 'user-1');
          async.flushMicrotasks();
          expect(hasAnswered, isFalse);

          second.finish(userId: 'user-2');
          async.flushMicrotasks();
          expect(claim, isNotNull);
        });
      });
    });

    group('after the event has been handled', () {
      test('the same event is fresh again until it is handled', () async {
        marks.begin().finish(userId: 'user-1');
        final event = _event(supabase.AuthChangeEvent.signedIn);
        await marks.claim(event);

        final again = await marks.claim(event);

        expect(again, isNotNull);
      });

      test('the mark is gone once the event is handled', () async {
        marks.begin().finish(userId: 'user-1');
        final event = _event(supabase.AuthChangeEvent.signedIn);
        final claim = await marks.claim(event);

        claim!.markHandled();

        expect(await marks.claim(event), isNull);
      });

      test('handling one event leaves the mark of another attempt', () async {
        marks.begin().finish(userId: 'user-1');
        marks.begin().finish(userId: 'user-1');
        final first = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn),
        );

        first!.markHandled();

        expect(
          await marks.claim(_event(supabase.AuthChangeEvent.signedIn)),
          isNotNull,
        );
      });

      test('a different event cannot reuse a claimed mark', () async {
        marks.begin().finish(userId: 'user-1');
        await marks.claim(_event(supabase.AuthChangeEvent.signedIn));

        final other = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn),
        );

        expect(other, isNull);
      });
    });

    group('a check that is retried', () {
      test(
        'gets the same claim for an event rebuilt from the same session',
        () async {
          marks.begin().finish(userId: 'user-1');
          final first = await marks.claim(
            _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-a'),
          );

          final retried = await marks.claim(
            _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-a'),
          );

          expect(first, isNotNull);
          expect(retried, isNotNull);
        },
      );

      test(
        'does not get the claim for a different session of the same user',
        () async {
          marks.begin().finish(userId: 'user-1');
          await marks.claim(
            _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-a'),
          );

          final other = await marks.claim(
            _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-b'),
          );

          expect(other, isNull);
        },
      );

      test('does not get the claim for a different event type', () async {
        marks.begin().finish(userId: 'user-1');
        await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-a'),
        );

        final other = await marks.claim(
          _event(
            supabase.AuthChangeEvent.passwordRecovery,
            accessToken: 'token-a',
          ),
        );

        expect(other, isNull);
      });
    });

    group('an event that Supabase repeats after it was handled', () {
      test('is not fresh again', () async {
        marks.begin().finish(userId: 'user-1');
        final claim = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-a'),
        );
        claim!.markHandled();

        final repeated = await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-a'),
        );

        expect(repeated, isNull);
      });

      test(
        'does not take the mark of another attempt for the same user',
        () async {
          marks.begin().finish(userId: 'user-1');
          marks.begin().finish(userId: 'user-1');
          final first = await marks.claim(
            _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-a'),
          );
          first!.markHandled();
          await marks.claim(
            _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-a'),
          );

          final second = await marks.claim(
            _event(supabase.AuthChangeEvent.signedIn, accessToken: 'token-b'),
          );

          expect(second, isNotNull);
        },
      );
    });

    test(
      'finishing an attempt that was already discarded does nothing',
      () async {
        final attempt = marks.begin();
        attempt.discard();

        expect(() => attempt.finish(userId: 'user-1'), returnsNormally);
        expect(
          await marks.claim(_event(supabase.AuthChangeEvent.signedIn)),
          isNull,
        );
      },
    );

    test('finishing an attempt twice keeps its first user', () async {
      final attempt = marks.begin();
      attempt.finish(userId: 'user-1');

      attempt.finish(userId: 'user-2');

      expect(
        await marks.claim(
          _event(supabase.AuthChangeEvent.signedIn, userId: 'user-2'),
        ),
        isNull,
      );
      expect(
        await marks.claim(_event(supabase.AuthChangeEvent.signedIn)),
        isNotNull,
      );
    });

    test('a failed attempt leaves no mark', () async {
      marks.begin().discard();

      final claim = await marks.claim(
        _event(supabase.AuthChangeEvent.signedIn),
      );

      expect(claim, isNull);
    });
  });
}
