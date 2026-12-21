import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/router/routes/auth_routes.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// Guard that ensures the user is authenticated before allowing access to a route.
/// Use this guard on routes that requires that the user is authenticated.
///
/// It waits for the sign-in check to finish, so a route never builds before the
/// session module holds the signed-in user's objects. On a restart the stored
/// session is there at once, and the check finishes a little later.
class AuthGuard extends RouteGuard {
  final AuthManager Function() _getAuthManager;
  AuthGuard(this._getAuthManager) : super(redirectTo: fullLoginRoute);

  @override
  Future<bool> canActivate(String path, ModularRoute router) {
    return _getAuthManager().isAuthenticatedOnceChecked();
  }
}
