import 'dart:async';
import 'dart:io';

import 'package:construculator/libraries/errors/exceptions.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/fresh_sign_in/fresh_sign_in_marks.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_auth_response.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_auth_state.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_session.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:stack_trace/stack_trace.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Fake implementation of SupabaseWrapper for testing
class FakeSupabaseWrapper implements SupabaseWrapper {
  /// Used to notify listeners of changes in the authentication state through [onAuthStateChange]
  /// Synchronous so that emitting an auth event delivers it to listeners
  /// before control returns to the test, making assertions deterministic
  /// without draining the real event loop.
  final StreamController<supabase.AuthState> _authStateController =
      StreamController<supabase.AuthState>.broadcast(sync: true);

  /// Tracks the currently authenticated user
  FakeUser? _currentUser;

  /// Tracks table data for assertions during [select], [selectSingle], [insert], and [update]
  final Map<String, List<Map<String, dynamic>>> _tables = {};

  /// Tracks live table stream controllers for real-time table updates.
  final Map<String, StreamController<List<Map<String, dynamic>>>>
  _tableDataControllers = {};

  /// Tracks method calls for assertions
  final List<Map<String, dynamic>> _methodCalls = [];

  /// Tracks RPC responses for different function names
  final Map<String, dynamic> _rpcResponses = {};

  /// Tracks permissions by project ID for testing
  final Map<String, List<String>> _projectPermissions = {};

  /// Tracks internal user ID for testing
  String? _internalUserId;

  /// Controls whether [signInWithPassword] throws an exception
  bool shouldThrowOnSignIn = false;

  /// Controls whether [signUp] throws an exception
  bool shouldThrowOnSignUp = false;

  /// Controls whether [signInWithOtp] throws an exception
  bool shouldThrowOnOtp = false;

  /// Controls whether [verifyOTP] throws an exception
  bool shouldThrowOnVerifyOtp = false;

  /// Controls whether [exchangeCodeForSession] throws an exception
  bool shouldThrowOnExchangeCode = false;

  /// Controls whether [setSession] throws an exception
  bool shouldThrowOnSetSession = false;

  /// Controls whether [signInWithOAuth] throws an exception
  bool shouldThrowOnOAuth = false;

  /// Controls whether [signInWithIdToken] throws an exception
  bool shouldThrowOnIdToken = false;

  /// Controls whether [resetPasswordForEmail] throws an exception
  bool shouldThrowOnResetPassword = false;

  /// Controls whether [signOut] throws an exception
  bool shouldThrowOnSignOut = false;

  /// Makes [signOut] throw after it ended the session, as Supabase does when
  /// the server call fails offline
  bool shouldThrowAfterSignOutEndedSession = false;

  /// When set, [signOut] ends the session and then waits for this to complete,
  /// as Supabase does while the server call is slow
  Completer<void>? signOutGate;

  /// Makes [readSavedSession] answer [SavedSessionUnknown], as when the
  /// iPhone keychain is locked
  bool shouldFailReadSavedSession = false;

  /// How many [readSavedSession] calls after [signOut] still return the old
  /// session, as when Supabase removes it in a listener nobody waits for
  int savedSessionReadsAfterSignOutBeforeRemoval = 0;

  /// Called when [readSavedSession] returns the saved session or its absence,
  /// so a test can change the world between two steps of the code under test
  void Function()? afterReadSavedSession;

  SavedSessionRead _savedSession = const SavedSessionAbsent();
  SavedSessionRead? _savedSessionBeingRemoved;
  int _readsUntilRemoved = 0;

  /// Controls whether [select] throws an exception
  bool shouldThrowOnSelectMultiple = false;

  /// Controls whether [selectSingle] throws an exception
  bool shouldThrowOnSelect = false;

  /// Controls whether [insert] throws an exception
  bool shouldThrowOnInsert = false;

  /// Controls whether [update] throws an exception
  bool shouldThrowOnUpdate = false;

  /// Controls whether [delete] throws an exception
  bool shouldThrowOnDelete = false;

  /// Controls whether [deleteMatch] throws an exception
  bool shouldThrowOnDeleteMatch = false;

  /// Controls whether [selectMatch] throws an exception
  bool shouldThrowOnSelectMatch = false;

  /// Controls whether [upsert] throws an exception
  bool shouldThrowOnUpsert = false;

  /// Controls whether [selectPaginated] throws an exception
  bool shouldThrowOnSelectPaginated = false;

  /// Controls whether [rpc] throws an exception
  bool shouldThrowOnRpc = false;

  /// Controls whether [refreshSession] throws an exception
  bool shouldThrowOnRefreshSession = false;

  /// Error message for sign in.
  /// Used to specify the error message thrown when [signInWithPassword] is attempted
  String? signInErrorMessage;

  /// Error message thrown when [exchangeCodeForSession] is attempted
  String? exchangeCodeErrorMessage;

  /// Thrown by [exchangeCodeForSession] instead of an auth error when set,
  /// to simulate a failure that is not an [supabase.AuthException]
  Object? exchangeCodeFailure;

  /// Error message thrown when [setSession] is attempted
  String? setSessionErrorMessage;

  /// Error message thrown when [signInWithOAuth] is attempted
  String? oAuthErrorMessage;

  /// Error message thrown when [signInWithIdToken] is attempted
  String? idTokenErrorMessage;

  /// Error message for sign up.
  /// Used to specify the error message thrown when [signUp] is attempted
  String? signUpErrorMessage;

  /// Error message for OTP.
  /// Used to specify the error message thrown when [signInWithOtp] is attempted
  String? otpErrorMessage;

  /// Error message for verify OTP.
  /// Used to specify the error message thrown when [verifyOtp] is attempted
  String? verifyOtpErrorMessage;

  /// Error message for reset password.
  /// Used to specify the error message thrown when [resetPasswordForEmail] is attempted
  String? resetPasswordErrorMessage;

  /// Error message for sign out.
  /// Used to specify the error message thrown when [signOut] is attempted
  String? signOutErrorMessage;

  /// Error message for select.
  /// Used to specify the error message thrown when [select] is attempted
  String? selectMultipleErrorMessage;

  /// Error message for select.
  /// Used to specify the error message thrown when [selectSingle] is attempted
  String? selectErrorMessage;

  /// Error message for insert.
  /// Used to specify the error message thrown when [insert] is attempted
  String? insertErrorMessage;

  /// Error message for update.
  /// Used to specify the error message thrown when [update] is attempted
  String? updateErrorMessage;

  /// Error message for delete.
  /// Used to specify the error message thrown when [delete] is attempted
  String? deleteErrorMessage;

  /// Error message for deleteMatch.
  /// Used to specify the error message thrown when [deleteMatch] is attempted
  String? deleteMatchErrorMessage;

  /// Error message for selectMatch.
  /// Used to specify the error message thrown when [selectMatch] is attempted
  String? selectMatchErrorMessage;

  /// Error message for upsert.
  /// Used to specify the error message thrown when [upsert] is attempted
  String? upsertErrorMessage;

  /// Error message for selectPaginated.
  /// Used to specify the error message thrown when [selectPaginated] is attempted
  String? selectPaginatedErrorMessage;

  /// Error message for RPC.
  /// Used to specify the error message thrown when [rpc] is attempted
  String? rpcErrorMessage;

  /// Error message for refresh session.
  /// Used to specify the error message thrown when [refreshSession] is attempted
  String? refreshSessionErrorMessage;

  /// Error message for select.
  /// Used to specify the error message thrown when [select] is attempted
  SupabaseExceptionType? selectMultipleExceptionType;

  /// Used to specify the type of exception thrown when [selectSingle] is attempted
  SupabaseExceptionType? selectExceptionType;

  /// Used to specify the type of exception thrown when [insert] is attempted
  SupabaseExceptionType? insertExceptionType;

  /// Used to specify the type of exception thrown when [update] is attempted
  SupabaseExceptionType? updateExceptionType;

  /// Used to specify the type of exception thrown when [delete] is attempted
  SupabaseExceptionType? deleteExceptionType;

  /// Used to specify the type of exception thrown when [deleteMatch] is attempted
  SupabaseExceptionType? deleteMatchExceptionType;

  /// When set, [deleteMatch] throws what this returns for the table and
  /// filters it was called with. Lets tests raise errors that carry the
  /// request URL, which the filters are part of.
  Object Function(String table, Map<String, dynamic> filters)?
  deleteMatchErrorBuilder;

  /// Used to specify the type of exception thrown when [selectMatch] is attempted
  SupabaseExceptionType? selectMatchExceptionType;

  /// Used to specify the type of exception thrown when [upsert] is attempted
  SupabaseExceptionType? upsertExceptionType;

  /// Used to specify the type of exception thrown when [selectPaginated] is attempted
  SupabaseExceptionType? selectPaginatedExceptionType;

  /// Used to specify the type of exception thrown when [rpc] is attempted
  SupabaseExceptionType? rpcExceptionType;

  /// Used to specify the type of exception thrown when [refreshSession] is attempted
  SupabaseExceptionType? refreshSessionExceptionType;

  /// Used to specify the error code thrown when [signInWithPassword] is attempted
  SupabaseAuthErrorCode? authErrorCode;

  /// Used to specify the error code thrown during [select], [selectSingle], [insert], and [update]
  PostgresErrorCode? postgrestErrorCode;

  /// Controls whether [signInWithPassword] returns a null user
  bool shouldReturnNullUser = false;

  /// Controls whether [select] returns a null user
  bool shouldReturnNullOnSelectMultiple = false;

  /// Controls whether [selectMatch] returns an empty list
  bool shouldReturnEmptyOnSelectMatch = false;

  /// Holds every [selectMatch] call until it completes, and delays nothing
  /// else, so a test can leave one lookup without an answer.
  Completer<void>? selectMatchGate;

  /// Controls whether [selectSingle] returns a null user
  bool shouldReturnNullOnSelect = false;

  /// Controls whether operations should be delayed
  bool shouldDelayOperations = false;

  /// Controlls when a delayed future is completed
  Completer? completer;

  /// Makes [watchTable] and [watchTableFiltered] fail as soon as they are
  /// listened to, with an error of [watchExceptionType] worded
  /// [watchErrorMessage].
  bool shouldThrowOnWatch = false;

  /// The kind of error thrown when [shouldThrowOnWatch] is true.
  SupabaseExceptionType? watchExceptionType;

  /// The message of the error thrown when [shouldThrowOnWatch] is true.
  String? watchErrorMessage;

  /// Controls whether stream errors should be emitted
  bool shouldEmitStreamErrors = false;

  /// Used to specify the type of exception emitted when [shouldEmitStreamErrors] is true.
  /// Defaults to [ServerException] when null.
  SupabaseExceptionType? streamExceptionType;

  /// When true, a stream error emitted via [shouldEmitStreamErrors] also
  /// closes that table's stream, mimicking a terminal realtime subscribe
  /// failure (e.g. RealtimeSubscribeException) after which the channel
  /// emits nothing further.
  bool shouldCloseStreamOnError = false;

  /// Controls whether [signInWithPassword] returns a user
  bool shouldReturnUser = false;

  /// Controls whether [signInWithPassword] throws an exception when getting the user profile
  bool shouldThrowOnGetUserProfile = false;

  /// The event that occurs when a user signs in
  supabase.AuthChangeEvent signInEvent = supabase.AuthChangeEvent.signedIn;

  /// Auto-incrementing counter for generating unique record IDs
  int _nextId = 1;

  final Clock _clock;

  var _eventCount = 0;

  supabase.AuthState? _lastAuthState;

  // ignore: no_direct_instantiation, reason: in-memory state owned by this wrapper, not a service
  var _freshSignInMarks = FreshSignInMarks();

  /// Constructor for fake supabase wrapper
  FakeSupabaseWrapper({required this._clock});

  /// Sets the current user
  void setCurrentUser(FakeUser? user) {
    _currentUser = user;

    if (user != null) {
      _authStateController.add(_createAuthState(signInEvent, user));
    } else {
      _authStateController.add(
        _createAuthState(
          supabase.AuthChangeEvent.signedOut,
          null,
          signOutReason: supabase.SignOutReason.userInitiated,
        ),
      );
    }
  }

  /// Sends the last auth event again, with the same session token, as Supabase
  /// does when it replays an event.
  void replayLastAuthEvent() {
    final lastAuthState = _lastAuthState;
    if (lastAuthState != null) _authStateController.add(lastAuthState);
  }

  /// Emits a token renewal for the signed-in user, carrying [accessToken].
  ///
  /// Throws a [StateError] when nobody is signed in.
  void renewAccessToken(String accessToken) {
    final user = _currentUser;
    if (user == null) throw StateError('Nobody is signed in');
    _authStateController.add(
      FakeAuthState(
        event: supabase.AuthChangeEvent.tokenRefreshed,
        session: FakeSession(user: user, accessToken: accessToken),
      ),
    );
  }

  /// Ends the session the way Supabase does when it cannot refresh it: the
  /// user is gone and a signed-out event carries [reason].
  void endSessionBecause(supabase.SignOutReason reason) {
    _currentUser = null;
    _authStateController.add(
      _createAuthState(
        supabase.AuthChangeEvent.signedOut,
        null,
        signOutReason: reason,
      ),
    );
  }

  /// Emits Supabase's first event when it found no session to load.
  void emitInitialSessionWithoutSession() {
    _authStateController.add(
      _createAuthState(supabase.AuthChangeEvent.initialSession, null),
    );
  }

  @override
  Stream<supabase.AuthState> get onAuthStateChange =>
      _authStateController.stream;

  @override
  supabase.User? get currentUser => _currentUser;

  @override
  supabase.Session? get currentSession {
    final user = _currentUser;
    if (user == null) return null;

    return FakeSession(
      accessToken: 'fake-access-token-${user.id}',
      refreshToken: 'fake-refresh-token',
      user: user,
    );
  }

  @override
  bool get isAuthenticated => _currentUser != null;

  @override
  Future<supabase.AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final attempt = _freshSignInMarks.begin();
    if (shouldDelayOperations) {
      await completer?.future;
    }
    _methodCalls.add({
      'method': 'signInWithPassword',
      'email': email,
      'password': password,
    });

    if (shouldThrowOnSignIn) {
      attempt.discard();
      _throwConfiguredException(
        SupabaseExceptionType.auth,
        signInErrorMessage ?? 'Sign in failed',
      );
    }

    if (shouldReturnNullUser) {
      attempt.discard();
      return _createAuthResponse(null);
    }

    final user = _createFakeUser(email);
    _currentUser = user;

    _authStateController.add(_createAuthState(signInEvent, user));

    attempt.finish(userId: user.id);
    return _createAuthResponse(user);
  }

  @override
  Future<supabase.AuthResponse> signUp({
    required String email,
    required String password,
    String? redirectTo,
  }) async {
    final attempt = _freshSignInMarks.begin();
    _methodCalls.add({
      'method': 'signUp',
      'email': email,
      'password': password,
      'redirectTo': redirectTo,
    });

    if (shouldThrowOnSignUp) {
      attempt.discard();
      _throwConfiguredException(
        SupabaseExceptionType.auth,
        signUpErrorMessage ?? 'Sign up failed',
      );
    }

    if (shouldReturnNullUser) {
      attempt.discard();
      return _createAuthResponse(null);
    }

    final user = _createFakeUser(email);
    _currentUser = user;

    _authStateController.add(
      _createAuthState(supabase.AuthChangeEvent.signedIn, user),
    );

    attempt.finish(userId: user.id);
    return _createAuthResponse(user);
  }

  @override
  Future<void> signInWithOtp({
    String? email,
    String? phone,
    bool shouldCreateUser = false,
    String? redirectTo,
  }) async {
    _methodCalls.add({
      'method': 'signInWithOtp',
      'email': email,
      'phone': phone,
      'shouldCreateUser': shouldCreateUser,
      'redirectTo': redirectTo,
    });

    if (shouldDelayOperations) {
      await completer?.future;
    }

    if (shouldThrowOnOtp) {
      _throwConfiguredException(
        SupabaseExceptionType.auth,
        otpErrorMessage ?? 'OTP send failed',
      );
    }
  }

  /// Always sends `signedIn`, where Supabase sends `passwordRecovery` for the
  /// recovery type.
  @override
  Future<supabase.AuthResponse> verifyOTP({
    String? email,
    String? phone,
    required String token,
    required supabase.OtpType type,
  }) async {
    final attempt = _freshSignInMarks.begin();
    _methodCalls.add({
      'method': 'verifyOTP',
      'email': email,
      'phone': phone,
      'token': token,
      'type': type,
    });

    if (shouldDelayOperations) {
      await completer?.future;
    }

    if (shouldThrowOnVerifyOtp) {
      attempt.discard();
      _throwConfiguredException(
        SupabaseExceptionType.auth,
        verifyOtpErrorMessage ?? 'OTP verification failed',
      );
    }

    if (shouldReturnNullUser) {
      attempt.discard();
      return _createAuthResponse(null);
    }

    final address = email ?? phone ?? 'unknown@example.com';
    final user = _createFakeUser(address);
    _currentUser = user;

    _authStateController.add(
      _createAuthState(supabase.AuthChangeEvent.signedIn, user),
    );

    attempt.finish(userId: user.id);
    return _createAuthResponse(user);
  }

  @override
  Future<void> resetPasswordForEmail(String email, {String? redirectTo}) async {
    _methodCalls.add({
      'method': 'resetPasswordForEmail',
      'email': email,
      'redirectTo': redirectTo,
    });
    if (shouldThrowOnResetPassword) {
      _throwConfiguredException(
        SupabaseExceptionType.auth,
        resetPasswordErrorMessage ?? 'Password reset failed',
      );
    }
  }

  @override
  Future<supabase.AuthSessionUrlResponse> exchangeCodeForSession(
    String authCode,
  ) async {
    final attempt = _freshSignInMarks.begin();
    _methodCalls.add({
      'method': 'exchangeCodeForSession',
      'authCode': authCode,
    });

    if (shouldDelayOperations) {
      await completer?.future;
    }

    final failure = exchangeCodeFailure;
    if (failure != null) {
      attempt.discard();
      throw failure;
    }

    if (shouldThrowOnExchangeCode) {
      attempt.discard();
      _throwConfiguredException(
        SupabaseExceptionType.auth,
        exchangeCodeErrorMessage ?? 'Code exchange failed',
      );
    }

    final user = _createFakeUser('$authCode@example.com');
    _currentUser = user;

    final session = FakeSession(
      user: user,
      accessToken: 'fake-access-token-${_eventCount++}',
    );
    _authStateController.add(
      _createAuthState(signInEvent, user, session: session),
    );

    attempt.finish(userId: user.id);
    return supabase.AuthSessionUrlResponse(
      session: session,
      redirectType: signInEvent.name,
    );
  }

  /// Treats any access token as valid, where Supabase renews the session when
  /// the token has expired.
  @override
  Future<supabase.AuthResponse> setSession(
    String refreshToken, {
    String? accessToken,
  }) async {
    final attempt = _freshSignInMarks.begin();
    _methodCalls.add({
      'method': 'setSession',
      'refreshToken': refreshToken,
      'accessToken': accessToken,
    });

    if (shouldThrowOnSetSession) {
      attempt.discard();
      _throwConfiguredException(
        SupabaseExceptionType.auth,
        setSessionErrorMessage ?? 'Set session failed',
      );
    }

    final user = _createFakeUser('$refreshToken@example.com');
    _currentUser = user;

    final session = FakeSession(
      user: user,
      accessToken: accessToken ?? 'fake-access-token-${_eventCount++}',
    );
    _authStateController.add(
      _createAuthState(
        accessToken == null
            ? supabase.AuthChangeEvent.tokenRefreshed
            : supabase.AuthChangeEvent.signedIn,
        user,
        session: session,
      ),
    );

    if (accessToken == null) {
      attempt.discard();
    } else {
      attempt.finish(userId: user.id);
    }
    return FakeAuthResponse(user: user, session: session);
  }

  @override
  Future<bool> signInWithOAuth(
    supabase.OAuthProvider provider, {
    String? redirectTo,
  }) async {
    _methodCalls.add({
      'method': 'signInWithOAuth',
      'provider': provider,
      'redirectTo': redirectTo,
    });

    if (shouldThrowOnOAuth) {
      _throwConfiguredException(
        SupabaseExceptionType.auth,
        oAuthErrorMessage ?? 'OAuth sign in failed',
      );
    }

    return true;
  }

  @override
  Future<supabase.AuthResponse> signInWithIdToken({
    required supabase.OAuthProvider provider,
    required String idToken,
    String? accessToken,
    String? nonce,
  }) async {
    final attempt = _freshSignInMarks.begin();
    _methodCalls.add({
      'method': 'signInWithIdToken',
      'provider': provider,
      'idToken': idToken,
      'accessToken': accessToken,
      'nonce': nonce,
    });

    if (shouldThrowOnIdToken) {
      attempt.discard();
      _throwConfiguredException(
        SupabaseExceptionType.auth,
        idTokenErrorMessage ?? 'ID token sign in failed',
      );
    }

    final user = _createFakeUser('$idToken@example.com');
    _currentUser = user;

    _authStateController.add(
      _createAuthState(supabase.AuthChangeEvent.signedIn, user),
    );

    attempt.finish(userId: user.id);
    return _createAuthResponse(user);
  }

  @override
  Future<FreshSignInClaim?> claimFreshSignIn(supabase.AuthState event) =>
      _freshSignInMarks.claim(event);

  @override
  Future<void> signOut() async {
    _methodCalls.add({'method': 'signOut'});

    if (shouldThrowOnSignOut) {
      throw ServerException(
        Trace.current(),
        Exception(signOutErrorMessage ?? 'Sign out failed'),
      );
    }

    _currentUser = null;
    _savedSessionBeingRemoved = _savedSession;
    _readsUntilRemoved = savedSessionReadsAfterSignOutBeforeRemoval;
    _savedSession = const SavedSessionAbsent();
    _authStateController.add(
      _createAuthState(
        supabase.AuthChangeEvent.signedOut,
        null,
        signOutReason: supabase.SignOutReason.userInitiated,
      ),
    );
    await signOutGate?.future;
    if (shouldThrowAfterSignOutEndedSession) {
      throw ServerException(Trace.current(), Exception('Sign out failed'));
    }
  }

  /// Saves [value] as the login session text that [readSavedSession] returns
  /// until [signOut] removes it.
  void seedSavedSession(String value) {
    _savedSession = SavedSessionFound(value);
  }

  /// Makes [removeSavedSession] throw
  bool shouldThrowOnRemoveSavedSession = false;

  @override
  Future<void> removeSavedSession() async {
    _methodCalls.add({'method': 'removeSavedSession'});
    if (shouldThrowOnRemoveSavedSession) {
      throw ServerException(Trace.current(), Exception('Removal failed'));
    }
    _savedSession = const SavedSessionAbsent();
  }

  @override
  Future<SavedSessionRead> readSavedSession() async {
    _methodCalls.add({'method': 'readSavedSession'});
    if (shouldFailReadSavedSession) return const SavedSessionUnknown();
    final beingRemoved = _savedSessionBeingRemoved;
    if (beingRemoved != null && _readsUntilRemoved-- > 0) {
      afterReadSavedSession?.call();
      return beingRemoved;
    }
    _savedSessionBeingRemoved = null;
    final result = _savedSession;
    afterReadSavedSession?.call();
    return result;
  }

  @override
  Future<List<Map<String, dynamic>>> select({
    required String table,
    String columns = '*',
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    final tableDataSnapshot = List<Map<String, dynamic>>.from(
      _tables[table] ?? <Map<String, dynamic>>[],
    );

    if (shouldDelayOperations) {
      await completer?.future;
    }
    _methodCalls.add({
      'method': 'select',
      'table': table,
      'columns': columns,
      'filterColumn': filterColumn,
      'filterValue': filterValue,
    });

    if (shouldThrowOnSelectMultiple) {
      _throwConfiguredException(
        selectMultipleExceptionType,
        selectMultipleErrorMessage ?? 'Select failed',
      );
    }

    if (shouldReturnNullOnSelectMultiple) {
      return [];
    }

    final filteredData = tableDataSnapshot
        .where((row) => row[filterColumn] == filterValue)
        .toList();
    return filteredData;
  }

  @override
  Future<List<Map<String, dynamic>>> selectMatch({
    required String table,
    String columns = '*',
    required Map<String, dynamic> filters,
    String? orderBy,
    bool ascending = true,
    int? limit,
    bool retry = true,
  }) async {
    final tableDataSnapshot = List<Map<String, dynamic>>.from(
      _tables[table] ?? <Map<String, dynamic>>[],
    );

    _methodCalls.add({
      'method': 'selectMatch',
      'table': table,
      'columns': columns,
      'filters': Map<String, dynamic>.from(filters),
      'orderBy': ?orderBy,
      'ascending': ascending,
      'limit': ?limit,
      'retry': retry,
    });

    if (shouldDelayOperations) {
      await completer?.future;
    }
    await selectMatchGate?.future;

    if (shouldThrowOnSelectMatch) {
      _throwConfiguredException(
        selectMatchExceptionType,
        selectMatchErrorMessage ?? 'Select match failed',
      );
    }

    if (shouldReturnEmptyOnSelectMatch) {
      return [];
    }

    final results = tableDataSnapshot
        .where(
          (row) =>
              filters.entries.every((entry) => row[entry.key] == entry.value),
        )
        .toList();

    if (orderBy != null) {
      results.sort((a, b) {
        final aVal = a[orderBy];
        final bVal = b[orderBy];
        if (aVal == null && bVal == null) return 0;
        if (aVal == null) return ascending ? -1 : 1;
        if (bVal == null) return ascending ? 1 : -1;
        final cmp = (aVal is Comparable && bVal is Comparable)
            ? (aVal).compareTo(bVal)
            : aVal.toString().compareTo(bVal.toString());
        return ascending ? cmp : -cmp;
      });
    }

    if (limit != null) {
      return results.take(limit).toList();
    }
    return results;
  }

  @override
  Future<List<Map<String, dynamic>>> selectWhereIn({
    required String table,
    String columns = '*',
    required String filterColumn,
    required List<dynamic> filterValues,
  }) async {
    final tableDataSnapshot = List<Map<String, dynamic>>.from(
      _tables[table] ?? <Map<String, dynamic>>[],
    );

    if (shouldDelayOperations) {
      await completer?.future;
    }
    _methodCalls.add({
      'method': 'selectWhereIn',
      'table': table,
      'columns': columns,
      'filterColumn': filterColumn,
      'filterValues': List<dynamic>.from(filterValues),
    });

    if (shouldThrowOnSelectMultiple) {
      _throwConfiguredException(
        selectMultipleExceptionType,
        selectMultipleErrorMessage ?? 'Select failed',
      );
    }

    if (shouldReturnNullOnSelectMultiple) {
      return [];
    }

    final filteredData = tableDataSnapshot
        .where((row) => filterValues.contains(row[filterColumn]))
        .toList();
    return filteredData;
  }

  @override
  Future<List<Map<String, dynamic>>> selectPaginated({
    required String table,
    String columns = '*',
    required String filterColumn,
    required dynamic filterValue,
    required String orderColumn,
    bool ascending = false,
    required int rangeFrom,
    required int rangeTo,
  }) async {
    final tableDataSnapshot = List<Map<String, dynamic>>.from(
      _tables[table] ?? <Map<String, dynamic>>[],
    );

    if (shouldDelayOperations) {
      await completer?.future;
    }
    _methodCalls.add({
      'method': 'selectPaginated',
      'table': table,
      'columns': columns,
      'filterColumn': filterColumn,
      'filterValue': filterValue,
      'orderColumn': orderColumn,
      'ascending': ascending,
      'rangeFrom': rangeFrom,
      'rangeTo': rangeTo,
    });

    if (shouldThrowOnSelectPaginated) {
      _throwConfiguredException(
        selectPaginatedExceptionType,
        selectPaginatedErrorMessage ?? 'Select paginated failed',
      );
    }

    var filteredData = tableDataSnapshot
        .where((row) => row[filterColumn] == filterValue)
        .toList();

    filteredData.sort((a, b) {
      final aVal = a[orderColumn];
      final bVal = b[orderColumn];
      if (aVal is Comparable && bVal is Comparable) {
        return ascending ? aVal.compareTo(bVal) : bVal.compareTo(aVal);
      }
      return 0;
    });

    final from = rangeFrom.clamp(0, filteredData.length);
    final to = (rangeTo + 1).clamp(0, filteredData.length);
    return filteredData.sublist(from, to);
  }

  @override
  Stream<List<Map<String, dynamic>>> watchTable({
    required String table,
    required List<String> primaryKey,
  }) async* {
    _methodCalls.add({
      'method': 'watchTable',
      'table': table,
      'primaryKey': List<String>.from(primaryKey),
    });

    _throwOnWatchIfConfigured();
    final controller = _getOrCreateTableController(table);
    yield _cloneRows(_tables[table] ?? const []);
    yield* controller.stream;
  }

  @override
  Stream<List<Map<String, dynamic>>> watchTableFiltered({
    required String table,
    required List<String> primaryKey,
    required String filterColumn,
    required dynamic filterValue,
  }) async* {
    _methodCalls.add({
      'method': 'watchTableFiltered',
      'table': table,
      'primaryKey': List<String>.from(primaryKey),
      'filterColumn': filterColumn,
      'filterValue': filterValue,
    });

    _throwOnWatchIfConfigured();
    final controller = _getOrCreateTableController(table);
    List<Map<String, dynamic>> applyFilter(List<Map<String, dynamic>> rows) {
      return rows
          .where((row) => row[filterColumn] == filterValue)
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }

    yield applyFilter(_tables[table] ?? const []);
    yield* controller.stream.map(applyFilter);
  }

  @override
  Future<Map<String, dynamic>?> selectSingle({
    required String table,
    String columns = '*',
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    _methodCalls.add({
      'method': 'selectSingle',
      'table': table,
      'columns': columns,
      'filterColumn': filterColumn,
      'filterValue': filterValue,
    });

    if (shouldDelayOperations) {
      await completer?.future;
    }

    if (shouldThrowOnSelect) {
      _throwConfiguredException(
        selectExceptionType,
        selectErrorMessage ?? 'Select failed',
      );
    }

    if (shouldReturnNullOnSelect) {
      return null;
    }

    final tableData = _tables[table] ?? [];

    for (final row in tableData) {
      if (row[filterColumn] == filterValue) {
        return Map<String, dynamic>.from(row);
      }
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>> insert({
    required String table,
    required Map<String, dynamic> data,
  }) async {
    _methodCalls.add({
      'method': 'insert',
      'table': table,
      'data': Map<String, dynamic>.from(data),
    });

    if (shouldDelayOperations) {
      await completer?.future;
    }

    if (shouldThrowOnInsert) {
      _throwConfiguredException(
        insertExceptionType,
        insertErrorMessage ?? 'Insert failed',
      );
    }

    final tableData = _tables[table] ?? [];

    final insertData = Map<String, dynamic>.from(data);
    insertData['id'] = (_nextId++).toString();
    insertData['created_at'] = _clock.now().toIso8601String();
    insertData['updated_at'] = _clock.now().toIso8601String();

    tableData.add(insertData);
    _tables[table] = tableData;
    _emitTableData(table);

    return Map<String, dynamic>.from(insertData);
  }

  @override
  Future<void> upsert({
    required String table,
    required Map<String, dynamic> data,
    required String onConflict,
  }) async {
    _methodCalls.add({
      'method': 'upsert',
      'table': table,
      'data': Map<String, dynamic>.from(data),
      'onConflict': onConflict,
    });

    if (shouldDelayOperations) {
      await completer?.future;
    }

    if (shouldThrowOnUpsert) {
      _throwConfiguredException(
        upsertExceptionType,
        upsertErrorMessage ?? 'Upsert failed',
      );
    }

    final conflictColumns = onConflict
        .split(',')
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty);

    final tableData = _tables[table] ?? [];
    final existingIndex = tableData.indexWhere((row) {
      return conflictColumns.every((col) => row[col] == data[col]);
    });

    final upsertData = Map<String, dynamic>.from(data);
    upsertData['updated_at'] = _clock.now().toIso8601String();

    if (existingIndex >= 0) {
      upsertData['created_at'] = tableData[existingIndex]['created_at'];
      tableData[existingIndex] = upsertData;
    } else {
      upsertData['id'] ??= (_nextId++).toString();
      upsertData['created_at'] = _clock.now().toIso8601String();
      tableData.add(upsertData);
    }
    _tables[table] = tableData;
    _emitTableData(table);
  }

  @override
  Future<Map<String, dynamic>> update({
    required String table,
    required Map<String, dynamic> data,
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    _methodCalls.add({
      'method': 'update',
      'table': table,
      'data': Map<String, dynamic>.from(data),
      'filterColumn': filterColumn,
      'filterValue': filterValue,
    });

    if (shouldDelayOperations) {
      await completer?.future;
    }

    if (shouldThrowOnUpdate) {
      _throwConfiguredException(
        updateExceptionType,
        updateErrorMessage ?? 'Update failed',
      );
    }

    final tableData = _tables[table] ?? [];

    for (int i = 0; i < tableData.length; i++) {
      if (tableData[i][filterColumn] == filterValue) {
        final updatedData = Map<String, dynamic>.from(tableData[i]);
        updatedData.addAll(data);
        updatedData['updated_at'] = _clock.now().toIso8601String();

        tableData[i] = updatedData;
        _tables[table] = tableData;
        _emitTableData(table);

        return Map<String, dynamic>.from(updatedData);
      }
    }

    throw ServerException(
      Trace.current(),
      Exception('Record not found for update'),
    );
  }

  @override
  Future<supabase.UserResponse> updateUser(
    supabase.UserAttributes userAttributes,
  ) async {
    _methodCalls.add({
      'method': 'updateUser',
      'userAttributes': userAttributes,
    });

    if (shouldThrowOnUpdate) {
      _throwConfiguredException(
        updateExceptionType,
        updateErrorMessage ?? 'Update failed',
      );
    }
    if (userAttributes.email != null) {
      _currentUser = _currentUser?.copyWith(email: userAttributes.email);
    }
    if (userAttributes.password != null) {
      _currentUser = _currentUser?.copyWith(
        userMetadata: {'password': userAttributes.password},
      );
    }
    return FakeUserResponse(user: _currentUser);
  }

  @override
  Future<void> delete({
    required String table,
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    if (shouldDelayOperations) {
      await completer?.future;
    }

    _methodCalls.add({
      'method': 'delete',
      'table': table,
      'filterColumn': filterColumn,
      'filterValue': filterValue,
    });

    if (shouldThrowOnDelete) {
      _throwConfiguredException(
        deleteExceptionType,
        deleteErrorMessage ?? 'Delete failed',
      );
    }

    final tableData = _tables[table] ?? [];

    final filteredData = tableData
        .where((row) => row[filterColumn] != filterValue)
        .toList();
    _tables[table] = filteredData;
    _emitTableData(table);
  }

  @override
  Future<void> deleteMatch({
    required String table,
    required Map<String, dynamic> filters,
  }) async {
    _methodCalls.add({
      'method': 'deleteMatch',
      'table': table,
      'filters': Map<String, dynamic>.from(filters),
    });

    if (shouldDelayOperations) {
      await completer?.future;
    }

    final errorBuilder = deleteMatchErrorBuilder;
    if (errorBuilder != null) {
      throw errorBuilder(table, filters);
    }

    if (shouldThrowOnDeleteMatch) {
      _throwConfiguredException(
        deleteMatchExceptionType,
        deleteMatchErrorMessage ?? 'Delete match failed',
      );
    }

    final tableData = _tables[table] ?? [];
    _tables[table] = tableData
        .where(
          (row) =>
              !filters.entries.every((entry) => row[entry.key] == entry.value),
        )
        .toList();
    _emitTableData(table);
  }

  @override
  Future<T> rpc<T>(String functionName, {Map<String, dynamic>? params}) async {
    if (shouldDelayOperations) {
      await completer?.future;
    }

    _methodCalls.add({
      'method': 'rpc',
      'functionName': functionName,
      'params': params,
    });

    if (shouldThrowOnRpc) {
      _throwConfiguredException(
        rpcExceptionType,
        rpcErrorMessage ?? 'RPC failed',
      );
    }

    if (_rpcResponses.containsKey(functionName)) {
      return _rpcResponses[functionName] as T;
    }

    throw ServerException(
      Trace.current(),
      Exception('No RPC response configured for function: $functionName'),
    );
  }

  @override
  Future<List<Map<String, dynamic>>> selectAllProfessionalRoles() async {
    _methodCalls.add({'method': 'selectAllProfessionalRoles'});

    if (shouldThrowOnSelect) {
      _throwConfiguredException(
        selectExceptionType,
        selectErrorMessage ?? 'Select failed',
      );
    }

    if (shouldReturnNullOnSelect) {
      return [];
    }

    final tableData = _tables['professional_roles'] ?? [];
    return tableData;
  }

  @override
  List<String> getProjectPermissions(String projectId) {
    _methodCalls.add({
      'method': 'getProjectPermissions',
      'projectId': projectId,
    });
    return List<String>.from(_projectPermissions[projectId] ?? []);
  }

  @override
  bool hasProjectPermission(String projectId, String permissionKey) {
    _methodCalls.add({
      'method': 'hasProjectPermission',
      'projectId': projectId,
      'permissionKey': permissionKey,
    });
    return _projectPermissions[projectId]?.contains(permissionKey) ?? false;
  }

  @override
  Future<void> refreshSession() async {
    if (shouldDelayOperations) {
      await completer?.future;
    }

    _methodCalls.add({'method': 'refreshSession'});

    if (shouldThrowOnRefreshSession) {
      _throwConfiguredException(
        refreshSessionExceptionType,
        refreshSessionErrorMessage ?? 'Refresh session failed',
      );
    }
  }

  @override
  String? getInternalUserId() {
    _methodCalls.add({'method': 'getInternalUserId'});
    return _internalUserId;
  }

  @override
  Future<void> initialize() {
    // No need to implement this method, fake supabase wrapper does not need
    // to initialize any dependencies
    throw UnimplementedError();
  }

  FakeUser _createFakeUser(String email) {
    return FakeUser(
      id: 'fake-user-${email.hashCode}',
      email: email,
      createdAt: _clock.now().toIso8601String(),
    );
  }

  supabase.AuthResponse _createAuthResponse(supabase.User? user) {
    supabase.Session? session;
    if (user != null) {
      session = FakeSession(user: user);
    }
    return FakeAuthResponse(user: user, session: session);
  }

  supabase.AuthState _createAuthState(
    supabase.AuthChangeEvent event,
    supabase.User? user, {
    supabase.Session? session,
    supabase.SignOutReason? signOutReason,
  }) {
    var eventSession = session;
    if (eventSession == null && user != null) {
      eventSession = FakeSession(
        user: user,
        accessToken: 'fake-access-token-${_eventCount++}',
      );
    }
    final authState = FakeAuthState(
      event: event,
      session: eventSession,
      signOutReason: signOutReason,
    );
    _lastAuthState = authState;
    return authState;
  }

  void _throwOnWatchIfConfigured() {
    if (!shouldThrowOnWatch) return;
    _throwConfiguredException(
      watchExceptionType,
      watchErrorMessage ?? 'Watch failed',
    );
  }

  void _throwConfiguredException(
    SupabaseExceptionType? exceptionType,
    String message,
  ) {
    switch (exceptionType) {
      case SupabaseExceptionType.auth:
        throw supabase.AuthException(message, code: authErrorCode.toString());
      case SupabaseExceptionType.postgrest:
        throw supabase.PostgrestException(
          code: postgrestErrorCode.toString(),
          message: message,
        );
      case SupabaseExceptionType.socket:
        throw SocketException(message);
      case SupabaseExceptionType.network:
        throw NetworkException(Trace.current(), Exception(message));
      case SupabaseExceptionType.timeout:
        throw TimeoutException(message);
      case SupabaseExceptionType.type:
        throw TypeError();
      case SupabaseExceptionType.format:
        throw FormatException(message);
      default:
        throw ServerException(Trace.current(), Exception(message));
    }
  }

  StreamController<List<Map<String, dynamic>>> _getOrCreateTableController(
    String table,
  ) {
    return _tableDataControllers.putIfAbsent(
      table,
      () => StreamController<List<Map<String, dynamic>>>.broadcast(
        onCancel: () => _tableDataControllers.remove(table),
      ),
    );
  }

  void _emitTableData(String table) {
    final controller = _tableDataControllers[table];
    if (controller == null || controller.isClosed) {
      return;
    }
    if (shouldEmitStreamErrors) {
      try {
        _throwConfiguredException(
          streamExceptionType,
          'Stream error for table: $table',
        );
      } catch (e, st) {
        controller.addError(e, st);
      }
      if (shouldCloseStreamOnError) {
        controller.close();
      }
      return;
    }
    controller.add(_cloneRows(_tables[table] ?? const []));
  }

  List<Map<String, dynamic>> _cloneRows(List<Map<String, dynamic>> rows) {
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  /// Replaces all rows for [table] and emits the new state to any active stream listeners
  void addTableData(String table, List<Map<String, dynamic>> data) {
    _tables[table] = data;
    _emitTableData(table);
  }

  /// Clears all data for a specific table
  void clearTableData(String table) {
    _tables[table] = [];
    _emitTableData(table);
  }

  /// Clears all table data and the currently authenticated user
  void clearAllData() {
    final affectedTables = _tables.keys.toList();
    _tables.clear();
    _methodCalls.clear();
    _currentUser = null;
    for (final table in affectedTables) {
      _emitTableData(table);
    }
  }

  /// Returns a list of all method calls
  List<Map<String, dynamic>> getMethodCalls() => List.from(_methodCalls);

  /// Returns the last method call
  Map<String, dynamic>? getLastMethodCall() =>
      _methodCalls.isEmpty ? null : _methodCalls.last;

  /// Returns a list of all method calls for a given method name
  List<Map<String, dynamic>> getMethodCallsFor(String methodName) {
    return _methodCalls.where((call) => call['method'] == methodName).toList();
  }

  /// Clears all method calls
  void clearMethodCalls() {
    _methodCalls.clear();
  }

  /// Sets the response for a specific RPC function
  void setRpcResponse(String functionName, dynamic response) {
    _rpcResponses[functionName] = response;
  }

  /// Clears all RPC responses
  void clearRpcResponses() {
    _rpcResponses.clear();
  }

  /// Sets permissions for a specific project (for testing)
  void setProjectPermissions(String projectId, List<String> permissions) {
    _projectPermissions[projectId] = List<String>.from(permissions);
  }

  /// Clears permissions for a specific project (for testing)
  void clearProjectPermissions(String projectId) {
    _projectPermissions.remove(projectId);
  }

  /// Sets the internal user ID (for testing)
  void setInternalUserId(String? userId) {
    _internalUserId = userId;
  }

  /// Closes the auth state controller
  void dispose() {
    _authStateController.close();
    for (final controller in _tableDataControllers.values) {
      controller.close();
    }
    _tableDataControllers.clear();
  }

  /// Sets an auth stream error
  void setAuthStreamError(String errorMessage, {Exception? exception}) {
    exception ??= ServerException(Trace.current(), Exception(errorMessage));
    _authStateController.addError(exception);
  }

  /// Emits an auth state error
  void emitAuthStateError(String errorMessage) {
    setAuthStreamError(errorMessage);
  }

  /// Resets all fake configurations, clears data, and auth state
  void reset() {
    selectMatchGate = null;
    shouldThrowOnSignIn = false;
    shouldThrowOnSignUp = false;
    shouldThrowOnOtp = false;
    shouldThrowOnVerifyOtp = false;
    shouldThrowOnExchangeCode = false;
    shouldThrowOnSetSession = false;
    shouldThrowOnOAuth = false;
    shouldThrowOnIdToken = false;
    shouldThrowOnResetPassword = false;
    shouldThrowOnSignOut = false;
    shouldThrowAfterSignOutEndedSession = false;
    signOutGate = null;
    shouldFailReadSavedSession = false;
    shouldThrowOnRemoveSavedSession = false;
    savedSessionReadsAfterSignOutBeforeRemoval = 0;
    afterReadSavedSession = null;
    _savedSession = const SavedSessionAbsent();
    _savedSessionBeingRemoved = null;
    shouldThrowOnSelect = false;
    shouldThrowOnInsert = false;
    shouldThrowOnUpdate = false;
    shouldThrowOnSelectMultiple = false;
    shouldThrowOnSelectMatch = false;
    shouldThrowOnSelectPaginated = false;
    shouldThrowOnDelete = false;
    shouldThrowOnDeleteMatch = false;
    shouldThrowOnUpsert = false;
    shouldThrowOnRpc = false;
    shouldThrowOnRefreshSession = false;

    signInErrorMessage = null;
    exchangeCodeErrorMessage = null;
    exchangeCodeFailure = null;
    setSessionErrorMessage = null;
    oAuthErrorMessage = null;
    idTokenErrorMessage = null;
    signUpErrorMessage = null;
    otpErrorMessage = null;
    verifyOtpErrorMessage = null;
    resetPasswordErrorMessage = null;
    signOutErrorMessage = null;
    selectErrorMessage = null;
    selectMatchErrorMessage = null;
    selectPaginatedErrorMessage = null;
    insertErrorMessage = null;
    updateErrorMessage = null;
    deleteErrorMessage = null;
    deleteMatchErrorMessage = null;
    upsertErrorMessage = null;
    rpcErrorMessage = null;
    refreshSessionErrorMessage = null;

    selectExceptionType = null;
    selectPaginatedExceptionType = null;
    selectMultipleExceptionType = null;
    selectMatchExceptionType = null;
    insertExceptionType = null;
    updateExceptionType = null;
    deleteExceptionType = null;
    deleteMatchExceptionType = null;
    deleteMatchErrorBuilder = null;
    upsertExceptionType = null;
    rpcExceptionType = null;
    refreshSessionExceptionType = null;
    postgrestErrorCode = null;

    shouldReturnNullUser = false;
    shouldReturnNullOnSelect = false;
    shouldReturnEmptyOnSelectMatch = false;

    shouldDelayOperations = false;
    completer = null;
    shouldThrowOnWatch = false;
    watchExceptionType = null;
    watchErrorMessage = null;
    shouldEmitStreamErrors = false;
    streamExceptionType = null;
    shouldCloseStreamOnError = false;
    shouldReturnUser = false;
    shouldThrowOnGetUserProfile = false;
    _nextId = 1;

    _projectPermissions.clear();
    _internalUserId = null;
    // ignore: no_direct_instantiation, reason: in-memory state owned by this wrapper, not a service
    _freshSignInMarks = FreshSignInMarks();

    clearAllData();
    clearMethodCalls();
    clearRpcResponses();
  }
}
