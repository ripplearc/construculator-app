import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/app_links/testing/fake_app_links_wrapper.dart';
import 'package:construculator/libraries/auth/sign_in_links/sign_in_link_module.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';

class _RootModule extends Module {
  final AppBootstrap appBootstrap;

  _RootModule(this.appBootstrap);

  @override
  List<Module> get imports => [SignInLinkModule(appBootstrap)];
}

void main() {
  group('SignInLinkModule', () {
    late FakeAppLinksWrapper appLinks;
    late FakeSupabaseWrapper supabaseWrapper;

    setUp(() {
      // ignore: no_direct_instantiation, reason: the fakes handed to the module are built by hand
      appLinks = FakeAppLinksWrapper();
      // ignore: no_direct_instantiation, reason: the fakes handed to the module are built by hand
      supabaseWrapper = FakeSupabaseWrapper(clock: FakeClockImpl());
      Modular.init(
        // ignore: no_direct_instantiation, reason: the module under test is imported by a minimal root, as AppModule does
        _RootModule(
          FakeAppBootstrapFactory.create(
            appLinksWrapper: appLinks,
            supabaseWrapper: supabaseWrapper,
          ),
        ),
      );
      addTearDown(Modular.destroy);
      addTearDown(appLinks.dispose);
    });

    test(
      'listens from the moment the module starts, so a link that opens the app signs the phone in',
      () async {
        expect(appLinks.hasListener, isTrue);
        final signedIn = supabaseWrapper.onAuthStateChange.first;

        appLinks.open(Uri.parse('construculator://login-callback?code=abc123'));

        final event = await signedIn;
        expect(supabaseWrapper.isAuthenticated, isTrue);
        expect(await supabaseWrapper.claimFreshSignIn(event), isNotNull);
      },
    );
  });
}
