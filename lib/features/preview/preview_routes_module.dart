import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_message_bloc/company_name_message_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/pages/preview_page.dart';
import 'package:construculator/features/preview/preview_module.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/router/guards/auth_guard.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/preview_routes.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// Owns the full-screen route of the Preview page, behind an [AuthGuard].
class PreviewRoutesModule extends Module {
  /// The bootstrap the imported modules are built from.
  final AppBootstrap appBootstrap;

  /// Creates the module.
  PreviewRoutesModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    AuthLibraryModule(appBootstrap),
    PreviewModule(appBootstrap),
  ];

  // TODO: [CA-1611] Do not ship this route before the cost lines of an estimate can be read for the Preview page. https://ripplearc.youtrack.cloud/issue/CA-1611
  @override
  void routes(RouteManager r) {
    r.child(
      previewRoute,
      guards: [AuthGuard(() => Modular.get<AuthManager>())],
      child: (context) {
        final estimationId = Modular.args.params['estimationId'];
        if (estimationId == null || estimationId.isEmpty) {
          throw ArgumentError(
            'estimationId is required for PreviewPage. '
            'Ensure the route includes a valid estimationId parameter.',
          );
        }
        return PreviewPage(
          estimateId: estimationId,
          router: Modular.get<AppRouter>(),
          blocFactory: () => Modular.get<PreviewBloc>(),
          companyNameBlocFactory: () => Modular.get<CompanyNameBloc>(),
          companyNameMessageBlocFactory: () =>
              Modular.get<CompanyNameMessageBloc>(),
          preparedForBlocFactory: () => Modular.get<PreparedForBloc>(),
        );
      },
    );
  }
}
