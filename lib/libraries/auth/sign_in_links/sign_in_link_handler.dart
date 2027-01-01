import 'dart:async';

import 'package:construculator/libraries/app_links/interfaces/app_links_wrapper.dart';
import 'package:construculator/libraries/auth/sign_in_links/sign_in_link_parser.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Signs the phone in from the sign-in links the app is opened with.
///
/// By convention this class is the only listener of [AppLinksWrapper.links].
/// Every sign-in it makes goes through
/// [SupabaseWrapper.exchangeCodeForSession], which sets the fresh sign-in
/// mark.
/// A link is accepted only when [SignInLinkParser] allows it, and Supabase
/// then accepts its code only when this phone made the request: a link
/// requested on another device finds no code verifier and is refused.
///
/// Call [start] once, before anything else could listen to links, and
/// [dispose] when the app no longer needs it.
class SignInLinkHandler implements Disposable {
  final AppLinksWrapper _appLinks;
  final SupabaseWrapper _supabaseWrapper;
  final SignInLinkParser _parser;
  final _logger = AppLogger().tag('SignInLinkHandler');
  StreamSubscription<Uri>? _subscription;

  /// Creates a handler that reads links from [appLinks] and signs in through
  /// [supabaseWrapper].
  SignInLinkHandler({
    required this._appLinks,
    required this._supabaseWrapper,
    this._parser = const SignInLinkParser(),
  });

  /// Starts listening to links, including the one that started the app.
  /// Calling it again does nothing.
  void start() {
    _subscription ??= _appLinks.links.listen(
      (link) => unawaited(handle(link)),
      onError: (Object error, StackTrace stackTrace) =>
          _logger.error('Receiving a link failed', error, stackTrace),
    );
  }

  /// Signs in with [link] when it may sign the phone in, and ignores or
  /// refuses it otherwise. Never throws, whatever Supabase answers.
  Future<void> handle(Uri link) async {
    switch (_parser.read(link)) {
      case SignInLinkCode(:final code):
        await _signInWith(code);
      case SignInLinkRefused(:final reason):
        _logger.warning('Refused a link: $reason');
      case NotASignInLink():
        break;
    }
  }

  /// Stops listening to links.
  @override
  void dispose() {
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
  }

  Future<void> _signInWith(String code) async {
    try {
      await _supabaseWrapper.exchangeCodeForSession(code);
      // TODO: [CA-1744] Open the right screen after a link signed the user in.
      // https://ripplearc.youtrack.cloud/issue/CA-1744
    } on supabase.AuthException catch (error) {
      _logger.warning('Supabase refused a sign-in link: ${error.runtimeType}');
    } on Object catch (error, stackTrace) {
      _logger.error('Signing in from a link failed', error, stackTrace);
    }
  }
}
