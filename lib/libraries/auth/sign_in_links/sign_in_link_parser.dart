import 'package:flutter/services.dart' show appFlavor;

/// What the app does with a link it was opened with.
sealed class SignInLinkReading {
  /// Creates a reading. Only the subclasses below call it.
  const SignInLinkReading();
}

/// A link that finishes a sign-in this phone requested. [code] is the PKCE
/// code to swap for a session.
final class SignInLinkCode extends SignInLinkReading {
  /// The PKCE code the link carries.
  final String code;

  /// Creates the reading of a link that carries [code].
  const SignInLinkCode(this.code);
}

/// A link that must not sign the phone in, and the reason.
final class SignInLinkRefused extends SignInLinkReading {
  /// Why the link was refused, safe to log: it never contains the link.
  final String reason;

  /// Creates the reading of a refused link.
  const SignInLinkRefused(this.reason);
}

/// A link that has nothing to do with signing in.
final class NotASignInLink extends SignInLinkReading {
  /// Creates the reading of an unrelated link.
  const NotASignInLink();
}

/// Decides whether a link may sign the phone in.
///
/// Only a link with a PKCE code that arrives on the sign-in callback
/// (`<callbackScheme>://login-callback`) is accepted. Whether the code belongs to
/// a request this phone started is settled when the code is swapped, because
/// the code verifier is kept by Supabase. A link that carries an `access_token`
/// is always refused: Supabase would accept its tokens and sign the phone in to
/// whoever the link was made for.
class SignInLinkParser {
  final String? _flavor;

  /// Creates a parser for the build flavor the app was built with.
  const SignInLinkParser({this._flavor = appFlavor});

  /// The scheme this build registers on Android and iOS for sign-in links.
  String get callbackScheme => callbackSchemeFor(_flavor);

  /// The sign-in link scheme of [flavor].
  ///
  /// Each flavor has its own, so that installed flavors do not take each
  /// other's links. A build without a flavor uses the prod scheme.
  static String callbackSchemeFor(String? flavor) => switch (flavor) {
    'fishfood' => 'construculator-fishfood',
    'dogfood' => 'construculator-dogfood',
    _ => 'construculator',
  };

  /// The host of the sign-in callback link.
  static const callbackHost = 'login-callback';

  /// The sign-in callback link of this build, without a code. A request for a
  /// sign-in email sends exactly this text as its redirect URL, because
  /// Supabase compares it with the redirect allow list of the project.
  String get callbackLink => '$callbackScheme://$callbackHost';

  static const _signInParameters = {
    'code',
    'access_token',
    'error',
    'error_code',
    'error_description',
  };

  /// Reads [link].
  SignInLinkReading read(Uri link) {
    final fragment = _tryRead(() => Uri.splitQueryString(link.fragment));
    final query = _tryRead(() => link.queryParameters);
    final unreadableParts = [
      if (fragment == null) link.fragment,
      if (query == null) link.query,
    ];
    if (unreadableParts.any(_namesASignInParameter)) {
      return const SignInLinkRefused('the link could not be read');
    }
    final parameters = {...?fragment, ...?query};
    if (!parameters.keys.any(_signInParameters.contains)) {
      return const NotASignInLink();
    }
    if (fragment == null || query == null) {
      return const SignInLinkRefused('the link could not be read');
    }
    if (parameters.containsKey('access_token')) {
      return const SignInLinkRefused('the link carries an access token');
    }
    if (parameters.containsKey('error') ||
        parameters.containsKey('error_code') ||
        parameters.containsKey('error_description')) {
      return const SignInLinkRefused('the link reports an error');
    }
    final code = parameters['code'] ?? '';
    if (code.isEmpty) {
      return const SignInLinkRefused('the link carries no code');
    }
    if (!_isCallback(link)) {
      return const SignInLinkRefused('the link is not the sign-in callback');
    }
    return SignInLinkCode(code);
  }

  bool _namesASignInParameter(String rawPart) => rawPart
      .split('&')
      .map((pair) => pair.split('=').first)
      .any(_signInParameters.contains);

  bool _isCallback(Uri link) =>
      link.scheme == callbackScheme &&
      link.authority == callbackHost &&
      (link.path.isEmpty || link.path == '/');

  Map<String, String>? _tryRead(Map<String, String> Function() read) {
    try {
      return read();
    } on FormatException {
      return null;
    }
  }
}
