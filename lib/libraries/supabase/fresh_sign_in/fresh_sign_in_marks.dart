import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

typedef _EventKey = (supabase.AuthChangeEvent, String, String);

/// Remembers, in memory, which sign-in attempts this device made itself, so
/// the sign-in check can tell a fresh sign-in from a session restored at app
/// start.
///
/// Each attempt has its own mark. The Supabase wrapper creates it with
/// [begin] before it calls Supabase, and ends it with
/// [FreshSignInAttempt.finish] or [FreshSignInAttempt.discard]. A mark has no
/// time limit: it goes away only when its attempt failed or created no
/// session, or when the event it produced has been handled
/// ([FreshSignInClaim.markHandled]). Two overlapping attempts have two marks.
///
/// Only a `signedIn` or `passwordRecovery` event can use a mark. The
/// `initialSession` and `tokenRefreshed` events never do.
class FreshSignInMarks {
  final _attempts = <FreshSignInAttempt>[];
  final _handledEvents = <_EventKey>{};

  /// Starts the mark of a new sign-in attempt, before Supabase is called.
  FreshSignInAttempt begin() {
    // ignore: no_direct_instantiation, reason: value holder owned by this registry, not a service
    final attempt = FreshSignInAttempt._(this);
    _attempts.add(attempt);
    return attempt;
  }

  /// Returns the claim on the mark that [event] belongs to, or null when the
  /// event is not a fresh sign-in.
  ///
  /// Supabase sends `signedIn` before the sign-in call returns, so the user of
  /// the attempt is not known yet. This waits for every attempt that is still
  /// running to end, however long that takes, then matches by user id.
  ///
  /// An event is identified by its type, user and access token, not by the
  /// object. Asking again for the same event returns a claim on the same mark until
  /// [FreshSignInClaim.markHandled] is called, so a check that is retried
  /// keeps its claim, as long as it asks with the original event or keeps the
  /// claim itself: an event rebuilt after a token renewal has a new access
  /// token and gets no claim. After [FreshSignInClaim.markHandled] the event is
  /// never fresh again, even when Supabase repeats it to a late listener.
  Future<FreshSignInClaim?> claim(supabase.AuthState event) async {
    if (!_canUseMark(event.event)) return null;
    final session = event.session;
    if (session == null) return null;
    final userId = session.user.id;
    final key = (event.event, userId, session.accessToken);

    final running = _attempts.where((attempt) => !attempt._isFinished).toList();
    await Future.wait(running.map((attempt) => attempt._ended.future));

    if (_handledEvents.contains(key)) return null;
    final attempt =
        _attempts
            .where((attempt) => attempt._claimedEvent == key)
            .firstOrNull ??
        _attempts
            .where(
              (candidate) =>
                  candidate._claimedEvent == null &&
                  candidate._userId == userId,
            )
            .firstOrNull;
    if (attempt == null) return null;
    attempt._claimedEvent = key;
    // ignore: no_direct_instantiation, reason: value holder owned by this registry, not a service
    return FreshSignInClaim._(attempt);
  }

  static bool _canUseMark(supabase.AuthChangeEvent event) =>
      event == supabase.AuthChangeEvent.signedIn ||
      event == supabase.AuthChangeEvent.passwordRecovery;
}

/// The mark of one sign-in attempt, held by the wrapper entry point that made
/// it.
class FreshSignInAttempt {
  final FreshSignInMarks _marks;
  final _ended = Completer<void>();
  String? _userId;
  bool _isFinished = false;
  _EventKey? _claimedEvent;

  FreshSignInAttempt._(this._marks);

  /// Records that Supabase created a session for [userId]. The mark stays
  /// until its event has been handled.
  void finish({required String userId}) {
    if (_ended.isCompleted) return;
    _userId = userId;
    _isFinished = true;
    _ended.complete();
  }

  /// Removes the mark: the attempt failed, or it created no session that an
  /// event will announce.
  void discard() {
    _marks._attempts.remove(this);
    if (!_ended.isCompleted) _ended.complete();
  }
}

/// A sign-in check's hold on one mark, while it handles the event the mark
/// belongs to.
class FreshSignInClaim {
  final FreshSignInAttempt _attempt;

  FreshSignInClaim._(this._attempt);

  /// Removes the mark and remembers that its event is done. Call it once the
  /// check for the event has finished. While the check is blocked and may be
  /// retried, keep the claim: asking for the same event again returns it.
  void markHandled() {
    final event = _attempt._claimedEvent;
    if (event != null) _attempt._marks._handledEvents.add(event);
    _attempt.discard();
  }
}
