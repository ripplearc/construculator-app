import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_cost_items_database.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../../../utils/start_test_session.dart';

void main() {
  const shortPhone = Size(320, 640);
  const tallPhone = Size(412, 917);
  final drywall = YourRateEntry(
    id: 'drywall-rate',
    companyId: 'company-1',
    itemName: '5/8" Type-X drywall',
    category: CostItemType.material,
    rate: const Money(amount: 14.75),
    unit: Unit.sheets,
    savedAt: DateTime.utc(2026, 1, 10),
  );
  final quantity = find.byKey(const Key('material_quantity_field'));
  final card = find.byKey(AddToEstimateFooter.panelKey);
  final button = find.byKey(AddToEstimateFooter.buttonKey);
  final numberPad = find.byType(CoreNumberKeypad);
  final form = find
      .ancestor(of: quantity, matching: find.byType(SingleChildScrollView))
      .hitTestable();

  setUpAll(() {
    Modular.init(
      EstimationModule(
        FakeAppBootstrapFactory.create(
          supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
        ),
      ),
    );
    startTestSession();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(FakeCostItemsDatabase());
  });

  tearDownAll(Modular.dispose);

  // Roboto, as on a phone: the test font makes the rows taller.
  setUp(loadAppFontsAll);

  Future<void> openDrywallSheet(
    WidgetTester tester, {
    required Size size,
    required double textScale,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final bloc = Modular.get<MaterialCostFormBloc>();
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: createTestTheme(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const Key('open_sheet'),
              onPressed: () => GuardedQuickSheet.show<void>(
                context: context,
                backgroundColor: CoreTheme.light().coreColors.pageBackground,
                child: BlocProvider<MaterialCostFormBloc>.value(
                  value: bloc,
                  child: CostItemFormScreen(
                    type: CostItemType.material,
                    estimationId: 'estimate-1',
                    router: FakeAppRouter(),
                    yourRatesBlocFactory: () => Modular.get<YourRatesBloc>(),
                    clock: FakeClockImpl(),
                    presentAsSheet: true,
                    initialRateEntry: drywall,
                    estimate: CostEstimate.defaultEstimate(
                      estimateName: 'Bedroom 2',
                      totalCost: 1238.02,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_sheet')));
    await tester.pumpAndSettle();
  }

  Future<void> closePad(WidgetTester tester) async {
    await tester.tap(find.textContaining('Type-X'));
    await tester.pumpAndSettle();
    expect(numberPad, findsNothing);
  }

  void expectWholeInView(WidgetTester tester, Finder part) {
    final rect = tester.getRect(part);
    final view = tester.getRect(form);
    expect(rect.top, greaterThanOrEqualTo(view.top));
    expect(rect.bottom, lessThanOrEqualTo(view.bottom));
  }

  group('on a 320 x 640 phone at 200% text, with the number pad closed', () {
    testWidgets('the typed quantity is whole and in view, and scrolling the '
        'form reaches the card', (tester) async {
      await openDrywallSheet(tester, size: shortPhone, textScale: 2);
      await tester.enterText(quantity, '25');
      await tester.pumpAndSettle();
      await closePad(tester);

      expectWholeInView(tester, quantity);
      expect(button.hitTestable(), findsOneWidget);

      await tester.drag(form, const Offset(0, -600));
      await tester.pumpAndSettle();

      expectWholeInView(tester, card);
      expect(button.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with no number typed, the quantity row is whole and in view', (
      tester,
    ) async {
      await openDrywallSheet(tester, size: shortPhone, textScale: 2);

      expect(numberPad, findsNothing);
      expectWholeInView(tester, quantity);
      expect(button.hitTestable(), findsOneWidget);
    });

    testWidgets('opening and closing the number pad keeps the typed number, '
        'whole and in view', (tester) async {
      await openDrywallSheet(tester, size: shortPhone, textScale: 2);
      await tester.enterText(quantity, '25');
      await tester.pumpAndSettle();
      await closePad(tester);

      await tester.showKeyboard(quantity);
      await tester.pumpAndSettle();
      expect(numberPad, findsOneWidget);
      await closePad(tester);

      expectWholeInView(
        tester,
        find.descendant(of: quantity, matching: find.text('25')),
      );
    });
  });

  testWidgets('on a phone with room, the card stays pinned above the button', (
    tester,
  ) async {
    await openDrywallSheet(tester, size: tallPhone, textScale: 1);
    await tester.enterText(quantity, '25');
    await tester.pumpAndSettle();
    await closePad(tester);

    expect(find.descendant(of: form, matching: card), findsNothing);
    expect(
      tester.getRect(button).top - tester.getRect(card).bottom,
      CoreSpacing.space4,
    );
    expectWholeInView(tester, quantity);
  });
}
