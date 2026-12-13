import 'package:construculator/libraries/auth/sign_in_links/sign_in_link_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher _refusedBecause(String reason) => isA<SignInLinkRefused>().having(
  (refused) => refused.reason,
  'reason',
  reason,
);

Matcher _acceptedWith(String code) => isA<SignInLinkCode>().having(
  (accepted) => accepted.code,
  'code',
  code,
);

void main() {
  group('SignInLinkParser', () {
    late SignInLinkParser parser;

    setUp(() {
      // ignore: no_direct_instantiation, reason: the parser under test is built by hand
      parser = SignInLinkParser();
    });

    SignInLinkReading read(String link) => parser.read(Uri.parse(link));

    group('a link with a PKCE code', () {
      test('is accepted with its code', () {
        final reading = read('construculator://login-callback?code=abc123');

        expect(reading, _acceptedWith('abc123'));
      });

      test('is accepted when the code is in the fragment', () {
        final reading = read('construculator://login-callback#code=abc123');

        expect(reading, _acceptedWith('abc123'));
      });

      test('keeps the code exactly as sent', () {
        final reading = read('construculator://login-callback?code=a%2Fb-c_d');

        expect(reading, _acceptedWith('a/b-c_d'));
      });
    });

    group('a link with an access token', () {
      for (final link in {
        'a magic link':
            'construculator://cb#access_token=t&refresh_token=r&expires_in=3600&token_type=bearer&type=magiclink',
        'a sign-up confirmation link':
            'construculator://cb#access_token=t&refresh_token=r&expires_in=3600&token_type=bearer&type=signup',
        'a password recovery link':
            'construculator://cb#access_token=t&refresh_token=r&expires_in=3600&token_type=bearer&type=recovery',
        'an invite link':
            'construculator://cb#access_token=t&refresh_token=r&expires_in=3600&token_type=bearer&type=invite',
        'an email change link':
            'construculator://cb#access_token=t&refresh_token=r&expires_in=3600&token_type=bearer&type=email_change',
        'a link with the token in the query':
            'construculator://cb?access_token=t&refresh_token=r',
      }.entries) {
        test('${link.key} is refused', () {
          expect(
            read(link.value),
            _refusedBecause('the link carries an access token'),
          );
        });
      }

      test('is refused even when it also has a code', () {
        expect(
          read('construculator://cb?code=abc123#access_token=t'),
          _refusedBecause('the link carries an access token'),
        );
      });
    });

    group('a link that reports an error', () {
      for (final parameter in ['error', 'error_code', 'error_description']) {
        test('with $parameter is refused', () {
          expect(
            read('construculator://cb?$parameter=x'),
            _refusedBecause('the link reports an error'),
          );
        });
      }

      test('is refused even when it also has a code', () {
        expect(
          read('construculator://cb?code=abc123&error=access_denied'),
          _refusedBecause('the link reports an error'),
        );
      });
    });

    test('a link with an empty code is refused', () {
      expect(
        read('construculator://cb?code='),
        _refusedBecause('the link carries no code'),
      );
    });

    test(
      'a link with a code and a fragment that cannot be read is refused',
      () {
        expect(
          read('construculator://cb?code=abc123#%E0%A4%A'),
          _refusedBecause('the link could not be read'),
        );
      },
    );

    test('a link with a code and a query that cannot be read is refused', () {
      expect(
        read('construculator://cb?x=%E0%A4%A#code=abc123'),
        _refusedBecause('the link could not be read'),
      );
    });

    test(
      'a link whose only query cannot be read and names a code is refused',
      () {
        expect(
          read('construculator://cb?code=%E0%A4%A'),
          _refusedBecause('the link could not be read'),
        );
      },
    );

    test(
      'a link with an access token and a query that cannot be read is refused',
      () {
        expect(
          read('construculator://cb?access_token=t&x=%E0%A4%A'),
          _refusedBecause('the link could not be read'),
        );
      },
    );

    group('a link that is not about signing in', () {
      for (final link in [
        'construculator://projects/42',
        'https://example.com/path?utm_source=mail',
        'construculator://cb',
        'construculator://projects/1#%E0%A4%A',
      ]) {
        test('$link is not a sign-in link', () {
          expect(read(link), isA<NotASignInLink>());
        });
      }
    });
  });
}
