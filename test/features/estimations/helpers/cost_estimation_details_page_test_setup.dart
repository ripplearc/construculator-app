import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/estimation/data/repositories/last_used_unit_repository_impl.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/last_used_unit_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/estimation_routes_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/added_line_highlight_cubit/added_line_highlight_cubit.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_bottom_bar.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_category_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/project/project_module.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/estimation/domain/estimate_markup_provider.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/estimation/testing/testing.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/network_status/network_status_module.dart';
import 'package:construculator/libraries/network_status/testing/fake_network_status_service.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/estimation_routes.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/router/testing/router_test_module.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/storage/testing/user_space_test_values.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/clock_test_module.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../libraries/estimation/helpers/estimation_test_data_map_factory.dart';
import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_your_rates_database.dart';
import '../../../utils/start_test_session.dart';
import 'cost_item_test_data_map_factory.dart';

/// The server of the page under test.
late FakeSupabaseWrapper fakeSupabase;

/// The phone's database of the page under test.
late FakeYourRatesDatabase database;

/// The connection the page under test sees.
late FakeNetworkStatusService network;

/// The phone's key-value storage, used for the last picked unit.
late FakeStorageService storage;

/// The clock the seeded rows are dated with.
late Clock clock;

/// The markup the estimate bar adds to the cost.
late FakeEstimateMarkupProvider markupProvider;

/// The estimate every test opens.
const testEstimationId = 'test-estimation-id';

/// The route of the estimate every test opens.
const testEstimationRoute = '$fullEstimationDetailsRoute/$testEstimationId';

/// The English texts of the app.
final AppLocalizations l10n = lookupAppLocalizations(const Locale('en'));

/// Registers the set-up and tear-down every test file of the estimate page shares.
/// Call it once, first in `main`.
void setUpCostEstimationDetailsPageTests() {
  setUpAll(() {
    CoreToast.disableTimers();

    clock = FakeClockImpl();
    database = FakeYourRatesDatabase();
    network = FakeNetworkStatusService();
    storage = FakeStorageService();
    fakeSupabase = FakeSupabaseWrapper(clock: clock);

    final appBootstrap = FakeAppBootstrapFactory.create(
      supabaseWrapper: fakeSupabase,
    );
    Modular.init(_CostEstimationDetailsPageTestModule(appBootstrap));
    startTestSession();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
    Modular.replaceInstance<NetworkStatusService>(network);
    markupProvider = FakeEstimateMarkupProvider();
    Modular.replaceInstance<EstimateMarkupProvider>(markupProvider);
    Modular.setInitialRoute(testEstimationRoute);
  });

  tearDownAll(() {
    Modular.destroy();
    CoreToast.enableTimers();
  });

  setUp(() async {
    markupProvider
      ..markupCentsFor = ((_, _) => 0)
      ..failure = null;
    storage.reset();
    fakeSupabase.reset();
    database.reset();
    network.reset();
    Modular.dispose<AuthManager>();
    // The page waits on the unfinished-line store before it shows the lines.
    // The store is one instance for the whole file and chains each read on the
    // last one, so drop it to start this test from a fresh chain, and give it
    // an empty space, since the real phone storage never answers in a test.
    Modular.dispose<UnfinishedCostLineRepository>();
    setUserSpaceTestValues({});
    await Modular.get<CurrentCompanyResolver>().clearCache();
    fakeSupabase.setRpcResponse(
      DatabaseConstants.getMyCompanyIdRpcFunction,
      'company-1',
    );
    fakeSupabase.setRpcResponse(
      DatabaseConstants.ensureMyCompanyRpcFunction,
      'company-1',
    );
    (Modular.get<AppRouter>() as FakeAppRouter).reset();
  });
}

Widget _makeApp() {
  return MaterialApp.router(
    routerConfig: Modular.routerConfig,
    theme: CoreTheme.light(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
  );
}

/// Settles the page, or pumps a few frames when [settle] is false because a load is held.
Future<void> pumpFrames(WidgetTester tester, {required bool settle}) async {
  if (settle) {
    await tester.pumpAndSettle();
    return;
  }
  for (var frame = 0; frame < 5; frame++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

/// Opens the category list from the visible add button and picks [type].
Future<void> tapAddCost(
  WidgetTester tester,
  CostItemType type, {
  bool settle = true,
}) async {
  final firstCost = find.byKey(CostSectionsList.addFirstCostButtonKey);
  await tester.tap(
    firstCost.evaluate().isNotEmpty
        ? firstCost
        : find.byKey(AddCostBottomBar.addCostButtonKey),
  );
  await pumpFrames(tester, settle: settle);
  await tester.tap(find.byKey(AddCostCategorySheet.rowKey(type)));
  await pumpFrames(tester, settle: settle);
}

/// Any `$0.00` in the Add to estimate panel.
Finder zeroDollarsInAddToEstimatePanel() => find.descendant(
  of: find.byKey(AddToEstimateFooter.panelKey),
  matching: find.textContaining(r'$0.00'),
);

/// Starts the app and opens [route]. [beforePump] runs before the first frame.
Future<void> pumpAppAtRoute(
  WidgetTester tester,
  String route, {
  void Function()? beforePump,
  bool settle = true,
}) async {
  beforePump?.call();
  await tester.pumpWidget(_makeApp());
  await pumpFrames(tester, settle: settle);
  finishTestSignInCheckForCurrentUser();
  Modular.to.navigate(route);
  await pumpFrames(tester, settle: settle);
  Modular.replaceInstance<LastUsedUnitRepository>(
    LastUsedUnitRepositoryImpl(
      storage: storage,
      authRepository: Modular.get<AuthRepository>(),
    ),
  );
}

/// Signs a user in and adds their profile row on the server.
void setUpAuthenticatedUser({
  required String credentialId,
  required String email,
  String userId = 'user-1',
  String? profilePhotoUrl,
}) {
  Modular.get<AuthManager>();
  fakeSupabase.setCurrentUser(
    FakeUser(
      id: credentialId,
      email: email,
      createdAt: clock.now().toIso8601String(),
    ),
  );

  fakeSupabase.addTableData('users', [
    {
      'id': userId,
      'credential_id': credentialId,
      'email': email,
      'first_name': 'John',
      'last_name': 'Doe',
      'professional_role': 'Engineer',
      'profile_photo_url': profilePhotoUrl,
      'created_at': clock.now().toIso8601String(),
      'updated_at': clock.now().toIso8601String(),
      'user_status': 'active',
      'user_preferences': {'': ''},
    },
  ]);
}

/// Puts the estimate "Bedroom 2" on the server with two material lines, $2,993.62 in total.
void seedEstimate() {
  fakeSupabase.addTableData(DatabaseConstants.costEstimatesTable, [
    EstimationTestDataMapFactory.createFakeEstimationData(
      id: testEstimationId,
      estimateName: 'Bedroom 2',
      totalCost: 1,
    ),
  ]);
  fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
    CostItemTestDataMapFactory.createMaterialItemData(
      id: 'seed-1',
      estimateId: testEstimationId,
      itemTotalCost: 2000,
    ),
    CostItemTestDataMapFactory.createMaterialItemData(
      id: 'seed-2',
      estimateId: testEstimationId,
      itemTotalCost: 993.62,
    ),
  ]);
}

/// The id of the line the page marks as just added, if any.
String? highlightedLine(WidgetTester tester) =>
    BlocProvider.of<AddedLineHighlightCubit>(
      tester.element(find.byType(Scaffold).first),
    ).state;

/// The Add to estimate button of the open sheet.
Finder addButton() => find.byKey(AddToEstimateFooter.buttonKey);

class _CostEstimationDetailsPageTestModule extends Module {
  final AppBootstrap appBootstrap;
  _CostEstimationDetailsPageTestModule(this.appBootstrap);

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
