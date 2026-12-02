import 'dart:convert';

import 'package:construculator/libraries/config/testing/fake_env_loader.dart';
import 'package:construculator/libraries/secure_storage/testing/fake_secure_storage_wrapper.dart';
import 'package:construculator/libraries/supabase/supabase_wrapper_impl.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const testSessionKey = 'sb-testproject-auth-token';
const testAccessToken = 'access-token-1';
const testRefreshToken = 'refresh-token-1';
const testUserId = 'user-1';

Map<String, dynamic> sessionJson({
  String accessToken = testAccessToken,
  String refreshToken = testRefreshToken,
}) => {
  'access_token': accessToken,
  'token_type': 'bearer',
  'expires_in': 3600,
  'expires_at': 4102444800,
  'refresh_token': refreshToken,
  'user': {
    'id': testUserId,
    'aud': 'authenticated',
    'email': 'user@example.com',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
    'created_at': '2026-01-01T00:00:00Z',
  },
};

http.Response jsonResponse(int status, [Object? body]) =>
    // ignore: no_direct_instantiation, reason: http.Response is the fake auth server's reply type
    http.Response(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

String _accessTokenExpiringAt(int expiresAt) {
  String part(Map<String, Object?> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return [
    part({'alg': 'HS256', 'typ': 'JWT'}),
    part({'sub': testUserId, 'exp': expiresAt, 'iat': 1767225600}),
    part({'signature': 'unchecked'}),
  ].join('.');
}

/// An access token that has not expired, with the claims Supabase reads.
String validAccessToken() => _accessTokenExpiringAt(4102444800);

/// An access token whose expiry is long past.
String expiredAccessToken() => _accessTokenExpiringAt(1000);

/// A fake auth server that signs every request in as [testUserId], unless
/// [respond] answers the request itself.
MockClient authServer({
  Future<http.Response?> Function(http.Request request)? respond,
}) =>
    // ignore: no_direct_instantiation, reason: MockClient is package:http's own fake network for tests
    MockClient((request) async {
      final custom = await respond?.call(request);
      if (custom != null) return custom;
      if (request.url.path.endsWith('/logout')) return jsonResponse(204);
      return jsonResponse(200, sessionJson());
    });

/// Replaces the shared preferences that Supabase's PKCE storage reads with
/// [values], so each test starts from a known state.
void seedPreferences([Map<String, Object> values = const {}]) =>
    SharedPreferences.setMockInitialValues(values);

SupabaseWrapperImpl buildWrapper(
  FakeSecureStorageWrapper secure,
  http.Client httpClient,
) {
  final env = FakeEnvLoader()
    ..setEnvVar('SUPABASE_URL', 'https://testproject.supabase.co')
    ..setEnvVar('SUPABASE_ANON_KEY', 'publishable-key');
  // ignore: no_direct_instantiation, reason: the wiring under test lives in this constructor and initialize()
  return SupabaseWrapperImpl(
    envLoader: env,
    secureStorage: secure,
    httpClient: httpClient,
  );
}
