import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/estimation_routes_module.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_category_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/project/project_module.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/network_status/network_status_module.dart';
import 'package:construculator/libraries/network_status/testing/fake_network_status_service.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/router/routes/estimation_routes.dart';
import 'package:construculator/libraries/router/testing/router_test_module.dart';
import 'package:construculator/libraries/storage/testing/user_space_test_values.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/clock_test_module.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_your_rates_database.dart';
import '../../../../utils/start_test_session.dart';
import '../../helpers/sheet_fill_tests.dart';

class _CostSheetFillTestModule extends Module {
  final AppBootstrap appBootstrap;
  _CostSheetFillTestModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    RouterTestModule(),
    ClockTestModule(),
    ProjectModule(appBootstrap),
    AuthLibraryModule(appBootstrap),
    NetworkStatusModule(appBootstrap),
    EstimationLibraryModule(appBootstrap),
  ];

  @override
  void routes(RouteManager r) {
    r.module(estimationBaseRoute, module: EstimationRoutesModule(appBootstrap));
  }
}

void main() {
  late FakeSupabaseWrapper fakeSupabase;
  late Clock clock;

  const estimateRoute = '$fullEstimationDetailsRoute/test-estimation-id';

  setUpAll(() {
    clock = FakeClockImpl();
    fakeSupabase = FakeSupabaseWrapper(clock: clock);
    Modular.init(
      _CostSheetFillTestModule(
        FakeAppBootstrapFactory.create(supabaseWrapper: fakeSupabase),
      ),
    );
    startTestSession();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(FakeYourRatesDatabase());
    Modular.replaceInstance<NetworkStatusService>(FakeNetworkStatusService());
    Modular.setInitialRoute(estimateRoute);
  });

  tearDownAll(Modular.destroy);

  setUp(() {
    fakeSupabase.reset();
    Modular.dispose<AuthManager>();
    // The page waits on the unfinished-line store before it shows the lines.
    // The store is one instance for the whole file and chains each read on the
    // last one, so drop it to start this test from a fresh chain, and give it
    // an empty space, since the real phone storage never answers in a test.
    Modular.dispose<UnfinishedCostLineRepository>();
    setUserSpaceTestValues({});
    for (final companyRpc in [
      DatabaseConstants.getMyCompanyIdRpcFunction,
      DatabaseConstants.ensureMyCompanyRpcFunction,
    ]) {
      fakeSupabase.setRpcResponse(companyRpc, 'company-1');
    }
  });

  void signIn() {
    const credentialId = 'test-credential-id';
    const email = 'test@example.com';
    final now = clock.now().toIso8601String();
    Modular.get<AuthManager>();
    fakeSupabase.setCurrentUser(
      FakeUser(id: credentialId, email: email, createdAt: now),
    );
    fakeSupabase.addTableData('users', [
      {
        'id': 'user-1',
        'credential_id': credentialId,
        'email': email,
        'first_name': 'John',
        'last_name': 'Doe',
        'professional_role': 'Engineer',
        'profile_photo_url': null,
        'created_at': now,
        'updated_at': now,
        'user_status': 'active',
        'user_preferences': {'': ''},
      },
    ]);
  }

  Future<void> openEquipmentSheet(WidgetTester tester, ThemeData theme) async {
    signIn();
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: Modular.routerConfig,
        theme: theme,
        darkTheme: CoreTheme.dark(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
    finishTestSignInCheckForCurrentUser();
    Modular.to.navigate(estimateRoute);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(CostSectionsList.addFirstCostButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(AddCostCategorySheet.rowKey(CostItemType.equipment)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new_cost_row')));
    await tester.pumpAndSettle();
  }

  testSheetFillInEachTheme('the equipment sheet', openEquipmentSheet);

  testWidgets('the form in an open sheet turns dark when the phone switches '
      'to the dark theme', (tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await openEquipmentSheet(tester, CoreTheme.light());

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('cost_item_form_screen')),
      paints..rect(color: CoreTheme.dark().coreColors.pageBackground),
    );
  });
}
