import 'package:construculator/app/per_user_registrations.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/session/session_module.dart';
import 'package:construculator/libraries/session/session_service_impl.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// Adds the real per-user objects to the current `Modular` setup, as a sign-in
/// does in the app. Call it right after `Modular.init` in a test that reads
/// per-user objects.
///
/// `Modular.destroy` does not remove a session module, so this removes any
/// left over from an earlier test first.
void startTestSession() {
  Modular.unbindModule<SessionModule>();
  // ignore: no_direct_instantiation
  SessionServiceImpl(registrations: perUserRegistrations).startSession();
}

/// Finishes the sign-in check for [userId], as the app does a moment after it
/// opens. A route behind an `AuthGuard` waits for the check, and the real check
/// cannot finish against the test fakes, so a test that opens such a route
/// calls this before it opens the route.
///
/// A session event sets the check back to running, so call it again right
/// before each route that is opened after the app has started.
void finishTestSignInCheck(String userId) {
  Modular.get<CheckFinishedState>().settle(
    result: FinishedFor(userId),
    isNewestEvent: true,
  );
}

/// Finishes the sign-in check for the user that the test's Supabase wrapper
/// holds, and does nothing when nobody is signed in. Call it right before a
/// route behind an `AuthGuard` is opened, after the test has set the user.
void finishTestSignInCheckForCurrentUser() {
  final user = Modular.get<SupabaseWrapper>().currentUser;
  if (user == null) return;
  finishTestSignInCheck(user.id);
}
