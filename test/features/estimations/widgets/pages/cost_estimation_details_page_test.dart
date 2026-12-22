import 'dart:async';
import 'dart:convert';

import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/estimation/data/repositories/last_used_unit_repository_impl.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/last_used_unit_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/estimation_routes_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/added_line_highlight_cubit/added_line_highlight_cubit.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_bottom_bar.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_category_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_line_card_frame.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_line_row.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/features/estimation/presentation/widgets/unfinished_cost_line_row.dart';
import 'package:construculator/features/estimation/presentation/widgets/your_rates_recents_sheet.dart';
import 'package:construculator/features/project/project_module.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/estimation/domain/estimate_markup_provider.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/estimation/testing/testing.dart';
import 'package:construculator/libraries/identifiers/interfaces/id_generator.dart';
import 'package:construculator/libraries/identifiers/testing/fake_id_generator_impl.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/network_status/network_status_module.dart';
import 'package:construculator/libraries/network_status/testing/fake_network_status_service.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/estimation_routes.dart';
import 'package:construculator/libraries/router/routes/preview_routes.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/router/testing/router_test_module.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/storage/testing/user_space_test_values.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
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

import '../../../../libraries/estimation/helpers/estimation_test_data_map_factory.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_your_rates_database.dart';
import '../../../../utils/start_test_session.dart';
import '../../../../utils/toast_test_utils.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';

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

void main() {
  late FakeSupabaseWrapper fakeSupabase;
  late FakeYourRatesDatabase database;
  late FakeNetworkStatusService network;
  late FakeStorageService storage;
  late Clock clock;
  late AppBootstrap appBootstrap;
  late FakeEstimateMarkupProvider markupProvider;

  const testEstimationId = 'test-estimation-id';
  const testEstimationRoute = '$fullEstimationDetailsRoute/$testEstimationId';

  setUpAll(() {
    CoreToast.disableTimers();

    clock = FakeClockImpl();
    database = FakeYourRatesDatabase();
    network = FakeNetworkStatusService();
    storage = FakeStorageService();
    fakeSupabase = FakeSupabaseWrapper(clock: clock);

    appBootstrap = FakeAppBootstrapFactory.create(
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

  Widget makeApp() {
    return MaterialApp.router(
      routerConfig: Modular.routerConfig,
      theme: CoreTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }

  Future<void> pumpFrames(WidgetTester tester, {required bool settle}) async {
    if (settle) {
      await tester.pumpAndSettle();
      return;
    }
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
  }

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

  Finder zeroDollarsInAddToEstimatePanel() => find.descendant(
    of: find.byKey(AddToEstimateFooter.panelKey),
    matching: find.textContaining(r'$0.00'),
  );

  Future<void> pumpAppAtRoute(
    WidgetTester tester,
    String route, {
    void Function()? beforePump,
    bool settle = true,
  }) async {
    beforePump?.call();
    await tester.pumpWidget(makeApp());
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

  group('CostEstimationDetailsPage', () {
    late AppLocalizations l10n;

    setUpAll(() {
      l10n = lookupAppLocalizations(const Locale('en'));
    });

    testWidgets('renders page successfully', (WidgetTester tester) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byType(CostSectionsList), findsOneWidget);
    });

    testWidgets('app bar is a CoreAppBar on the Figma Action Bar geometry', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byType(CoreAppBar), findsOneWidget);
      expect(
        tester.getSize(find.byType(CoreAppBar)).height,
        CoreSpacing.space12 + CoreSpacing.space2 * 2,
      );
    });

    testWidgets('app bar has the same fill as the page', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      final appBar = tester.widget<AppBar>(
        find.descendant(
          of: find.byType(CoreAppBar),
          matching: find.byType(AppBar),
        ),
      );
      expect(
        appBar.backgroundColor,
        sheetSurface(tester.element(find.byType(CoreAppBar))),
      );
    });

    testWidgets('displays back navigation button', (WidgetTester tester) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byKey(const Key('back_button')), findsOneWidget);
    });

    testWidgets('displays edit icon in app bar', (WidgetTester tester) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(
        find.byKey(const Key('edit_estimation_name_icon')),
        findsOneWidget,
      );
    });

    testWidgets('displays more menu icon', (WidgetTester tester) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byKey(const Key('more_options_icon')), findsOneWidget);
    });

    testWidgets(
      'leaves + Add cost out of the bar while the estimate is empty',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(find.byKey(AddCostBottomBar.addCostButtonKey), findsNothing);
        expect(
          find.byKey(CostSectionsList.addFirstCostButtonKey),
          findsOneWidget,
        );
      },
    );

    group('cost lines', () {
      void seedLines(List<Map<String, dynamic>> rows) {
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, rows);
      }

      testWidgets(
        'Preview does nothing until the cost lines can be read (CA-1611)',
        (WidgetTester tester) async {
          setUpAuthenticatedUser(
            credentialId: 'test-credential-id',
            email: 'test@example.com',
          );
          seedLines([
            CostItemTestDataMapFactory.createMaterialItemData(
              id: 'm1',
              estimateId: testEstimationId,
              itemName: 'Drywall sheets',
              itemTotalCost: 100,
            ),
          ]);

          await pumpAppAtRoute(tester, testEstimationRoute);
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(AddCostBottomBar.previewButtonKey),
            warnIfMissed: false,
          );
          await tester.pump();

          final fakeRouter = Modular.get<AppRouter>() as FakeAppRouter;
          expect(
            fakeRouter.navigationHistory,
            isNot(
              contains(RouteCall('$fullPreviewRoute/$testEstimationId', null)),
            ),
          );
        },
      );

      testWidgets('shows each line in its section with the section subtotal', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedLines([
          CostItemTestDataMapFactory.createMaterialItemData(
            id: 'm1',
            estimateId: testEstimationId,
            itemName: 'Drywall sheets',
            itemTotalCost: 100,
          ),
          CostItemTestDataMapFactory.createEquipmentItemData(
            id: 'q1',
            estimateId: testEstimationId,
            itemName: 'Scissor lift',
            itemTotalCost: 300,
          ),
        ]);

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(find.text('Drywall sheets'), findsOneWidget);
        expect(find.text('Scissor lift'), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_section_subtotal_material')),
              )
              .data,
          r'$100.00',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_section_subtotal_labor')),
              )
              .data,
          r'$0.00',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_section_subtotal_equipment')),
              )
              .data,
          r'$300.00',
        );
        expect(
          find.byKey(CostSectionsList.examplesKey(CostItemType.labor)),
          findsNothing,
        );
        expect(find.byKey(AddCostBottomBar.addCostButtonKey), findsOneWidget);
      });

      testWidgets(
        'shows examples, a first-cost button and a greyed-out Preview '
        'for an empty estimate',
        (WidgetTester tester) async {
          setUpAuthenticatedUser(
            credentialId: 'test-credential-id',
            email: 'test@example.com',
          );

          await pumpAppAtRoute(tester, testEstimationRoute);

          expect(find.text(l10n.costSectionExamplesEquipment), findsOneWidget);
          expect(
            find.byKey(CostSectionsList.addFirstCostButtonKey),
            findsOneWidget,
          );
          expect(find.byKey(AddCostBottomBar.previewButtonKey), findsOneWidget);
          expect(
            tester
                .widget<CoreButton>(
                  find.byKey(AddCostBottomBar.previewButtonKey),
                )
                .onPressed,
            isNull,
          );
        },
      );

      testWidgets('the first-cost button opens the same category list as '
          '+ Add cost', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(tester, testEstimationRoute);

        await tester.tap(find.byKey(CostSectionsList.addFirstCostButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(AddCostCategorySheet), findsOneWidget);
      });

      testWidgets('shows the estimate total in the bar', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          r'$2,993.62',
        );
      });

      testWidgets('shows the total with the cost and markup line after a '
          'markup', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        markupProvider.markupCentsFor = (_, _) => 44900;

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          r'$3,442.62',
        );
        expect(
          tester
              .widget<Text>(find.byKey(AddCostBottomBar.costAndMarkupNoteKey))
              .data,
          l10n.estimateCostAndMarkupNote(r'$2,993.62', r'$449.00'),
        );
      });

      testWidgets('shows the total with no small line when there is no '
          'markup', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(find.byKey(AddCostBottomBar.costAndMarkupNoteKey), findsNothing);
      });

      testWidgets('shows a dash, not zero dollars, while the estimate has not '
          'loaded', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldDelayOperations = true;
            fakeSupabase.completer = Completer();
          },
          settle: false,
        );

        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          '-',
        );
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();
      });

      testWidgets('reloads the list after the Labor form is closed', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(tester, testEstimationRoute);
        seedLines([
          CostItemTestDataMapFactory.createLaborItemData(
            id: 'l1',
            estimateId: testEstimationId,
            itemName: 'Framing crew',
          ),
        ]);

        await tapAddCost(tester, CostItemType.labor);
        await tester.pumpAndSettle();

        expect(find.text('Framing crew'), findsOneWidget);
      });

      testWidgets('a failed load explains that nothing was changed and shows '
          'a dash for the total in the bar', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldThrowOnSelectMatch = true;
            fakeSupabase.selectMatchExceptionType =
                SupabaseExceptionType.socket;
          },
        );

        expect(
          tester
              .widget<Text>(find.byKey(const Key('cost_items_load_failed')))
              .data,
          l10n.costItemsLoadFailed,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_items_load_failed_hint')),
              )
              .data,
          l10n.costItemsLoadFailedHint,
        );
        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          '-',
        );
      });

      testWidgets('a second failed load in a row says it still could not '
          'load, and a worked retry clears the message', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldThrowOnSelectMatch = true;
            fakeSupabase.selectMatchExceptionType =
                SupabaseExceptionType.socket;
          },
        );

        await tester.tap(find.byKey(const Key('cost_items_retry_button')));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('cost_items_load_failed')))
              .data,
          l10n.costItemsLoadFailedAgain,
        );

        fakeSupabase.shouldThrowOnSelectMatch = false;
        await tester.tap(find.byKey(const Key('cost_items_retry_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('cost_items_load_failed')), findsNothing);
      });

      testWidgets('shows a dash instead of an old total when the total fails '
          'to reload', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        await pumpAppAtRoute(tester, testEstimationRoute);
        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          r'$2,993.62',
        );

        fakeSupabase.shouldThrowOnSelect = true;
        fakeSupabase.shouldThrowOnSelectMatch = true;
        fakeSupabase.shouldThrowOnSelectMultiple = true;
        fakeSupabase.selectMatchExceptionType = SupabaseExceptionType.socket;
        await tapAddCost(tester, CostItemType.labor);
        await tester.pumpAndSettle();

        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          '-',
        );
      });

      testWidgets('a failed load shows a retry, not an empty estimate', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldThrowOnSelectMatch = true;
            fakeSupabase.selectMatchExceptionType =
                SupabaseExceptionType.socket;
          },
        );

        expect(find.byKey(const Key('cost_items_load_failed')), findsOneWidget);
        expect(find.byType(CostSectionsList), findsNothing);
        expect(
          find.byKey(CostSectionsList.addFirstCostButtonKey),
          findsNothing,
        );

        fakeSupabase.shouldThrowOnSelectMatch = false;
        seedLines([
          CostItemTestDataMapFactory.createMaterialItemData(
            id: 'm1',
            estimateId: testEstimationId,
            itemName: 'Drywall sheets',
          ),
        ]);
        await tester.tap(find.byKey(const Key('cost_items_retry_button')));
        await tester.pumpAndSettle();

        expect(find.text('Drywall sheets'), findsOneWidget);
      });
    });

    testWidgets('shows no per-tab add buttons any more', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byKey(const Key('add_material_cost_button')), findsNothing);
      expect(find.byKey(const Key('add_equipment_cost_button')), findsNothing);
      expect(find.byKey(const Key('add_labour_cost_button')), findsNothing);
    });

    testWidgets('displays preview button in bottom bar', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byKey(const Key('preview_button')), findsOneWidget);
      expect(find.text(l10n.previewButton), findsOneWidget);
      expect(
        tester
            .widget<CoreButton>(find.byKey(AddCostBottomBar.previewButtonKey))
            .onPressed,
        isNull,
      );
    });

    testWidgets('picking Labor in the category list opens the Labor form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      await tapAddCost(tester, CostItemType.labor);
      await tester.pump();

      final fakeRouter = Modular.get<AppRouter>() as FakeAppRouter;
      expect(
        fakeRouter.navigationHistory,
        contains(RouteCall('$fullAddLabourCostRoute/$testEstimationId', null)),
      );
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets(
      'picking Equipment in the category list opens "Your recents" instead of '
      'navigating to a route',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();

        expect(find.byType(YourRatesRecentsSheet), findsOneWidget);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byType(CostItemFormScreen), findsNothing);
      },
    );

    testWidgets(
      '"Your recents" has no sample-rate notice and offers "New equipment '
      'cost"',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('your_rates_disclaimer')), findsNothing);
        expect(find.byKey(const Key('new_cost_row')), findsOneWidget);
      },
    );

    testWidgets(
      'tapping "New equipment cost" on "Your recents" opens the form blank',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.byType(BottomSheet), findsOneWidget);
      },
    );

    testWidgets(
      'creating a typed name on "Your recents" opens the form with that name',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('your_rates_search_field')),
            matching: find.byType(EditableText),
          ),
          'mini excavator',
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('create_typed_name_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('mini excavator'), findsOneWidget);
      },
    );

    testWidgets('swiping "Your recents" down opens no form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.fling(
        find.byKey(const Key('new_cost_row')),
        const Offset(0, 600),
        2000,
      );
      await tester.pumpAndSettle();

      expect(find.byType(YourRatesRecentsSheet), findsNothing);
      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('tapping outside "Your recents" opens no form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.byType(YourRatesRecentsSheet), findsNothing);
      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets(
      'when the saved rates cannot be read, "New equipment cost" still opens '
      'the blank form',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        fakeSupabase.shouldThrowOnSelectMatch = true;

        await pumpAppAtRoute(tester, testEstimationRoute);
        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();

        expect(find.byType(YourRatesRecentsSheet), findsOneWidget);
        expect(find.byKey(const Key('new_cost_row')), findsOneWidget);

        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      },
    );

    testWidgets('the back arrow on "Your recents" opens no form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(SheetHeader.backButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(YourRatesRecentsSheet), findsNothing);
      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('the back action on "Your recents" opens no form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(YourRatesRecentsSheet), findsNothing);
      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    var seededRecents = 0;

    Future<void> seedRecent({
      required String itemName,
      required double amount,
      required EquipmentPricingMethod method,
    }) async {
      final savedAt = clock.now().subtract(const Duration(days: 10));
      seededRecents++;
      database.seedRows([
        {
          'id': 'recent-$seededRecents',
          'company_id': 'company-1',
          'category': 'equipment',
          'item_name': itemName,
          'rate_amount': amount,
          'rate_currency': 'USD',
          'equipment_method': method.name,
          'saved_at': savedAt.toIso8601String(),
          'last_used_at': savedAt.toIso8601String(),
        },
      ]);
    }

    Future<void> openRecents(WidgetTester tester) async {
      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'tapping a recent Day row opens the compact saved-rate screen: name and '
      'price in the sheet header, Duration as the only field',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await seedRecent(
          itemName: 'Scissor lift — 19ft',
          amount: 120,
          method: EquipmentPricingMethod.day,
        );
        await openRecents(tester);
        expect(find.text('Used last week'), findsOneWidget);

        await tester.tap(find.text('Scissor lift — 19ft'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('Scissor lift — 19ft'), findsOneWidget);
        expect(find.text(r'$120.00 / day · your default'), findsOneWidget);
        expect(find.byKey(const Key('equipment_name_field')), findsNothing);
        expect(find.byKey(const Key('day_method_chip')), findsNothing);
        expect(find.byKey(const Key('rate_field')), findsNothing);
        expect(find.byKey(const Key('duration_field')), findsOneWidget);
      },
    );

    testWidgets(
      'tapping a recent Job row opens the compact screen with the amount '
      'filled, and editing the amount keeps it compact',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await seedRecent(
          itemName: 'Dumpster — 30 yd',
          amount: 400,
          method: EquipmentPricingMethod.job,
        );
        await openRecents(tester);

        await tester.tap(find.text('Dumpster — 30 yd'));
        await tester.pumpAndSettle();

        expect(find.text(r'$400.00 job · your default'), findsOneWidget);
        expect(find.text('400'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('amount_field')), '450');
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('equipment_name_field')), findsNothing);
        expect(find.byKey(const Key('job_method_chip')), findsNothing);
        expect(find.byKey(const Key('amount_field')), findsOneWidget);
      },
    );

    testWidgets(
      'equipment sheet shows the New equipment cost title and no cost-file '
      'mode toggle',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);
        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();

        expect(find.text('New equipment cost'), findsOneWidget);
        final surface = sheetSurface(tester.element(find.byType(BottomSheet)));
        expect(
          tester
              .widget<GuardedQuickSheet>(find.byType(GuardedQuickSheet))
              .backgroundColor,
          surface,
        );
        expect(find.byKey(const Key('how_to_calculate_label')), findsNothing);
        expect(find.byKey(const Key('from_cost_file_pill')), findsNothing);
      },
    );

    testWidgets('equipment sheet is shorter than 90 percent of the screen', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_cost_row')));
      await tester.pumpAndSettle();

      final sheetHeight = tester
          .getSize(find.byType(CostItemFormScreen))
          .height;
      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(sheetHeight, lessThan(screenHeight * 0.9));
    });

    testWidgets('equipment sheet keeps the Rate field above the keyboard', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_cost_row')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('rate_field')));
      await tester.pumpAndSettle();

      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final keyboardTop = screenHeight - 300 / tester.view.devicePixelRatio;
      final rateBottom = tester
          .getRect(find.byKey(const Key('rate_field')))
          .bottom;
      final footerTop = tester
          .getRect(find.byKey(AddToEstimateFooter.panelKey))
          .top;
      expect(tester.takeException(), isNull);
      expect(rateBottom, lessThanOrEqualTo(keyboardTop));
      expect(rateBottom, lessThanOrEqualTo(footerTop));
    });

    testWidgets('tapping the back arrow on the equipment sheet closes it', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_cost_row')));
      await tester.pumpAndSettle();
      expect(find.byType(CostItemFormScreen), findsOneWidget);

      await tester.tap(find.byKey(SheetHeader.backButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    group('Add to estimate', () {
      Future<void> openEquipmentSheet(
        WidgetTester tester, {
        bool seedsEstimate = true,
        Completer<void>? heldEstimateLoad,
      }) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        if (seedsEstimate) seedEstimate();
        final settle = heldEstimateLoad == null;
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: settle
              ? null
              : () {
                  fakeSupabase.shouldDelayOperations = true;
                  fakeSupabase.completer = heldEstimateLoad;
                },
          settle: settle,
        );
        fakeSupabase.shouldDelayOperations = false;
        await tapAddCost(tester, CostItemType.equipment, settle: settle);
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await pumpFrames(tester, settle: settle);
      }

      Future<void> fillValidDayForm(
        WidgetTester tester, {
        bool settle = true,
      }) async {
        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Scissor lift',
        );
        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.enterText(find.byKey(const Key('rate_field')), '145');
        await pumpFrames(tester, settle: settle);
      }

      Finder addButton() => find.byKey(AddToEstimateFooter.buttonKey);

      testWidgets('starts disabled and names the equipment name as missing', (
        tester,
      ) async {
        await openEquipmentSheet(tester);

        expect(find.text('Adds to this estimate'), findsOneWidget);
        expect(find.text('Needs a name before it can total'), findsOneWidget);
        expect(
          find.text('Enter an equipment name to continue'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('cost_item_total_label')), findsNothing);
      });

      testWidgets('names the next missing field as the form is filled', (
        tester,
      ) async {
        await openEquipmentSheet(tester);

        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Scissor lift',
        );
        await tester.pumpAndSettle();
        expect(find.text('Enter a duration to continue'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pumpAndSettle();
        expect(find.text('Enter a rate to continue'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('duration_field')), '0');
        await tester.pumpAndSettle();
        expect(find.text('Fix the duration to continue'), findsOneWidget);
      });

      testWidgets('shows the live line total and the estimate total after', (
        tester,
      ) async {
        await openEquipmentSheet(tester);

        await fillValidDayForm(tester);

        expect(find.text(r'$580.00'), findsOneWidget);
        expect(find.text(r' total  $2,993.62 →'), findsOneWidget);
        expect(find.text(r'$3,573.62'), findsOneWidget);
        expect(find.text('Add to estimate'), findsOneWidget);
      });

      testWidgets('shows a dash for the estimate total when the estimate '
          'could not be loaded', (tester) async {
        await openEquipmentSheet(tester, seedsEstimate: false);

        await fillValidDayForm(tester);

        expect(find.text(r'$580.00'), findsOneWidget);
        expect(find.text(r' total  — →'), findsOneWidget);
        expect(zeroDollarsInAddToEstimatePanel(), findsNothing);
      });

      testWidgets('shows a dash for the estimate total while the estimate is '
          'still loading, then the total once it arrives', (tester) async {
        final estimateLoad = Completer<void>();
        await openEquipmentSheet(tester, heldEstimateLoad: estimateLoad);

        await fillValidDayForm(tester, settle: false);

        expect(find.text(r' total  — →'), findsOneWidget);
        expect(zeroDollarsInAddToEstimatePanel(), findsNothing);

        estimateLoad.complete();
        await tester.pumpAndSettle();

        expect(find.text(r' total  $2,993.62 →'), findsOneWidget);
        expect(find.text(r'$3,573.62'), findsOneWidget);
      });

      testWidgets('adding saves the line, closes the sheet and shows the '
          'toast', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
        final inserts = fakeSupabase
            .getMethodCallsFor('insert')
            .where((c) => c['table'] == DatabaseConstants.costItemsTable);
        expect(inserts, hasLength(1));
        final saved = inserts.single['data'] as Map<String, dynamic>;
        expect(saved['estimate_id'], testEstimationId);
        expect(saved['item_total_cost'], 580);
      });

      String? highlightedLine(WidgetTester tester) =>
          BlocProvider.of<AddedLineHighlightCubit>(
            tester.element(find.byType(Scaffold).first),
          ).state;

      testWidgets('marks the equipment line just added and moves the mark to '
          'the next one', (tester) async {
        await openEquipmentSheet(tester);
        expect(highlightedLine(tester), isNull);
        await fillValidDayForm(tester);
        await tester.tap(addButton());
        await tester.pumpAndSettle();
        final first = highlightedLine(tester);
        expect(first, isNotNull);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();
        await fillValidDayForm(tester);
        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(highlightedLine(tester), isNotNull);
        expect(highlightedLine(tester), isNot(first));
      });

      testWidgets('does not draw the added toast over the line just added at '
          'the end of a long list', (tester) async {
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
          for (var i = 0; i < 14; i++)
            CostItemTestDataMapFactory.createEquipmentItemData(
              id: 'seed-q$i',
              estimateId: testEstimationId,
              itemName: 'Lift $i',
              itemTotalCost: 100,
            ),
        ]);
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        final newLine = tester.getRect(
          find.byKey(Key('cost_line_${highlightedLine(tester)}')),
        );
        final toast = tester.getRect(find.text('Added to Bedroom 2'));
        expect(newLine.overlaps(toast), isFalse);
      });

      testWidgets('reloads the estimate total after an add', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        final loadsBefore = fakeSupabase
            .getMethodCallsFor('selectSingle')
            .length;

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(
          fakeSupabase.getMethodCallsFor('selectSingle'),
          hasLength(loadsBefore + 1),
        );
      });

      testWidgets('keeps the sheet open and shows the error line above the '
          'button when the save fails', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldThrowOnInsert = true;
        fakeSupabase.insertExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.insertErrorMessage = 'Connection failed';

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(AddToEstimateFooter.errorKey),
            matching: find.text(l10n.addToEstimateFailedError),
          ),
          findsOneWidget,
        );
        expect(find.text('Added to Bedroom 2'), findsNothing);

        fakeSupabase.shouldThrowOnInsert = false;
        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('a fee larger than the base cost asks before adding', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        await tester.ensureVisible(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '8500',
        );
        await tester.pumpAndSettle();

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('outsized_fee_dialog_title')),
          findsOneWidget,
        );
        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(
          fakeSupabase
              .getMethodCallsFor('insert')
              .where((c) => c['table'] == DatabaseConstants.costItemsTable),
          isEmpty,
        );

        await tester.tap(
          find.byKey(const Key('outsized_fee_dialog_add_it_button')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('a fee within the base cost adds without asking', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        await tester.ensureVisible(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '85',
        );
        await tester.pumpAndSettle();

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('outsized_fee_dialog_title')),
          findsNothing,
        );
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('shows the delivery fee inside the line total', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        await tester.ensureVisible(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '85',
        );
        await tester.pumpAndSettle();

        expect(find.text(r'$665.00'), findsOneWidget);
        expect(find.text('incl. delivery'), findsOneWidget);
        expect(find.text(r'+$85.00'), findsOneWidget);
        expect(find.text(r'$3,658.62'), findsOneWidget);
      });

      testWidgets('a Job line shows the amount as the total', (tester) async {
        await openEquipmentSheet(tester);
        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Dumpster',
        );
        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pumpAndSettle();
        expect(find.text('Enter an amount to continue'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('amount_field')), '400');
        await tester.pumpAndSettle();

        expect(find.text(r'$400.00'), findsOneWidget);
        expect(find.text(r'$3,393.62'), findsOneWidget);
      });

      testWidgets('closing the sheet without adding reloads the estimate', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        final loadsBefore = fakeSupabase
            .getMethodCallsFor('selectSingle')
            .length;

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(
          fakeSupabase.getMethodCallsFor('selectSingle'),
          hasLength(loadsBefore + 1),
        );
        expect(find.text('Added to Bedroom 2'), findsNothing);
      });

      testWidgets('the next sheet adds the saved line to the estimate total', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();
        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();
        await fillValidDayForm(tester);

        expect(find.text(r' total  $3,573.62 →'), findsOneWidget);
        expect(find.text(r'$4,153.62'), findsOneWidget);
      });

      testWidgets('dismissing the sheet while saving still confirms the add', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();

        await tester.tap(addButton());
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsNothing);

        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('a second tap on Add while saving does not save twice', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();

        await tester.tap(addButton());
        await tester.pump();
        await tester.tap(addButton(), warnIfMissed: false);
        await tester.pump();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(
          fakeSupabase
              .getMethodCallsFor('insert')
              .where((c) => c['table'] == DatabaseConstants.costItemsTable),
          hasLength(1),
        );
      });

      testWidgets('hides the error line while the next save runs', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldThrowOnInsert = true;
        fakeSupabase.insertExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.insertErrorMessage = 'Connection failed';
        await tester.tap(addButton());
        await tester.pumpAndSettle();
        expect(find.byKey(AddToEstimateFooter.errorKey), findsOneWidget);

        fakeSupabase.shouldThrowOnInsert = false;
        fakeSupabase.shouldDelayOperations = true;
        final heldSave = Completer<void>();
        fakeSupabase.completer = heldSave;
        addTearDown(() {
          if (!heldSave.isCompleted) heldSave.complete();
        });
        await tester.tap(addButton());
        await tester.pump();

        expect(find.byKey(AddToEstimateFooter.errorKey), findsNothing);

        heldSave.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
      });

      testWidgets('a save that fails after the sheet was dismissed still shows '
          'the error', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnInsert = true;
        fakeSupabase.insertExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.insertErrorMessage = 'Connection failed';

        await tester.tap(addButton());
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.addToEstimateFailedError), findsOneWidget);
        expect(find.text('Added to Bedroom 2'), findsNothing);
      });

      testWidgets('the toast names the estimate the sheet was opened from', (
        tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        fakeSupabase.addTableData(DatabaseConstants.costEstimatesTable, [
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: testEstimationId,
            estimateName: 'Kitchen',
            totalCost: 1,
          ),
        ]);
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
          CostItemTestDataMapFactory.createMaterialItemData(
            id: 'seed-1',
            estimateId: testEstimationId,
            itemTotalCost: 100,
          ),
        ]);
        await pumpAppAtRoute(tester, testEstimationRoute);
        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();
        await fillValidDayForm(tester);

        expect(find.text('Kitchen'), findsOneWidget);
        expect(find.text(r' total  $100.00 →'), findsOneWidget);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.text('Added to Kitchen'), findsOneWidget);
      });
      testWidgets('a delivery fee above the largest keeps Add on', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        await tester.ensureVisible(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '1000000',
        );
        await tester.pumpAndSettle();

        expect(find.text('Fix the delivery fee to continue'), findsNothing);
        expect(find.text('Add to estimate'), findsOneWidget);
      });

      testWidgets('dismissing the sheet after a failed save does not repeat '
          'the error', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldThrowOnInsert = true;
        fakeSupabase.insertExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.insertErrorMessage = 'Connection failed';
        await tester.tap(addButton());
        await tester.pumpAndSettle();
        expect(find.byKey(AddToEstimateFooter.errorKey), findsOneWidget);

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text(l10n.addToEstimateFailedError), findsNothing);
      });
    });

    group('estimate summary load', () {
      Future<void> openNewEquipmentSheet(
        WidgetTester tester, {
        bool settle = true,
      }) async {
        await tapAddCost(tester, CostItemType.equipment, settle: settle);
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await pumpFrames(tester, settle: settle);
      }

      testWidgets('opens the sheet when the estimate load failed', (
        tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldThrowOnSelect = true;
            fakeSupabase.selectExceptionType = SupabaseExceptionType.socket;
          },
        );
        fakeSupabase.shouldThrowOnSelect = false;

        await openNewEquipmentSheet(tester);

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('opens the sheet while the estimate load never answers', (
        tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldDelayOperations = true;
            fakeSupabase.completer = Completer();
          },
          settle: false,
        );
        fakeSupabase.shouldDelayOperations = false;

        await openNewEquipmentSheet(tester, settle: false);

        expect(find.byType(CostItemFormScreen), findsOneWidget);

        fakeSupabase.completer!.complete();
        await tester.pumpAndSettle();
      });
    });

    group('New material cost sheet', () {
      Future<void> openMaterialSheet(
        WidgetTester tester, {
        bool seedsEstimate = true,
        Completer<void>? heldEstimateLoad,
      }) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        if (seedsEstimate) seedEstimate();
        final settle = heldEstimateLoad == null;
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: settle
              ? null
              : () {
                  fakeSupabase.shouldDelayOperations = true;
                  fakeSupabase.completer = heldEstimateLoad;
                },
          settle: settle,
        );
        fakeSupabase.shouldDelayOperations = false;
        await tapAddCost(tester, CostItemType.material, settle: settle);
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await pumpFrames(tester, settle: settle);
      }

      Future<void> fillValidMaterialForm(
        WidgetTester tester, {
        bool settle = true,
      }) async {
        await tester.enterText(
          find.byKey(const Key('material_name_field')),
          'Interior paint',
        );
        await tester.enterText(
          find.byKey(const Key('material_quantity_field')),
          '3',
        );
        await pumpFrames(tester, settle: settle);
        // On this 600 dp screen the number pad leaves one row of the form in
        // view, so the unit button is scrolled to first.
        await tester.ensureVisible(find.byKey(const Key('material_unit_pill')));
        await tester.tap(find.byKey(const Key('material_unit_pill')));
        await pumpFrames(tester, settle: settle);
        await tester.ensureVisible(
          find.byKey(const Key('unit_option_gallons')),
        );
        await tester.tap(find.byKey(const Key('unit_option_gallons')));
        await pumpFrames(tester, settle: settle);
        await tester.enterText(
          find.byKey(const Key('material_rate_field')),
          '52',
        );
        await pumpFrames(tester, settle: settle);
        // A tap on the title closes the number pad, which hides Add.
        await tester.tap(find.text('New material cost'));
        await pumpFrames(tester, settle: settle);
      }

      Finder addButton() => find.byKey(AddToEstimateFooter.buttonKey);

      void serverReceivesEveryLine() {
        for (final row in database.costItems.rows) {
          database.costItems.finishUpload(row['id']! as String);
        }
      }

      Future<void> addLine(WidgetTester tester) async {
        await tester.tap(addButton());
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pumpAndSettle();
      }

      testWidgets('tapping Add material cost opens the sheet over the page', (
        tester,
      ) async {
        await openMaterialSheet(tester);

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('New material cost'), findsOneWidget);
        expect(find.text('Enter a material name to continue'), findsOneWidget);
      });

      testWidgets('shows a dash for the estimate total when the estimate '
          'could not be loaded', (tester) async {
        await openMaterialSheet(tester, seedsEstimate: false);

        await fillValidMaterialForm(tester);

        expect(find.text(r'$171.60'), findsOneWidget);
        expect(find.text(r' total  — →'), findsOneWidget);
        expect(zeroDollarsInAddToEstimatePanel(), findsNothing);
      });

      testWidgets('shows a dash for the estimate total while the estimate is '
          'still loading, then the total once it arrives', (tester) async {
        final estimateLoad = Completer<void>();
        await openMaterialSheet(tester, heldEstimateLoad: estimateLoad);

        await fillValidMaterialForm(tester, settle: false);

        expect(find.text(r' total  — →'), findsOneWidget);
        expect(zeroDollarsInAddToEstimatePanel(), findsNothing);

        estimateLoad.complete();
        await tester.pumpAndSettle();

        expect(find.text(r' total  $2,993.62 →'), findsOneWidget);
        expect(find.text(r'$3,165.22'), findsOneWidget);
      });

      String fieldText(WidgetTester tester, String key) => tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(Key(key)),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text;

      Future<void> openMaterialRecents(WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        await pumpAppAtRoute(tester, testEstimationRoute);
        await tapAddCost(tester, CostItemType.material);
        await tester.pumpAndSettle();
      }

      testWidgets('Add material cost opens the material recents first', (
        tester,
      ) async {
        await openMaterialRecents(tester);

        expect(find.byType(YourRatesRecentsSheet), findsOneWidget);
        expect(find.text(l10n.yourRatesMaterialRecentsTitle), findsOneWidget);
        expect(find.byType(CostItemFormScreen), findsNothing);
      });

      testWidgets('a picked recent material asks only for the quantity, and '
          'the number pad\'s Add to estimate saves the line at its saved '
          'price', (tester) async {
        database.seedRows([
          {
            'id': 'drywall-rate',
            'company_id': 'company-1',
            'category': 'material',
            'item_name': '5/8" Type-X drywall',
            'rate_amount': 14.75,
            'rate_currency': 'USD',
            'unit': 'sheets',
            'saved_at': clock.now().toIso8601String(),
          },
        ]);
        await openMaterialRecents(tester);

        await tester.tap(find.byKey(const Key('your_rate_row_drywall-rate')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text(r'$14.75 / sheet · your default'), findsOneWidget);
        expect(find.text('How many sheets?'), findsOneWidget);
        expect(find.byKey(const Key('material_name_field')), findsNothing);
        expect(find.byKey(const Key('material_rate_field')), findsNothing);

        await tester.tap(find.byKey(const Key('material_quantity_field')));
        await tester.pumpAndSettle();
        expect(find.byKey(AddToEstimateFooter.buttonKey), findsNothing);
        await tester.tap(find.byKey(const Key('calc_key_two')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('calc_key_five')));
        await tester.pump();
        await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        final saved = database.costItems.rows.single;
        expect(saved['estimate_id'], testEstimationId);
        expect(saved['item_name'], '5/8" Type-X drywall');
        expect(saved['item_total_cost'], 368.75);
      });

      testWidgets('a typed name opens the form with that name', (tester) async {
        await openMaterialRecents(tester);

        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('your_rates_search_field')),
            matching: find.byType(EditableText),
          ),
          'primer',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('create_typed_name_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(fieldText(tester, 'material_name_field'), 'primer');
        expect(fieldText(tester, 'material_rate_field'), isEmpty);
      });

      Future<void> createTypedMaterial(WidgetTester tester, String name) async {
        database.seedRows([
          {
            'id': 'interior-paint',
            'company_id': 'company-1',
            'category': 'material',
            'item_name': 'Interior paint',
            'rate_amount': 52,
            'rate_currency': 'USD',
            'unit': 'gallons',
            'saved_at': clock.now().toIso8601String(),
          },
        ]);
        await openMaterialRecents(tester);
        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('your_rates_search_field')),
            matching: find.byType(EditableText),
          ),
          name,
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('create_typed_name_row')));
        await tester.pumpAndSettle();
      }

      testWidgets('Create on a saved material name typed in other capitals '
          'and with extra spaces asks only for the quantity, at the saved '
          'price, with no Sample rate tag', (tester) async {
        await createTypedMaterial(tester, 'interior  PAINT');

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('Interior paint'), findsOneWidget);
        expect(find.text(r'$52.00 / gal · your default'), findsOneWidget);
        expect(find.text('How many gal?'), findsOneWidget);
        expect(find.byKey(const Key('material_name_field')), findsNothing);
        expect(find.byKey(const Key('material_rate_field')), findsNothing);
        expect(find.byKey(const Key('rate_status_badge')), findsNothing);
        expect(find.text(l10n.materialSampleRateBadge), findsNothing);
      });

      testWidgets('Create on a misspelt material name opens a blank form with '
          'that name, and its look-up lists the saved price under YOUR '
          'RATES', (tester) async {
        await createTypedMaterial(tester, 'interor paint');

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(fieldText(tester, 'material_name_field'), 'interor paint');
        expect(fieldText(tester, 'material_rate_field'), isEmpty);

        await tester.ensureVisible(find.byKey(const Key('lookup_rate_button')));
        await tester.tap(find.byKey(const Key('lookup_rate_button')));
        await tester.pumpAndSettle();

        final heading = find.text('YOUR RATES');
        final savedRow = find.byKey(const Key('your_rate_row_interior-paint'));
        expect(heading, findsOneWidget);
        expect(savedRow, findsOneWidget);
        expect(
          tester.getTopLeft(heading).dy,
          lessThan(tester.getTopLeft(savedRow).dy),
        );
      });

      testWidgets('opens the sheet even when the estimate cannot be loaded', (
        tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.material);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('shows the estimate total before and after the line', (
        tester,
      ) async {
        await openMaterialSheet(tester);

        await fillValidMaterialForm(tester);

        expect(find.text(r'$171.60'), findsOneWidget);
        expect(find.text(r' total  $2,993.62 →'), findsOneWidget);
        expect(find.text(r'$3,165.22'), findsOneWidget);
      });

      testWidgets('adding saves the line, closes the sheet and shows the '
          'toast', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);

        await addLine(tester);

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
        final saved = database.costItems.rows.single;
        expect(saved['estimate_id'], testEstimationId);
        expect(saved['item_name'], 'Interior paint');
        expect(saved['item_total_cost'], 171.6);
      });

      testWidgets('dismissing the sheet while saving still confirms the add', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.writeGate = Completer();

        await tester.tap(addButton());
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsNothing);

        database.costItems.writeGate!.complete();
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('a save that fails after the sheet was dismissed shows a red '
          'alert that stays until it is closed', (tester) async {
        CoreToast.enableTimers();
        addTearDown(CoreToast.disableTimers);
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.writeGate = Completer();
        database.costItems.executeError = StateError('disk full');

        await tester.tap(addButton());
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        database.costItems.writeGate!.complete();
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text(l10n.addToEstimateFailedError), findsOneWidget);
        expect(find.text('Added to Bedroom 2'), findsNothing);
        await tester.pump(kToastDismissDuration);
        expect(find.text(l10n.addToEstimateFailedError), findsOneWidget);

        await tester.tap(find.byKey(const Key('toast_close_button')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.addToEstimateFailedError), findsNothing);
      });

      testWidgets('a swipe down on the form with a name typed asks to discard '
          'the line', (tester) async {
        await openMaterialSheet(tester);
        await tester.enterText(
          find.byKey(const Key('material_name_field')),
          'Interior paint',
        );

        await tester.fling(
          find.byKey(const Key('material_name_field')),
          const Offset(0, 300),
          1500,
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.discardLineDialogTitle), findsOneWidget);
        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('a swipe down on the handle with a name typed asks to '
          'discard the line', (tester) async {
        await openMaterialSheet(tester);
        await tester.enterText(
          find.byKey(const Key('material_name_field')),
          'Interior paint',
        );

        await tester.fling(
          find.byKey(GuardedQuickSheet.handleKey),
          const Offset(0, 300),
          1500,
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.discardLineDialogTitle), findsOneWidget);
        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('a swipe down on the handle closes the sheet when nothing '
          'was typed', (tester) async {
        await openMaterialSheet(tester);

        await tester.fling(
          find.byKey(GuardedQuickSheet.handleKey),
          const Offset(0, 300),
          1500,
        );
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
      });

      testWidgets('closing the sheet without adding shows no toast', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.textContaining('Added to'), findsNothing);
        expect(database.costItems.executeCalls, isEmpty);
      });

      testWidgets('keeps the sheet open with its values and shows an error '
          'when the save fails, then adds on a second try', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.executeError = StateError('disk full');

        await addLine(tester);

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('Interior paint'), findsOneWidget);
        expect(find.text(l10n.addToEstimateFailedError), findsOneWidget);
        expect(find.text('Added to Bedroom 2'), findsNothing);

        database.costItems.executeError = null;
        await addLine(tester);

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      void serverWillHaveTheAddedLine() {
        Modular.replaceInstance<IdGenerator>(FakeIdGeneratorImpl());
      }

      void serverHasTheAddedLine() {
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
          CostItemTestDataMapFactory.createMaterialItemData(
            id: FakeIdGeneratorImpl.idAt(1),
            estimateId: testEstimationId,
            itemName: 'Interior paint',
            itemTotalCost: 156,
          ),
        ]);
      }

      String? highlightedLine(WidgetTester tester) =>
          BlocProvider.of<AddedLineHighlightCubit>(
            tester.element(find.byType(Scaffold).first),
          ).state;

      testWidgets('marks the line just added', (tester) async {
        await openMaterialSheet(tester);
        expect(highlightedLine(tester), isNull);
        await fillValidMaterialForm(tester);

        await addLine(tester);

        expect(highlightedLine(tester), isNotNull);
      });

      testWidgets('says Added to the estimate when the server has the line '
          'within 2 seconds', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();
        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsNothing);
        database.costItems.finishUpload(
          database.costItems.rows.single['id']! as String,
        );
        await tester.pumpAndSettle();

        expect(find.text('Added to Bedroom 2'), findsOneWidget);
        expect(find.text(l10n.addedOnThisPhoneToast), findsNothing);
      });

      testWidgets('shows no toast when the screen is left while waiting for '
          'the server', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        await tester.tap(addButton());
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox());
        serverReceivesEveryLine();
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text(l10n.addedOnThisPhoneToast), findsNothing);
      });

      testWidgets('says Added on this phone at once with no signal', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        network.setStatus(NetworkStatus.offline);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text(l10n.addedOnThisPhoneToast), findsOneWidget);
        expect(find.text('Added to Bedroom 2'), findsNothing);
      });

      testWidgets('marks a line added on this phone Not synced, with the sync '
          'line at the top of the list, until the server has it', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        final line = database.costItems.rows.single['id']! as String;
        expect(find.byKey(Key('cost_line_not_synced_$line')), findsOneWidget);
        final syncLine = find.byKey(CostSectionsList.syncNoteKey);
        expect(
          tester.widget<Text>(syncLine).data,
          '1 line not synced yet. You can send once it syncs.',
        );
        expect(
          find.descendant(
            of: find.byType(CostSectionsList),
            matching: syncLine,
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(AddCostBottomBar),
            matching: syncLine,
          ),
          findsNothing,
        );
        expect(
          tester.getBottomLeft(syncLine).dy,
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(const Key('cost_section_header_material')),
                )
                .dy,
          ),
        );

        database.costItems.finishUpload(line);
        await tester.pumpAndSettle();

        expect(find.byKey(Key('cost_line_not_synced_$line')), findsNothing);
        expect(syncLine, findsNothing);
        expect(find.byKey(Key('cost_line_$line')), findsOneWidget);
      });

      testWidgets('shows the new line in the Materials section and moves its '
          'subtotal', (tester) async {
        serverWillHaveTheAddedLine();
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        final subtotalBefore = tester
            .widget<Text>(
              find.byKey(const Key('cost_section_subtotal_material')),
            )
            .data;
        serverHasTheAddedLine();

        await addLine(tester);

        final line = highlightedLine(tester)!;
        expect(find.byKey(Key('cost_line_$line')), findsOneWidget);
        expect(find.text('Interior paint'), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_section_subtotal_material')),
              )
              .data,
          isNot(subtotalBefore),
        );
        expect(
          find.byKey(CostSectionsList.examplesKey(CostItemType.material)),
          findsNothing,
        );
      });

      testWidgets('tapping the new line clears its highlight', (tester) async {
        serverWillHaveTheAddedLine();
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        serverHasTheAddedLine();
        await addLine(tester);
        final line = highlightedLine(tester)!;

        await tester.tap(find.byKey(Key('cost_line_$line')));
        await tester.pumpAndSettle();

        expect(highlightedLine(tester), isNull);
      });

      testWidgets('moves the mark to the next line added, even for the same '
          'material', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        await addLine(tester);
        final first = highlightedLine(tester);

        await tapAddCost(tester, CostItemType.material);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();
        await fillValidMaterialForm(tester);
        await addLine(tester);

        expect(highlightedLine(tester), isNotNull);
        expect(highlightedLine(tester), isNot(first));
        expect(database.costItems.rows, hasLength(2));
      });

      testWidgets('marks nothing when the save fails or the sheet is just '
          'closed', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.executeError = StateError('disk full');
        await addLine(tester);
        expect(highlightedLine(tester), isNull);

        database.costItems.executeError = null;
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(highlightedLine(tester), isNull);
      });

      testWidgets('is not brought back when the screen is opened again', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        await addLine(tester);
        expect(highlightedLine(tester), isNotNull);

        await tester.pumpWidget(const SizedBox());
        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(highlightedLine(tester), isNull);
      });

      testWidgets('discarding after a failed save leaves no error behind'
          ' on the page', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.executeError = StateError('disk full');
        await addLine(tester);
        expect(
          find.descendant(
            of: find.byKey(AddToEstimateFooter.errorKey),
            matching: find.text(l10n.addToEstimateFailedError),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text(l10n.addToEstimateFailedError), findsNothing);
      });

      testWidgets('a second tap on Add while saving does not save twice', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.writeGate = Completer();

        await tester.tap(addButton());
        await tester.pump();
        await tester.tap(addButton(), warnIfMissed: false);
        await tester.pump();
        database.costItems.writeGate!.complete();
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(database.costItems.executeCalls, hasLength(1));
      });
    });

    group('Editing a line', () {
      Future<void> openLine(
        WidgetTester tester,
        List<Map<String, dynamic>> lines,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, lines);
        await pumpAppAtRoute(tester, testEstimationRoute);
      }

      Map<String, dynamic> scissorLift() =>
          CostItemTestDataMapFactory.createEquipmentItemData(
            id: 'q1',
            estimateId: testEstimationId,
            itemName: 'Scissor lift',
            duration: 3.0,
            dailyRate: 200.0,
            itemTotalCost: 600.0,
          );

      Finder lineRow(String id) => find.byKey(Key('cost_line_frame_$id'));

      testWidgets('tapping an equipment line opens its sheet, filled in', (
        tester,
      ) async {
        await openLine(tester, [scissorLift()]);

        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text(l10n.saveThisLineButton), findsOneWidget);
        expect(find.text('Scissor lift'), findsWidgets);
      });

      testWidgets('saving a change shows the new total on the line and adds '
          'no line or toast', (tester) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(
          find.descendant(of: lineRow('q1'), matching: find.text(r'$800.00')),
          findsOneWidget,
        );
        expect(find.text('Added to Bedroom 2'), findsNothing);
        expect(
          fakeSupabase
              .getMethodCallsFor('insert')
              .where((c) => c['table'] == DatabaseConstants.costItemsTable),
          isEmpty,
        );
      });

      testWidgets('a saved change does not mark the line as just added', (
        tester,
      ) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pumpAndSettle();

        expect(
          BlocProvider.of<AddedLineHighlightCubit>(
            tester.element(find.byType(Scaffold).first),
          ).state,
          isNull,
        );
      });

      testWidgets('deleting takes the line off the list', (tester) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(lineRow('q1'), findsNothing);
        expect(find.text(l10n.costSectionExamplesEquipment), findsOneWidget);
      });

      testWidgets('a save that fails after the sheet was closed shows the '
          'change was not saved and keeps the line', (tester) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pumpAndSettle();
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnUpdate = true;
        fakeSupabase.updateExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.updateErrorMessage = 'Connection failed';

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.saveLineFailedError), findsOneWidget);
        expect(find.text(l10n.deleteLineFailedError), findsNothing);
        expect(
          find.descendant(of: lineRow('q1'), matching: find.text(r'$600.00')),
          findsOneWidget,
        );
      });

      testWidgets('a delete that fails after the sheet was closed shows the '
          'line was not deleted and keeps the line', (tester) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnDelete = true;
        fakeSupabase.deleteExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.deleteErrorMessage = 'Connection failed';

        await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.deleteLineFailedError), findsOneWidget);
        expect(find.text(l10n.saveLineFailedError), findsNothing);
        expect(lineRow('q1'), findsOneWidget);
      });

      testWidgets('two quick taps on a line open one sheet', (tester) async {
        await openLine(tester, [scissorLift()]);

        final tapRow = tester
            .widget<CostLineRow>(find.byType(CostLineRow))
            .onTap!;
        tapRow();
        tapRow();
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('a line can be opened again once its sheet is closed', (
        tester,
      ) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      Map<String, dynamic> drywall() =>
          CostItemTestDataMapFactory.createMaterialItemData(
            id: 'm1',
            estimateId: testEstimationId,
            itemName: 'Drywall sheets',
            unitPrice: 100.0,
            quantity: 5.0,
            itemTotalCost: 500.0,
          );

      String barTotal(WidgetTester tester) =>
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data!;

      testWidgets('tapping a material line opens its sheet, filled in', (
        tester,
      ) async {
        await openLine(tester, [drywall()]);

        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text(l10n.saveThisLineButton), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SheetHeader),
            matching: find.text('Drywall sheets'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('saving a change to a material line shows its new total '
          'and adds no line or toast', (tester) async {
        await openLine(tester, [drywall()]);
        expect(barTotal(tester), r'$500.00');
        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('material_quantity_field')),
          '7',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(
          find.descendant(of: lineRow('m1'), matching: find.text(r'$700.00')),
          findsOneWidget,
        );
        expect(barTotal(tester), r'$700.00');
        expect(find.text('Added to Bedroom 2'), findsNothing);
        expect(
          BlocProvider.of<AddedLineHighlightCubit>(
            tester.element(find.byType(Scaffold).first),
          ).state,
          isNull,
        );
      });

      testWidgets('deleting a material line takes it off the list', (
        tester,
      ) async {
        await openLine(tester, [drywall()]);
        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(lineRow('m1'), findsNothing);
        expect(barTotal(tester), r'$0.00');
      });

      testWidgets('a save that fails after the sheet was closed shows the '
          'change was not saved and keeps the material line', (tester) async {
        await openLine(tester, [drywall()]);
        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('material_quantity_field')),
          '7',
        );
        await tester.pumpAndSettle();
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnUpdate = true;
        fakeSupabase.updateExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.updateErrorMessage = 'Connection failed';

        await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.saveLineFailedError), findsOneWidget);
        expect(find.text(l10n.deleteLineFailedError), findsNothing);
        expect(
          find.descendant(of: lineRow('m1'), matching: find.text(r'$500.00')),
          findsOneWidget,
        );
      });

      testWidgets('a delete that fails after the sheet was closed shows the '
          'line was not deleted and keeps the material line', (tester) async {
        await openLine(tester, [drywall()]);
        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnDelete = true;
        fakeSupabase.deleteExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.deleteErrorMessage = 'Connection failed';

        await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.deleteLineFailedError), findsOneWidget);
        expect(find.text(l10n.saveLineFailedError), findsNothing);
        expect(lineRow('m1'), findsOneWidget);
      });

      testWidgets('a material line and an equipment line cannot both be '
          'opened at once', (tester) async {
        await openLine(tester, [drywall(), scissorLift()]);

        final rows = tester.widgetList<CostLineRow>(find.byType(CostLineRow));
        for (final row in rows) {
          row.onTap!();
        }
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('tapping a labor line opens no sheet yet', (tester) async {
        await openLine(tester, [
          CostItemTestDataMapFactory.createLaborItemData(
            id: 'l1',
            estimateId: testEstimationId,
            itemName: 'Framing crew',
          ),
        ]);

        await tester.tap(lineRow('l1'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
      });

      testWidgets('closing an untouched sheet leaves the line as it was', (
        tester,
      ) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(fakeSupabase.getMethodCallsFor('update'), isEmpty);
        expect(lineRow('q1'), findsOneWidget);
      });
    });

    group('Unfinished line', () {
      tearDown(() => setUserSpaceTestValues({}));

      UnfinishedCostLine paintLine({
        String estimateId = testEstimationId,
        String? costItemId,
      }) => UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: estimateId,
        costItemId: costItemId,
        itemName: 'Interior paint',
        quantity: 3,
        unit: Unit.gallons,
        rate: 52,
        // The estimation module reads the phone's real clock, so the
        // line must be younger than 7 days by that clock.
        updatedAt: DateTime.now(),
      );

      Future<void> openWith(
        WidgetTester tester,
        UnfinishedCostLine line, {
        bool withSavedLines = true,
      }) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        if (withSavedLines) {
          seedEstimate();
        } else {
          fakeSupabase.addTableData(DatabaseConstants.costEstimatesTable, [
            EstimationTestDataMapFactory.createFakeEstimationData(
              id: testEstimationId,
            ),
          ]);
        }
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () => setUserSpaceTestValues({
            'unfinished_cost_line.test-credential-id': jsonEncode(
              line.toJson(),
            ),
          }),
        );
      }

      Finder unfinishedRow() => find.byKey(UnfinishedCostLineRow.rowKey);

      String materialsSubtotal(WidgetTester tester) => tester
          .widget<Text>(find.byKey(const Key('cost_section_subtotal_material')))
          .data!;

      testWidgets('shows the line first in Materials and leaves it out of the '
          'subtotal', (tester) async {
        await openWith(tester, paintLine());

        expect(unfinishedRow(), findsOneWidget);
        expect(
          tester.getTopLeft(unfinishedRow()).dy,
          lessThan(
            tester.getTopLeft(find.byKey(const Key('cost_line_seed-1'))).dy,
          ),
        );
        expect(materialsSubtotal(tester), r'$2,993.62');
      });

      testWidgets('does not show a line typed for another estimate', (
        tester,
      ) async {
        await openWith(tester, paintLine(estimateId: 'other-estimate'));

        expect(unfinishedRow(), findsNothing);
      });

      testWidgets('reads the line again when a sheet closes with no '
          'change', (tester) async {
        await openWith(tester, paintLine(estimateId: 'other-estimate'));
        expect(unfinishedRow(), findsNothing);
        await tester.tap(find.byKey(const Key('cost_line_seed-1')));
        await tester.pumpAndSettle();

        await Modular.get<UnfinishedCostLineRepository>().save(paintLine());
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(unfinishedRow(), findsOneWidget);
      });

      testWidgets('keeps + Add cost in the bar when the only line is '
          'unfinished', (tester) async {
        await openWith(tester, paintLine(), withSavedLines: false);

        expect(unfinishedRow(), findsOneWidget);
        expect(find.byKey(AddCostBottomBar.addCostButtonKey), findsOneWidget);
        expect(
          find.byKey(CostSectionsList.addFirstCostButtonKey),
          findsNothing,
        );
      });

      testWidgets('a tap opens the sheet filled in, and Discard removes the '
          'row', (tester) async {
        await openWith(tester, paintLine());

        await tester.tap(unfinishedRow());
        await tester.pumpAndSettle();
        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text(l10n.addToEstimateButton), findsOneWidget);

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();
        expect(find.text(l10n.discardLineDialogTitle), findsOneWidget);
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(unfinishedRow(), findsNothing);
      });

      testWidgets('a quick second tap on the row opens one sheet', (
        tester,
      ) async {
        await openWith(tester, paintLine());

        final tapRow = tester.widget<CostLineCardFrame>(unfinishedRow()).onTap!;
        tapRow();
        tapRow();
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('a change to a saved line deleted since opens as a new '
          'line', (tester) async {
        await openWith(tester, paintLine(costItemId: 'deleted-line'));

        await tester.tap(unfinishedRow());
        await tester.pumpAndSettle();

        expect(find.text(l10n.newMaterialCostSheetTitle), findsOneWidget);
        expect(find.text(l10n.addToEstimateButton), findsOneWidget);
      });

      testWidgets('Keep editing keeps the row once the sheet is closed later', (
        tester,
      ) async {
        await openWith(tester, paintLine());
        await tester.tap(unfinishedRow());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(ConfirmationDialog.primaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(unfinishedRow(), findsOneWidget);
      });

      testWidgets('Add to estimate adds the line and removes the row', (
        tester,
      ) async {
        Modular.replaceInstance<IdGenerator>(FakeIdGeneratorImpl());
        await openWith(tester, paintLine());
        await tester.tap(unfinishedRow());
        await tester.pumpAndSettle();
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
          CostItemTestDataMapFactory.createMaterialItemData(
            id: FakeIdGeneratorImpl.idAt(1),
            estimateId: testEstimationId,
            itemName: 'Interior paint',
            itemTotalCost: 171.6,
          ),
        ]);

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pumpAndSettle();
        for (final row in database.costItems.rows) {
          database.costItems.finishUpload(row['id']! as String);
        }
        await tester.pump();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(unfinishedRow(), findsNothing);
        expect(
          find.byKey(Key('cost_line_${FakeIdGeneratorImpl.idAt(1)}')),
          findsOneWidget,
        );
      });
    });
  });
}
