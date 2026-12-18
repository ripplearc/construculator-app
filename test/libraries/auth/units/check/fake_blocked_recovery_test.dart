import 'dart:async';

import 'package:construculator/libraries/auth/check/testing/fake_blocked_recovery.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeBlockedRecovery fake;

  setUp(() => fake = FakeBlockedRecovery());

  group('FakeBlockedRecovery', () {
    test('offers Erase as told', () async {
      fake.offersErase = true;

      expect(await fake.shouldOfferErase(), isTrue);
    });

    test('keeps the answer it read before the gate opens', () async {
      fake.offersErase = true;
      fake.offerEraseGate = Completer<void>();

      final answer = fake.shouldOfferErase();
      fake.offersErase = false;
      fake.offerEraseGate!.complete();

      expect(await answer, isTrue);
    });

    test('fails to say whether it offers Erase when told to', () async {
      fake.shouldThrowOnOfferErase = true;

      await expectLater(fake.shouldOfferErase(), throwsStateError);
    });

    test('counts retries and calls afterRetry when one ends', () async {
      var ended = 0;
      fake.afterRetry = () => ended++;

      await fake.retry();

      expect(fake.retryCallCount, 1);
      expect(ended, 1);
    });

    test('signs out as told and counts it', () async {
      fake.signOutSucceeds = false;

      final signedOut = await fake.signOut();

      expect(signedOut, isFalse);
      expect(fake.signOutCallCount, 1);
    });

    test('calls afterSignOut when a sign-out ends', () async {
      var ended = 0;
      fake.afterSignOut = () => ended++;

      await fake.signOut();

      expect(ended, 1);
    });

    test('counts erases', () async {
      await fake.erase();

      expect(fake.eraseCallCount, 1);
    });

    test('tells the test when it is asked whether to offer Erase', () async {
      var asked = 0;
      fake.onShouldOfferErase = () => asked++;

      await fake.shouldOfferErase();

      expect(asked, 1);
    });

    test('actions fail when told to', () async {
      fake.shouldThrowOnActions = true;

      await expectLater(fake.retry(), throwsStateError);
      await expectLater(fake.signOut(), throwsStateError);
      await expectLater(fake.erase(), throwsStateError);
    });
  });
}
