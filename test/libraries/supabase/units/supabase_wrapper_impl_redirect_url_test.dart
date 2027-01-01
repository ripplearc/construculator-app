import 'package:construculator/libraries/secure_storage/testing/fake_secure_storage_wrapper.dart';
import 'package:construculator/libraries/supabase/supabase_wrapper_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../helpers/supabase_wrapper_impl_harness.dart';

const _email = 'user@example.com';
const _callbackLink = 'construculator-fishfood://login-callback';

void main() {
  group('SupabaseWrapperImpl redirect URL', () {
    late List<http.Request> requests;
    late SupabaseWrapperImpl wrapper;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      seedPreferences();
      requests = [];
      wrapper = buildWrapper(
        FakeSecureStorageWrapper(),
        authServer(
          respond: (request) async {
            requests.add(request);
            return null;
          },
        ),
      );
      await wrapper.initialize();
    });

    tearDown(() => supabase.Supabase.instance.dispose());

    Map<String, String> queryOfRequestTo(String endpoint) => requests
        .singleWhere((request) => request.url.path.endsWith(endpoint))
        .url
        .queryParameters;

    final emailRequests =
        <String, Future<void> Function(SupabaseWrapperImpl, String?)>{
          '/signup': (wrapper, redirectTo) => wrapper.signUp(
            email: _email,
            password: 'pw',
            redirectTo: redirectTo,
          ),
          '/otp': (wrapper, redirectTo) =>
              wrapper.signInWithOtp(email: _email, redirectTo: redirectTo),
          '/recover': (wrapper, redirectTo) =>
              wrapper.resetPasswordForEmail(_email, redirectTo: redirectTo),
        };

    for (final MapEntry(key: endpoint, value: send) in emailRequests.entries) {
      test('$endpoint is sent the redirect URL unchanged', () async {
        await send(wrapper, _callbackLink);

        expect(queryOfRequestTo(endpoint)['redirect_to'], _callbackLink);
      });

      test('$endpoint is sent no redirect URL when none is given', () async {
        await send(wrapper, null);

        expect(queryOfRequestTo(endpoint).containsKey('redirect_to'), isFalse);
      });
    }

    test('a one-time code to a phone is sent no redirect URL', () async {
      await wrapper.signInWithOtp(
        phone: '+1234567890',
        redirectTo: _callbackLink,
      );

      expect(queryOfRequestTo('/otp').containsKey('redirect_to'), isFalse);
    });
  });
}
