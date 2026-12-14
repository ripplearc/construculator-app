import 'package:construculator/libraries/auth/check/router_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/router/routes/auth_routes.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the sign-in screen through the router and completes '
      'after the frame', (tester) async {
    final router = FakeAppRouter();
    // ignore: no_direct_instantiation, reason: the class under test is built from its fake router
    final navigator = RouterSignInScreenNavigator(router: () => router);
    await tester.pumpWidget(const SizedBox());
    var isShown = false;

    final shown = navigator.show().then((_) => isShown = true);

    expect(router.navigationHistory, [RouteCall(fullLoginRoute, null)]);
    expect(isShown, isFalse);
    await tester.pump();
    await shown;
    expect(isShown, isTrue);
  });
}
