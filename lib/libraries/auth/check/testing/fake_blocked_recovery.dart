// coverage:ignore-file
import 'dart:async';

import 'package:construculator/libraries/auth/check/interfaces/blocked_recovery.dart';

/// [BlockedRecovery] for tests that counts its calls and answers as told.
class FakeBlockedRecovery implements BlockedRecovery {
  /// What [shouldOfferErase] answers. The answer is taken when it is asked, so
  /// a later change does not alter an answer that waits for [offerEraseGate].
  bool offersErase = false;

  /// When true, [retry], [signOut] or [erase] throws, so a test can see how the
  /// caller copes with an action that fails unexpectedly.
  bool shouldThrowOnActions = false;

  /// When set, [signOut] waits for it before it answers.
  Completer<void>? signOutGate;

  /// When set, [erase] waits for it before it returns.
  Completer<void>? eraseGate;

  /// Called each time [shouldOfferErase] is asked, so a test can change the
  /// world while the caller waits for the answer.
  void Function()? onShouldOfferErase;

  /// When set, [shouldOfferErase] waits for it before it answers.
  Completer<void>? offerEraseGate;

  /// When true, [shouldOfferErase] throws.
  bool shouldThrowOnOfferErase = false;

  /// What [signOut] answers.
  bool signOutSucceeds = true;

  /// When set, [retry] waits for it before it returns.
  Completer<void>? retryGate;

  /// Called when [retry] ends, so a test can change the world after a retry.
  void Function()? afterRetry;

  /// Called when [signOut] ends, so a test can change the world after it.
  void Function()? afterSignOut;

  /// How many times [retry] was called.
  int retryCallCount = 0;

  /// How many times [signOut] was called.
  int signOutCallCount = 0;

  /// How many times [erase] was called.
  int eraseCallCount = 0;

  @override
  Future<bool> shouldOfferErase() async {
    onShouldOfferErase?.call();
    final answer = offersErase;
    await offerEraseGate?.future;
    if (shouldThrowOnOfferErase) throw StateError('offer erase failed');
    return answer;
  }

  @override
  Future<void> retry() async {
    retryCallCount++;
    await retryGate?.future;
    if (shouldThrowOnActions) throw StateError('retry failed');
    afterRetry?.call();
  }

  @override
  Future<bool> signOut() async {
    signOutCallCount++;
    await signOutGate?.future;
    if (shouldThrowOnActions) throw StateError('sign out failed');
    afterSignOut?.call();
    return signOutSucceeds;
  }

  @override
  Future<void> erase() async {
    eraseCallCount++;
    await eraseGate?.future;
    if (shouldThrowOnActions) throw StateError('erase failed');
  }
}
