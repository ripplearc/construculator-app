import 'package:construculator/libraries/auth/check/interfaces/sign_in_screen_navigator.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/auth_routes.dart';
import 'package:flutter/scheduler.dart';

/// [SignInScreenNavigator] that clears the router's stack down to the sign-in
/// route and waits for the frame that shows it.
class RouterSignInScreenNavigator implements SignInScreenNavigator {
  final AppRouter Function() _router;

  /// A navigator that looks the router up each time it shows the screen, so it
  /// never keeps one that was removed.
  RouterSignInScreenNavigator({required this._router});

  @override
  Future<void> show() {
    _router().navigate(fullLoginRoute);
    return SchedulerBinding.instance.endOfFrame;
  }
}
