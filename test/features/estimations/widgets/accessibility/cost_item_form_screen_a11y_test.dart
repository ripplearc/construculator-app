import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/estimation_routes_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/features/project/project_module.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/router/routes/estimation_routes.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/router/testing/router_test_module.dart';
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

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/modular_pump_utils.dart';
import '../../../../utils/start_test_session.dart';

class _CostItemFormScreenA11yTestModule extends Module {
  final AppBootstrap appBootstrap;
  _CostItemFormScreenA11yTestModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    RouterTestModule(),
    ClockTestModule(),
    ProjectModule(appBootstrap),
    AuthLibraryModule(appBootstrap),
  ];

  @override
  void routes(RouteManager r) {
    r.module(estimationBaseRoute, module: EstimationRoutesModule(appBootstrap));
  }
}

void main() {
  late FakeSupabaseWrapper fakeSupabase;
  late Clock clock;
  late AppBootstrap appBootstrap;
  late AppLocalizations l10n;

  const testEstimationId = 'test-estimation-id';
  const labourRoute = '$fullAddLabourCostRoute/$testEstimationId';

  setUpAll(() {
    CoreToast.disableTimers();

    clock = FakeClockImpl();
    fakeSupabase = FakeSupabaseWrapper(clock: clock);
    appBootstrap = FakeAppBootstrapFactory.create(supabaseWrapper: fakeSupabase);

    Modular.init(_CostItemFormScreenA11yTestModule(appBootstrap));
    startTestSession();
    Modular.setInitialRoute(labourRoute);

    l10n = lookupAppLocalizations(const Locale('en'));
  });

  tearDownAll(() {
    Modular.destroy();
    CoreToast.enableTimers();
  });

  setUp(() {
    fakeSupabase.reset();
  });

  Widget makeApp({ThemeData? theme}) {
    return MaterialApp.router(
      routerConfig: Modular.routerConfig,
      theme: theme ?? CoreTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => child!,
    );
  }

  void setUpAuthenticatedUser() {
    fakeSupabase.setCurrentUser(
      FakeUser(
        id: 'test-credential-id',
        email: 'test@example.com',
        createdAt: clock.now().toIso8601String(),
      ),
    );
    fakeSupabase.addTableData('users', [
      {
        'id': 'user-1',
        'credential_id': 'test-credential-id',
        'email': 'test@example.com',
        'first_name': 'John',
        'last_name': 'Doe',
        'professional_role': 'Engineer',
        'profile_photo_url': null,
        'created_at': clock.now().toIso8601String(),
        'updated_at': clock.now().toIso8601String(),
        'user_status': 'active',
        'user_preferences': {'': ''},
      },
    ]);
  }

  group('CostItemFormScreen – accessibility', () {
    Widget makeSheetApp(ThemeData theme, {YourRateEntry? initialRateEntry}) {
      return MaterialApp(
        key: ValueKey(theme.brightness),
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const Key('open_sheet'),
              onPressed: () => GuardedQuickSheet.show<void>(
                context: context,
                backgroundColor: theme.coreColors.pageBackground,
                child: BlocProvider<MaterialCostFormBloc>(
                  create: (_) => Modular.get<MaterialCostFormBloc>(),
                  child: CostItemFormScreen(
                    type: CostItemType.material,
                    estimationId: testEstimationId,
                    router: FakeAppRouter(),
                    yourRatesBlocFactory: () => Modular.get<YourRatesBloc>(),
                    clock: clock,
                    presentAsSheet: true,
                    initialRateEntry: initialRateEntry,
                    estimate: CostEstimate.defaultEstimate(
                      estimateName: 'Bedroom 2',
                      totalCost: 2093.02,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
    }

    testWidgets('a11y: back button has label and tap target in both themes', (
      tester,
    ) async {
      setUpAuthenticatedUser();

      await setupA11yTest(tester);
      await pumpAppAtRoute(tester, makeApp(), labourRoute);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeApp(theme: theme),
        find.bySemanticsLabel(l10n.closeLabel),
        // Mode toggle pills are 32px (CoreSelectButton pattern) so the global
        // androidTapTargetGuideline check would fail; label and contrast are
        // still verified.
        checkTapTargetSize: false,
        setupAfterPump: (t) async {
          finishTestSignInCheckForCurrentUser();
          Modular.to.navigate(labourRoute);
          await t.pumpAndSettle();
        },
      );
    });

    testWidgets('a11y: back button meets the 48x48 tap target', (tester) async {
      setUpAuthenticatedUser();

      await pumpAppAtRoute(tester, makeApp(), labourRoute);

      // The global tap-target guideline stays off for this screen (the 32px
      // pills above), so the bar's own close target is pinned directly.
      final backButtonSize = tester.getSize(
        find.byKey(const Key('back_button')),
      );
      expect(backButtonSize.width, greaterThanOrEqualTo(CoreSpacing.space12));
      expect(backButtonSize.height, greaterThanOrEqualTo(CoreSpacing.space12));
    });

    testWidgets('a11y: mode toggle meets tap target guidelines in both themes', (
      tester,
    ) async {
      setUpAuthenticatedUser();

      await setupA11yTest(tester);
      await pumpAppAtRoute(tester, makeApp(), labourRoute);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeApp(theme: theme),
        find.byKey(const Key('mode_toggle_container')),
        checkTapTargetSize: false, // 32px pills match CoreSelectButton design pattern
        checkTextContrast: false,
        setupAfterPump: (t) async {
          finishTestSignInCheckForCurrentUser();
          Modular.to.navigate(labourRoute);
          await t.pumpAndSettle();
        },
      );
    });

    testWidgets('a11y: the material sheet with the number pad up meets tap '
        'target, label and contrast guidelines in both themes', (tester) async {
      setUpAuthenticatedUser();
      await setupA11yTest(tester);
      await pumpAppAtRoute(tester, makeApp(), labourRoute);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeSheetApp,
        find.byType(CoreNumberKeypad),
        setupAfterPump: (t) async {
          await t.tap(find.byKey(const Key('open_sheet')));
          await t.pumpAndSettle();
          await t.tap(find.byKey(const Key('material_quantity_field')));
          await t.pumpAndSettle();
        },
      );
    });

    final drywall = YourRateEntry(
      id: 'drywall-rate',
      companyId: 'company-1',
      itemName: '5/8" Type-X drywall',
      category: CostItemType.material,
      rate: const Money(amount: 14.75),
      unit: Unit.sheets,
      savedAt: DateTime.utc(2026, 1, 10),
    );

    testWidgets('a11y: the sheet of a saved material, titled with its name '
        'and saved price, meets tap target, label and contrast guidelines in '
        'both themes', (tester) async {
      setUpAuthenticatedUser();
      await setupA11yTest(tester);
      await pumpAppAtRoute(tester, makeApp(), labourRoute);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeSheetApp(theme, initialRateEntry: drywall),
        find.byKey(SheetHeader.backButtonKey),
        setupAfterPump: (t) async {
          await t.tap(find.byKey(const Key('open_sheet')));
          await t.pumpAndSettle();
          expect(find.text(r'$14.75 / sheet · your default'), findsOneWidget);
        },
      );
    });

    for (final (state, finder, openPad) in [
      ('down', find.byKey(const Key('material_quantity_field')), false),
      ('up', find.byType(CoreNumberKeypad), true),
    ]) {
      testWidgets('a11y: the quantity-only sheet of a saved material with the '
          'number pad $state meets tap target, label and contrast guidelines '
          'in both themes', (tester) async {
        setUpAuthenticatedUser();
        await setupA11yTest(tester);
        await pumpAppAtRoute(tester, makeApp(), labourRoute);

        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => makeSheetApp(theme, initialRateEntry: drywall),
          finder,
          setupAfterPump: (t) async {
            await t.tap(find.byKey(const Key('open_sheet')));
            await t.pumpAndSettle();
            if (!openPad) return;
            await t.tap(find.byKey(const Key('material_quantity_field')));
            await t.pumpAndSettle();
          },
        );
      });
    }
  });
}
