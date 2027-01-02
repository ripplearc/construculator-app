import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/equipment_cost_form_bloc/equipment_cost_form_bloc.dart';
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
import '../../../../utils/fake_your_rates_database.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../../../utils/start_test_session.dart';

void main() {
  const shortPhone = Size(320, 640);
  const middlePhone = Size(360, 740);
  const keyboardHeight = 300.0;

  final backhoeJobRate = YourRateEntry(
    id: 'backhoe-rate',
    companyId: 'company-1',
    itemName: 'Backhoe',
    category: CostItemType.equipment,
    rate: const Money(amount: 520),
    savedAt: DateTime.utc(2026, 1, 10),
    equipmentMethod: EquipmentPricingMethod.job,
  );
  final scissorLift = EquipmentCostItem(
    id: 'item-1',
    estimateId: 'estimate-1',
    itemName: 'Scissor lift',
    calculation: const {'daily_rate': 200.0, 'duration': 3.0},
    itemTotalCost: 685.0,
    createdAt: DateTime.utc(2024),
    updatedAt: DateTime.utc(2024),
    currency: 'USD',
    pricingMethod: EquipmentPricingMethod.day,
    rateStatus: RateStatus.ownRateConfirmed,
    duration: 3.0,
    dailyRate: const Money(amount: 200.0),
    deliveryFee: const Money(amount: 85.0),
  );

  const nameKey = Key('equipment_name_field');
  const durationKey = Key('duration_field');
  const rateKey = Key('rate_field');
  const amountKey = Key('amount_field');
  final card = find.byKey(AddToEstimateFooter.panelKey);
  final button = find.byKey(AddToEstimateFooter.buttonKey);
  final deleteButton = find.byKey(AddToEstimateFooter.deleteButtonKey);

  setUpAll(() {
    Modular.init(
      EstimationModule(
        FakeAppBootstrapFactory.create(
          supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
        ),
      ),
    );
    startTestSession();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(FakeYourRatesDatabase());
  });

  tearDownAll(Modular.dispose);

  // Roboto, as on a phone: the test font makes the rows taller.
  setUp(loadAppFontsAll);

  Finder formAround(Finder part) =>
      find.ancestor(of: part, matching: find.byType(SingleChildScrollView));

  void expectWholeInView(WidgetTester tester, Finder part, Finder form) {
    final rect = tester.getRect(part);
    final view = tester.getRect(form);
    expect(rect.top, greaterThanOrEqualTo(view.top));
    expect(rect.bottom, lessThanOrEqualTo(view.bottom));
  }

  void expectAboveKeyboard(WidgetTester tester, Finder control, Size size) {
    expect(control.hitTestable(), findsOneWidget);
    expect(
      tester.getRect(control).bottom,
      lessThanOrEqualTo(size.height - keyboardHeight),
    );
  }

  // At large text the Rate row is too wide for a small phone (CA-1683), so an
  // overflow to the right does not fail these tests. Any other error does.
  Future<void> expectOnlyTheRateRowTooWide(Future<void> Function() act) async {
    final errors = <String>[];
    final reportError = FlutterError.onError;
    FlutterError.onError = (details) => errors.add(details.exceptionAsString());
    try {
      await act();
    } finally {
      FlutterError.onError = reportError;
    }
    expect(errors, everyElement(endsWith('pixels on the right.')));
  }

  Future<void> openSheet(
    WidgetTester tester, {
    required Size size,
    required double textScale,
    YourRateEntry? savedRate,
    EquipmentCostItem? editedItem,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final bloc = Modular.get<EquipmentCostFormBloc>();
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
                child: BlocProvider<EquipmentCostFormBloc>.value(
                  value: bloc,
                  child: CostItemFormScreen(
                    type: CostItemType.equipment,
                    estimationId: 'estimate-1',
                    router: FakeAppRouter(),
                    yourRatesBlocFactory: () => Modular.get<YourRatesBloc>(),
                    clock: FakeClockImpl(),
                    presentAsSheet: true,
                    initialRateEntry: savedRate,
                    editedEquipmentItem: editedItem,
                    estimate: CostEstimate.defaultEstimate(
                      estimateName: 'Bedroom 2',
                      totalCost: 2993.62,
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

  Future<void> enter(WidgetTester tester, Key field, String text) async {
    await tester.enterText(find.byKey(field), text);
    await tester.pumpAndSettle();
  }

  Future<void> fillDayForm(WidgetTester tester) async {
    await enter(tester, nameKey, 'Scissor lift');
    await enter(tester, durationKey, '4');
    await enter(tester, rateKey, '145');
  }

  Future<void> openKeyboardOn(WidgetTester tester, Key field) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(field));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byKey(field));
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight);
    await tester.pumpAndSettle();
  }

  group('on a 320 x 640 phone at 200% text, with the keyboard closed', () {
    testWidgets('a new form has room for the name and the pinned card', (
      tester,
    ) async {
      final form = formAround(find.byKey(nameKey));
      await expectOnlyTheRateRowTooWide(
        () => openSheet(tester, size: shortPhone, textScale: 2),
      );

      expect(find.descendant(of: form, matching: card), findsNothing);
      expectWholeInView(tester, find.byKey(nameKey), form);
      expect(tester.getRect(card).top, greaterThan(tester.getRect(form).top));
      expect(button.hitTestable(), findsOneWidget);
    });

    testWidgets('a delivery fee makes the card too tall to pin: it scrolls '
        'with the form, and the end of the form shows it whole', (
      tester,
    ) async {
      final form = formAround(find.byKey(nameKey));
      final deliveryRow = find.byKey(const Key('delivery_fee_row'));
      await expectOnlyTheRateRowTooWide(() async {
        await openSheet(tester, size: shortPhone, textScale: 2);
        await fillDayForm(tester);
        expect(find.descendant(of: form, matching: card), findsNothing);

        await tester.ensureVisible(deliveryRow);
        await tester.tap(deliveryRow);
        await tester.pumpAndSettle();
        await enter(tester, const Key('delivery_fee_field'), '85');
        expect(find.descendant(of: form, matching: card), findsOneWidget);

        await tester.drag(form, const Offset(0, -1500));
        await tester.pumpAndSettle();
      });

      expectWholeInView(tester, card, form);
      expect(button.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(button).top - tester.getRect(card).bottom,
        CoreSpacing.space4,
      );
    });
  });

  testWidgets('a 360 x 680 phone at 200% text has no room to pin the card over '
      'the amount of a saved job rate: it scrolls with the form', (
    tester,
  ) async {
    final form = formAround(find.byKey(amountKey));
    await expectOnlyTheRateRowTooWide(
      () => openSheet(
        tester,
        size: const Size(360, 680),
        textScale: 2,
        savedRate: backhoeJobRate,
      ),
    );

    expect(find.descendant(of: form, matching: card), findsOneWidget);
    expect(button.hitTestable(), findsOneWidget);
  });

  testWidgets("a tap on the card keeps the phone's keyboard open", (
    tester,
  ) async {
    await openSheet(tester, size: const Size(412, 917), textScale: 1);
    await openKeyboardOn(tester, nameKey);
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tapAt(tester.getTopLeft(card) + const Offset(30, 6));
    await tester.pumpAndSettle();

    expect(tester.testTextInput.isVisible, isTrue);
  });

  group('at 200% text, over the keyboard', () {
    for (final size in const [shortPhone, middlePhone]) {
      final phone = '${size.width.toInt()} x ${size.height.toInt()} phone';

      for (final (label, field) in const [
        ('name', nameKey),
        ('duration', durationKey),
        ('rate', rateKey),
      ]) {
        testWidgets('with the form filled in, a $phone keeps the $label and '
            'the button in view, and the card scrolls with the form', (
          tester,
        ) async {
          final form = formAround(find.byKey(nameKey));
          await expectOnlyTheRateRowTooWide(() async {
            await openSheet(tester, size: size, textScale: 2);
            await fillDayForm(tester);
            await openKeyboardOn(tester, field);
          });

          expect(find.descendant(of: form, matching: card), findsOneWidget);
          expectWholeInView(
            tester,
            find.descendant(
              of: find.byKey(field),
              matching: find.byType(EditableText),
            ),
            form,
          );
          expectAboveKeyboard(tester, button, size);
        });
      }
    }

    testWidgets('a 360 x 740 phone keeps the amount of a saved job rate and '
        'the button in view', (tester) async {
      final form = formAround(find.byKey(amountKey));
      await expectOnlyTheRateRowTooWide(() async {
        await openSheet(
          tester,
          size: middlePhone,
          textScale: 2,
          savedRate: backhoeJobRate,
        );
        await openKeyboardOn(tester, amountKey);
      });

      expect(find.descendant(of: form, matching: card), findsOneWidget);
      expectWholeInView(
        tester,
        find.descendant(
          of: find.byKey(amountKey),
          matching: find.byType(EditableText),
        ),
        form,
      );
      expectAboveKeyboard(tester, button, middlePhone);
    });

    testWidgets('a line being edited keeps its delete button above the '
        'keyboard on a 360 x 740 phone', (tester) async {
      await expectOnlyTheRateRowTooWide(() async {
        await openSheet(
          tester,
          size: middlePhone,
          textScale: 2,
          editedItem: scissorLift,
        );
        await openKeyboardOn(tester, durationKey);
      });

      expectAboveKeyboard(tester, button, middlePhone);
      expectAboveKeyboard(tester, deleteButton, middlePhone);
    });
  });

  testWidgets('the card is pinned again once the keyboard closes and it fits', (
    tester,
  ) async {
    const phone = Size(360, 640);
    final form = formAround(find.byKey(nameKey));
    await openSheet(tester, size: phone, textScale: 1);
    await enter(tester, nameKey, 'Scissor lift');
    expect(find.descendant(of: form, matching: card), findsNothing);

    await openKeyboardOn(tester, nameKey);
    expect(find.descendant(of: form, matching: card), findsOneWidget);

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.descendant(of: form, matching: card), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(nameKey),
        matching: find.text('Scissor lift'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('on a 412 x 917 phone the card stays pinned, 16 dp under the '
      'delivery row and 16 dp above the button', (tester) async {
    await openSheet(tester, size: const Size(412, 917), textScale: 1);

    expect(
      find.descendant(of: formAround(find.byKey(nameKey)), matching: card),
      findsNothing,
    );
    expect(
      tester.getRect(card).top -
          tester.getRect(find.byKey(const Key('delivery_fee_row'))).bottom,
      CoreSpacing.space4,
    );
    expect(
      tester.getRect(button).top - tester.getRect(card).bottom,
      CoreSpacing.space4,
    );
  });
}
