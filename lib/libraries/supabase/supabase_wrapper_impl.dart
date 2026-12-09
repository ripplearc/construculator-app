// coverage:ignore-file
import 'dart:async';
import 'package:construculator/libraries/config/interfaces/env_loader.dart';
import 'package:construculator/libraries/errors/exceptions.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/secure_storage/interfaces/secure_storage_wrapper.dart';
import 'package:construculator/libraries/secure_storage/stale_secure_storage_service.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/prefixed_preferences.dart';
import 'package:construculator/libraries/storage/shared_pref_device_space_service.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:construculator/libraries/supabase/fresh_sign_in/fresh_sign_in_marks.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/secure_session_local_storage.dart';
import 'package:construculator/libraries/supabase/unreadable_session_reporter.dart';
import 'package:construculator/libraries/supabase/utils/jwt_parser.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:stack_trace/stack_trace.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// [SupabaseWrapper] backed by the Supabase client.
///
/// Supabase's own handling of sign-in links is turned off: `SignInLinkHandler`
/// receives the links, so that the fresh sign-in mark is set.
class SupabaseWrapperImpl implements SupabaseWrapper {
  late supabase.SupabaseClient _supabaseClient;
  late SecureSessionLocalStorage _sessionStorage;
  final EnvLoader _envLoader;
  final SecureStorageWrapper _secureStorage;
  final SentryWrapper _sentryWrapper;
  final DeviceSpaceStorageService _deviceSpaceStorage;
  final http.Client? _httpClient;
  // ignore: no_direct_instantiation, reason: in-memory state owned by this wrapper, not a service
  final _freshSignInMarks = FreshSignInMarks();
  static final _logger = AppLogger().tag('SupabaseWrapperImpl');

  /// The login session is kept in [secureStorage]. An unreadable saved session
  /// is reported through [sentryWrapper] while the wrapper starts, and the note
  /// of the last report is kept in [deviceSpaceStorage] (the device space of
  /// the storage library when omitted). [httpClient] stands in for the network
  /// in tests; production omits it.
  SupabaseWrapperImpl({
    required this._envLoader,
    required this._secureStorage,
    required this._sentryWrapper,
    DeviceSpaceStorageService? deviceSpaceStorage,
    this._httpClient,
  }) : _deviceSpaceStorage =
           deviceSpaceStorage ??
           SharedPrefDeviceSpaceService(
             preferences: PrefixedPreferences(
               prefix: SharedPrefDeviceSpaceService.keyPrefix,
             ),
           );

  Future<void> _reportSettled = Future.value();

  /// Completes when the report of an unreadable saved session, started by
  /// [initialize], has finished. [initialize] does not wait for it.
  @visibleForTesting
  Future<void> get reportSettled => _reportSettled;

  /// Starts Supabase with the secure session storage.
  ///
  /// The saved session is read before Supabase starts, because Supabase
  /// removes a saved session that has no access token while it starts, before
  /// the app listens. The report of an unreadable session is not awaited, so
  /// a slow or failing Sentry cannot hold up start-up.
  @override
  Future<void> initialize() async {
    final supabaseUrl = _envLoader.get('SUPABASE_URL');
    final supabaseAnonKey = _envLoader.get('SUPABASE_ANON_KEY');
    if (supabaseUrl != null && supabaseAnonKey != null) {
      final persistSessionKey = SecureSessionLocalStorage.persistSessionKeyFor(
        supabaseUrl,
      );
      final secureStorageIsClean = await StaleSecureStorageService(
        secureStorage: _secureStorage,
      ).clearIfFreshInstall(earlierVersionKey: persistSessionKey);
      _sessionStorage = SecureSessionLocalStorage(
        secureStorage: _secureStorage,
        persistSessionKey: persistSessionKey,
        ignoreStoredSession: !secureStorageIsClean,
      );
      _reportSettled =
          UnreadableSessionReporter(
            sentryWrapper: _sentryWrapper,
            deviceSpaceStorage: _deviceSpaceStorage,
          ).reportIfUnreadable(
            await _sessionStorage.readSavedSession(),
            where: 'app start',
          );
      await supabase.Supabase.initialize(
        url: supabaseUrl,
        publishableKey: supabaseAnonKey,
        debug: _envLoader.get('DEBUG_MODE') == 'true',
        httpClient: _httpClient,
        authOptions: supabase.FlutterAuthClientOptions(
          detectSessionInUri: false,
          localStorage: _sessionStorage,
        ),
      );
      _supabaseClient = supabase.Supabase.instance.client;
      return;
    }
    throw ClientException(
      Trace.current(),
      'SUPABASE_URL and SUPABASE_ANON_KEY variables are required',
    );
  }

  @override
  Future<SavedSessionRead> readSavedSession() =>
      _sessionStorage.readSavedSession();

  @override
  Future<void> removeSavedSession() => _sessionStorage.removePersistedSession();

  @override
  Stream<supabase.AuthState> get onAuthStateChange =>
      _supabaseClient.auth.onAuthStateChange;

  @override
  supabase.User? get currentUser => _supabaseClient.auth.currentUser;

  @override
  supabase.Session? get currentSession => _supabaseClient.auth.currentSession;

  @override
  bool get isAuthenticated => _supabaseClient.auth.currentUser != null;

  @override
  Future<supabase.AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    return await _asSignInAttempt(
      () => _supabaseClient.auth.signInWithPassword(
        email: email,
        password: password,
      ),
    );
  }

  @override
  Future<supabase.AuthResponse> signUp({
    required String email,
    required String password,
  }) async {
    return await _asSignInAttempt(
      () => _supabaseClient.auth.signUp(email: email, password: password),
    );
  }

  @override
  Future<void> signInWithOtp({
    String? email,
    String? phone,
    bool shouldCreateUser = false,
  }) async {
    await _supabaseClient.auth.signInWithOtp(
      email: email,
      phone: phone,
      shouldCreateUser: shouldCreateUser,
    );
  }

  @override
  Future<supabase.AuthResponse> verifyOTP({
    String? email,
    String? phone,
    required String token,
    required supabase.OtpType type,
  }) async {
    return await _asSignInAttempt(
      () => _supabaseClient.auth.verifyOTP(
        email: email,
        phone: phone,
        token: token,
        type: type,
      ),
    );
  }

  @override
  Future<void> resetPasswordForEmail(String email, {String? redirectTo}) async {
    await _supabaseClient.auth.resetPasswordForEmail(
      email,
      redirectTo: redirectTo,
    );
  }

  @override
  Future<supabase.AuthSessionUrlResponse> exchangeCodeForSession(
    String authCode,
  ) => _runAttempt(
    () => _supabaseClient.auth.exchangeCodeForSession(authCode),
    (attempt, response) => attempt.finish(userId: response.session.user.id),
  );

  @override
  Future<supabase.AuthResponse> setSession(
    String refreshToken, {
    String? accessToken,
  }) => _runAttempt(
    () =>
        _supabaseClient.auth.setSession(refreshToken, accessToken: accessToken),
    (attempt, response) {
      final session = response.session;
      if (session != null && session.accessToken == accessToken) {
        attempt.finish(userId: session.user.id);
      } else {
        attempt.discard();
      }
    },
  );

  @override
  Future<bool> signInWithOAuth(
    supabase.OAuthProvider provider, {
    String? redirectTo,
  }) => _supabaseClient.auth.signInWithOAuth(provider, redirectTo: redirectTo);

  @override
  Future<supabase.AuthResponse> signInWithIdToken({
    required supabase.OAuthProvider provider,
    required String idToken,
    String? accessToken,
    String? nonce,
  }) => _asSignInAttempt(
    () => _supabaseClient.auth.signInWithIdToken(
      provider: provider,
      idToken: idToken,
      accessToken: accessToken,
      nonce: nonce,
    ),
  );

  @override
  Future<FreshSignInClaim?> claimFreshSignIn(supabase.AuthState event) =>
      _freshSignInMarks.claim(event);

  @override
  Future<void> signOut() async {
    await _supabaseClient.auth.signOut();
  }

  @override
  Future<List<Map<String, dynamic>>> select({
    required String table,
    String columns = '*',
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    return await _supabaseClient
        .from(table)
        .select(columns)
        .eq(filterColumn, filterValue);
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
    var query = _supabaseClient
        .from(table)
        .select(columns)
        .match(filters.cast<String, Object>())
        .retry(enabled: retry);
    if (orderBy != null) {
      final ordered = query.order(orderBy, ascending: ascending);
      return limit != null ? await ordered.limit(limit) : await ordered;
    }
    return limit != null ? await query.limit(limit) : await query;
  }

  @override
  Future<List<Map<String, dynamic>>> selectWhereIn({
    required String table,
    String columns = '*',
    required String filterColumn,
    required List<dynamic> filterValues,
  }) async {
    return await _supabaseClient
        .from(table)
        .select(columns)
        .inFilter(filterColumn, filterValues);
  }

  @override
  Future<Map<String, dynamic>?> selectSingle({
    required String table,
    String columns = '*',
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    return await _supabaseClient
        .from(table)
        .select(columns)
        .eq(filterColumn, filterValue)
        .maybeSingle();
  }

  @override
  Future<List<Map<String, dynamic>>> selectAllProfessionalRoles() async {
    return await _supabaseClient.from('professional_roles').select('*');
  }

  @override
  Future<Map<String, dynamic>> insert({
    required String table,
    required Map<String, dynamic> data,
  }) async {
    return await _supabaseClient.from(table).insert(data).select().single();
  }

  @override
  Future<void> upsert({
    required String table,
    required Map<String, dynamic> data,
    required String onConflict,
  }) async {
    await _supabaseClient.from(table).upsert(data, onConflict: onConflict);
  }

  @override
  Future<Map<String, dynamic>> update({
    required String table,
    required Map<String, dynamic> data,
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    return await _supabaseClient
        .from(table)
        .update(data)
        .eq(filterColumn, filterValue)
        .select()
        .single();
  }

  @override
  Future<supabase.UserResponse> updateUser(
    supabase.UserAttributes userAttributes,
  ) async {
    return await _supabaseClient.auth.updateUser(userAttributes);
  }

  @override
  Future<void> delete({
    required String table,
    required String filterColumn,
    required dynamic filterValue,
  }) async {
    await _supabaseClient.from(table).delete().eq(filterColumn, filterValue);
  }

  @override
  Future<void> deleteMatch({
    required String table,
    required Map<String, dynamic> filters,
  }) async {
    await _supabaseClient
        .from(table)
        .delete()
        .match(filters.cast<String, Object>());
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
    return await _supabaseClient
        .from(table)
        .select(columns)
        .eq(filterColumn, filterValue)
        .order(orderColumn, ascending: ascending)
        .range(rangeFrom, rangeTo);
  }

  @override
  Stream<List<Map<String, dynamic>>> watchTable({
    required String table,
    required List<String> primaryKey,
  }) {
    return _supabaseClient.from(table).stream(primaryKey: primaryKey);
  }

  @override
  Stream<List<Map<String, dynamic>>> watchTableFiltered({
    required String table,
    required List<String> primaryKey,
    required String filterColumn,
    required dynamic filterValue,
  }) {
    return _supabaseClient
        .from(table)
        .stream(primaryKey: primaryKey)
        .eq(filterColumn, filterValue);
  }

  @override
  Future<T> rpc<T>(String functionName, {Map<String, dynamic>? params}) async {
    return await _supabaseClient.rpc(functionName, params: params);
  }

  @override
  List<String> getProjectPermissions(String projectId) {
    final session = _supabaseClient.auth.currentSession;
    if (session == null) return [];

    final payload = JwtParser.parsePayload(session.accessToken);
    if (payload == null) {
      _logger.warning(
        'Failed to get project permissions for $projectId: JWT parsing failed',
      );
      return [];
    }

    final appMetadata = payload['app_metadata'];
    if (appMetadata is! Map<String, dynamic>) {
      if (appMetadata != null) {
        _logger.warning(
          'Invalid JWT structure: app_metadata is not a Map, got ${appMetadata.runtimeType}',
        );
      }
      return [];
    }

    final projectsRaw = appMetadata['projects'];
    if (projectsRaw is! Map<String, dynamic>) {
      if (projectsRaw != null) {
        _logger.warning(
          'Invalid JWT structure: projects is not a Map, got ${projectsRaw.runtimeType}',
        );
      }
      return [];
    }

    final permissionsRaw = projectsRaw[projectId];
    if (permissionsRaw is! List) {
      if (permissionsRaw != null) {
        _logger.warning(
          'Invalid JWT structure: permissions for project $projectId is not a List, got ${permissionsRaw.runtimeType}',
        );
      }
      return [];
    }

    final permissions = permissionsRaw.whereType<String>().toList();
    final droppedCount = permissionsRaw.length - permissions.length;
    if (droppedCount > 0) {
      _logger.warning(
        'Dropped $droppedCount non-String permission entries from JWT for project $projectId',
      );
    }

    return permissions;
  }

  @override
  bool hasProjectPermission(String projectId, String permissionKey) {
    return getProjectPermissions(projectId).contains(permissionKey);
  }

  @override
  Future<void> refreshSession() async {
    await _supabaseClient.auth.refreshSession();
  }

  @override
  String? getInternalUserId() {
    final session = _supabaseClient.auth.currentSession;
    if (session == null) return null;

    final payload = JwtParser.parsePayload(session.accessToken);
    if (payload == null) {
      _logger.warning('Failed to get internal user ID: JWT parsing failed');
      return null;
    }

    final appMetadata = payload['app_metadata'];
    if (appMetadata is! Map<String, dynamic>) {
      if (appMetadata != null) {
        _logger.warning(
          'Invalid JWT structure: app_metadata is not a Map, got ${appMetadata.runtimeType}',
        );
      }
      return null;
    }

    final userId = appMetadata['internal_user_id'];
    if (userId is String) return userId;

    if (userId != null) {
      _logger.warning(
        'Invalid JWT structure: internal_user_id is not a String, got ${userId.runtimeType}',
      );
    }

    return null;
  }

  Future<supabase.AuthResponse> _asSignInAttempt(
    Future<supabase.AuthResponse> Function() signIn,
  ) => _runAttempt(signIn, (attempt, response) {
    final userId = response.session?.user.id;
    if (userId == null) {
      attempt.discard();
    } else {
      attempt.finish(userId: userId);
    }
  });

  Future<T> _runAttempt<T>(
    Future<T> Function() call,
    void Function(FreshSignInAttempt attempt, T result) endAttempt,
  ) async {
    final attempt = _freshSignInMarks.begin();
    try {
      final result = await call();
      endAttempt(attempt, result);
      return result;
    } on Object {
      attempt.discard();
      rethrow;
    }
  }
}
