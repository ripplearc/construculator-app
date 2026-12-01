// coverage:ignore-file
import 'dart:async';

import 'package:construculator/libraries/auth/check/interfaces/sign_in_screen_navigator.dart';

/// [SignInScreenNavigator] for tests that records each call.
class FakeSignInScreenNavigator implements SignInScreenNavigator {
  /// How many times [show] was called.
  int showCount = 0;

  /// When set, [show] does not complete until this completer does.
  Completer<void>? gate;

  /// When set, [show] throws this error.
  Object? error;

  /// Runs at the start of [show], so a test can look at what is still
  /// standing while the screen is being shown.
  void Function()? onShow;

  @override
  Future<void> show() async {
    showCount++;
    onShow?.call();
    final failure = error;
    if (failure != null) throw failure;
    await gate?.future;
  }
}
