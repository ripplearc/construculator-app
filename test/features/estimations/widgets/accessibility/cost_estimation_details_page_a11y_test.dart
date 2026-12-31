import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/estimation_routes_module.dart';
import 'package:construculator/features/project/project_module.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';

import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/network_status/network_status_module.dart';
import 'package:construculator/libraries/network_status/testing/fake_network_status_service.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/router/routes/estimation_routes.dart';
import 'package:construculator/libraries/router/testing/router_test_module.dart';
import 'package:construculator/libraries/storage/testing/user_space_test_values.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/clock_test_module.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_your_rates_database.dart';
import '../../../../utils/start_test_session.dart';

class _CostEstimationDetailsPageA11yTestModule extends Module {
  final AppBootstrap appBootstrap;

  _CostEstimationDetailsPageA11yTestModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    RouterTestModule(),
    ClockTestModule(),
    ProjectModule(appBootstrap),
    AuthLibraryModule(appBootstrap),
    NetworkStatusModule(appBootstrap),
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
  const testEstimationRoute = '$fullEstimationDetailsRoute/$testEstimationId';

  setUpAll(() {
    CoreToast.disableTimers();

    clock = FakeClockImpl();
    fakeSupabase = FakeSupabaseWrapper(clock: clock);

    appBootstrap = FakeAppBootstrapFactory.create(
      supabaseWrapper: fakeSupabase,
    );
    Modular.init(_CostEstimationDetailsPageA11yTestModule(appBootstrap));
    Modular.replaceInstance<NetworkStatusService>(FakeNetworkStatusService());
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(FakeYourRatesDatabase());
    Modular.setInitialRoute(testEstimationRoute);
    l10n = lookupAppLocalizations(const Locale('en'));
  });

  tearDownAll(() {
    Modular.destroy();
    CoreToast.enableTimers();
  });

  setUp(() {
    fakeSupabase.reset();
    // The page waits on the unfinished-line store before it shows the lines.
    // The store is one instance for the whole file and chains each read on the
    // last one, so drop it to start this test from a fresh chain, and give it
    // an empty space, since the real phone storage never answers in a test.
    Modular.dispose<UnfinishedCostLineRepository>();
    setUserSpaceTestValues({});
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

  Future<void> pumpAppAtRoute(WidgetTester tester, String route) async {
    await tester.pumpWidget(makeApp());
    await tester.pumpAndSettle();
    finishTestSignInCheckForCurrentUser();
    Modular.to.navigate(route);
    await tester.pumpAndSettle();
  }

  void setUpAuthenticatedUser({
    required String credentialId,
    required String email,
    String userId = 'user-1',
    String? profilePhotoUrl,
  }) {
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

  group('CostEstimationDetailsPage – accessibility', () {
    testWidgets('a11y: back button has label and tap target in both themes', (
      tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await setupA11yTest(tester);
      await pumpAppAtRoute(tester, testEstimationRoute);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeApp(theme: theme),
        find.bySemanticsLabel(l10n.backLabel),
        setupAfterPump: (t) async {
          finishTestSignInCheckForCurrentUser();
          Modular.to.navigate(testEstimationRoute);
          await t.pumpAndSettle();
        },
      );
    });

    testWidgets('a11y: page passes in both themes', (tester) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await setupA11yTest(tester);
      await pumpAppAtRoute(tester, testEstimationRoute);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeApp(theme: theme),
        find.byKey(const Key('cost_sections_list')),
        setupAfterPump: (t) async {
          finishTestSignInCheckForCurrentUser();
          Modular.to.navigate(testEstimationRoute);
          await t.pumpAndSettle();
        },
      );
    });
  });
}
