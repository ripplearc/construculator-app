import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/auth/sign_in_links/sign_in_link_handler.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/supabase_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// Starts the sign-in link handler when the app starts.
///
/// [SignInLinkHandler] is an eager singleton, so it is meant to be the first and
/// only listener of the app's links from the moment the module is committed, before
/// the first screen.
class SignInLinkModule extends Module {
  /// Where the links and the Supabase wrapper come from.
  final AppBootstrap appBootstrap;

  /// A module that takes its links and Supabase wrapper from [appBootstrap].
  SignInLinkModule(this.appBootstrap);

  @override
  List<Module> get imports => [SupabaseModule(appBootstrap)];

  @override
  void exportedBinds(Injector i) {
    i.addSingleton<SignInLinkHandler>(
      () => SignInLinkHandler(
        appLinks: appBootstrap.appLinksWrapper,
        supabaseWrapper: i<SupabaseWrapper>(),
      )..start(),
    );
  }
}
