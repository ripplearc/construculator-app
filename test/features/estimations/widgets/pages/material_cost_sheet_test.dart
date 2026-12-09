import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/material_cost_form_fields.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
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
import '../../../../utils/start_test_session.dart';
import '../../../../utils/toast_test_utils.dart';

void main() {
  late FakeSupabaseWrapper fakeSupabase;
  late FakeCostItemsDatabase database;

  setUpAll(() {
    fakeSupabase = FakeSupabaseWrapper(clock: FakeClockImpl());
    database = FakeCostItemsDatabase();
    Modular.init(
      EstimationModule(
        FakeAppBootstrapFactory.create(supabaseWrapper: fakeSupabase),
      ),
    );
    startTestSession();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
  });

  tearDownAll(Modular.dispose);

  setUp(() {
    fakeSupabase.reset();
    database.reset();
  });

  Future<void> openSheet(
    WidgetTester tester, {
    Size size = const Size(412, 917),
    TargetPlatform? platform,
    YourRateEntry? initialRateEntry,
    String? initialName,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final bloc = Modular.get<MaterialCostFormBloc>();
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light().copyWith(platform: platform),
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
                    initialRateEntry: initialRateEntry,
                    initialName: initialName,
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
      ),
    );
    await tester.tap(find.byKey(const Key('open_sheet')));
    await tester.pumpAndSettle();
  }

  // A tap on the title is a tap outside the keys: it closes the number pad,
  // which hides the form's Add button while it is up.
  Future<void> closeNumberPad(WidgetTester tester) async {
    await tester.tap(find.text('New material cost'));
    await tester.pumpAndSettle();
  }

  Future<void> fillAllFields(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const Key('material_name_field')),
      'Interior paint',
    );
    await tester.enterText(
      find.byKey(const Key('material_quantity_field')),
      '3',
    );
    await tester.tap(find.byKey(const Key('material_unit_pill')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('unit_option_gallons')));
    await tester.tap(find.byKey(const Key('unit_option_gallons')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('material_rate_field')), '52');
    await tester.pumpAndSettle();
    await closeNumberPad(tester);
  }

  bool isAddDisabled(WidgetTester tester) {
    final numberPad = find.byType(CoreNumberKeypad);
    if (numberPad.evaluate().isNotEmpty) {
      return !tester.widget<CoreNumberKeypad>(numberPad).isConfirmEnabled;
    }
    return tester
        .widget<CoreButton>(find.byKey(AddToEstimateFooter.buttonKey))
        .isDisabled;
  }

  testWidgets('opens titled "New material cost" with every field empty', (
    tester,
  ) async {
    await openSheet(tester);

    expect(find.text('New material cost'), findsOneWidget);
    expect(find.text('Enter a material name to continue'), findsOneWidget);
    expect(isAddDisabled(tester), isTrue);
  });

  testWidgets('walks the button through each missing field in order', (
    tester,
  ) async {
    await openSheet(tester);

    await tester.enterText(
      find.byKey(const Key('material_name_field')),
      'Interior paint',
    );
    await tester.pumpAndSettle();
    expect(find.text('Enter a quantity to continue'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('material_quantity_field')),
      '3',
    );
    await tester.pumpAndSettle();
    expect(find.text('Needs a unit before it can total'), findsOneWidget);
    await closeNumberPad(tester);
    expect(find.text('Enter a unit to continue'), findsOneWidget);

    await tester.tap(find.byKey(const Key('material_unit_pill')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('unit_option_gallons')));
    await tester.tap(find.byKey(const Key('unit_option_gallons')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a rate to continue'), findsOneWidget);
    expect(find.text('Needs a rate before it can total'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('material_rate_field')), '52');
    await tester.pumpAndSettle();
    expect(find.text('Add to estimate'), findsOneWidget);
    expect(isAddDisabled(tester), isFalse);
  });

  testWidgets('shows what the line adds to the estimate', (tester) async {
    await openSheet(tester);

    await fillAllFields(tester);

    expect(find.text(r'$171.60'), findsOneWidget);
    expect(find.text('incl. 10% waste'), findsOneWidget);
    expect(find.text(r'+$15.60'), findsOneWidget);
    expect(find.text(r'$2,264.62'), findsOneWidget);
  });

  testWidgets('adds the line and closes the sheet', (tester) async {
    await openSheet(tester);
    await fillAllFields(tester);

    await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
    await tester.pumpAndSettle();

    final row = database.rows.single;
    expect(row['estimate_id'], 'estimate-1');
    expect(row['item_name'], 'Interior paint');
    expect(row['item_total_cost'], 171.6);
    expect(row['waste_percent'], 10.0);
    expect(find.text('New material cost'), findsNothing);
  });

  testWidgets('locks the fields and the unit button while the line is '
      'being saved', (tester) async {
    await openSheet(tester);
    await fillAllFields(tester);
    database.writeGate = Completer<void>();

    await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
    await tester.pump();

    for (final key in [
      'material_name_field',
      'material_quantity_field',
      'material_rate_field',
    ]) {
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(Key(key)),
                matching: find.byType(TextField),
              ),
            )
            .readOnly,
        isTrue,
        reason: key,
      );
    }
    await tester.tap(find.byKey(const Key('material_unit_pill')));
    await tester.pump();
    expect(find.text('Select unit'), findsNothing);

    database.writeGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('New material cost'), findsNothing);
  });

  testWidgets('locks the open waste and note fields while the line is being '
      'saved', (tester) async {
    await openSheet(tester);
    await fillAllFields(tester);
    await tester.tap(find.text('Waste 10%', findRichText: true));
    await tester.pumpAndSettle();
    database.writeGate = Completer<void>();

    await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
    await tester.pump();

    for (final key in ['material_waste_field', 'material_note_field']) {
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(Key(key)),
                matching: find.byType(TextField),
              ),
            )
            .readOnly,
        isTrue,
        reason: key,
      );
    }

    database.writeGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('New material cost'), findsNothing);
  });

  testWidgets('keeps the open waste field editable after adding fails', (
    tester,
  ) async {
    database.executeError = StateError('disk full');
    await openSheet(tester);
    await fillAllFields(tester);
    await tester.tap(find.text('Waste 10%', findRichText: true));
    await tester.pumpAndSettle();
    final wasteInput = find.descendant(
      of: find.byKey(const Key('material_waste_field')),
      matching: find.byType(TextField),
    );

    await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
    await tester.pump();
    await tester.pump();
    await tester.enterText(wasteInput, '20');
    await tester.pumpAndSettle();

    expect(find.byKey(AddToEstimateFooter.errorKey), findsOneWidget);
    expect(tester.widget<TextField>(wasteInput).readOnly, isFalse);
    expect(find.text('Waste 20%', findRichText: true), findsOneWidget);
    expect(find.text('incl. 20% waste'), findsOneWidget);
  });

  testWidgets('saves a note typed after Add note as the line description', (
    tester,
  ) async {
    await openSheet(tester);
    await fillAllFields(tester);
    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('material_note_field')),
      'Bedroom walls only',
    );
    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    focus!.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
    await tester.pumpAndSettle();

    final row = database.rows.single;
    expect(row['description'], 'Bedroom walls only');
  });

  testWidgets('saves a note typed after a failed save on the next try', (
    tester,
  ) async {
    database.executeError = StateError('disk full');
    await openSheet(tester);
    await fillAllFields(tester);
    await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(AddToEstimateFooter.errorKey), findsOneWidget);

    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('material_note_field')),
      'Bedroom walls only',
    );
    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    focus!.unfocus();
    await tester.pumpAndSettle();
    database.executeError = null;
    await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
    await tester.pumpAndSettle();

    final row = database.rows.single;
    expect(row['description'], 'Bedroom walls only');
  });

  testWidgets('keeps the sheet and its values when adding fails', (
    tester,
  ) async {
    database.executeError = StateError('disk full');
    await openSheet(tester);
    await fillAllFields(tester);

    await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
    await tester.pump();
    await tester.pump();

    expect(find.text('New material cost'), findsOneWidget);
    expect(find.text('Interior paint'), findsOneWidget);
    expect(isAddDisabled(tester), isFalse);
    await tester.pump(kToastDismissDuration);
  });

  group('closing with something typed', () {
    Finder dialogTitle() => find.byKey(ConfirmationDialog.titleKey);

    Future<void> typeName(WidgetTester tester, String name) async {
      await tester.enterText(
        find.byKey(const Key('material_name_field')),
        name,
      );
      await tester.pumpAndSettle();
    }

    Future<void> tapBack(WidgetTester tester) async {
      await tester.tap(find.byKey(SheetHeader.backButtonKey));
      await tester.pumpAndSettle();
    }

    Future<void> swipeDownOnHandle(WidgetTester tester) async {
      await tester.fling(
        find.byKey(GuardedQuickSheet.handleKey),
        const Offset(0, 300),
        1500,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a swipe down on the handle with a name typed asks to discard '
        'the line', (tester) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');

      await swipeDownOnHandle(tester);

      expect(find.text('Discard this line?'), findsOneWidget);
      expect(find.text('New material cost'), findsOneWidget);
    });

    testWidgets('a swipe down on the handle closes at once when nothing was '
        'typed', (tester) async {
      await openSheet(tester);

      await swipeDownOnHandle(tester);

      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsNothing);
    });

    testWidgets('a slow drag on the handle does not close the sheet', (
      tester,
    ) async {
      await openSheet(tester);

      await tester.drag(
        find.byKey(GuardedQuickSheet.handleKey),
        const Offset(0, 20),
      );
      await tester.pumpAndSettle();

      expect(find.text('New material cost'), findsOneWidget);
    });

    testWidgets('closes at once when nothing was typed', (tester) async {
      await openSheet(tester);

      await tapBack(tester);

      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsNothing);
    });

    testWidgets('closes at once when opened on a typed name and left '
        'untouched', (tester) async {
      await openSheet(tester, initialName: 'primer');

      await tapBack(tester);

      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsNothing);
    });

    testWidgets('asks to discard once the typed name it opened on is '
        'changed', (tester) async {
      await openSheet(tester, initialName: 'primer');
      await typeName(tester, 'primer coat');

      await tapBack(tester);

      expect(dialogTitle(), findsOneWidget);
    });

    testWidgets('a swipe down closes at once when nothing was typed', (
      tester,
    ) async {
      await openSheet(tester);

      await tester.fling(
        find.byKey(SheetHeader.backButtonKey),
        const Offset(0, 500),
        1500,
      );
      await tester.pumpAndSettle();

      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsNothing);
    });

    testWidgets('asks "Discard this line?" naming the material', (
      tester,
    ) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');

      await tapBack(tester);

      expect(find.text('Discard this line?'), findsOneWidget);
      expect(
        find.text('Interior paint has not been added to the estimate.'),
        findsOneWidget,
      );
      expect(find.text('New material cost'), findsOneWidget);
    });

    testWidgets('words the question without a name when only a number is '
        'typed', (tester) async {
      await openSheet(tester);
      await tester.enterText(
        find.byKey(const Key('material_quantity_field')),
        '3',
      );
      await tester.pumpAndSettle();

      await tapBack(tester);
      expect(find.byType(CoreNumberKeypad), findsNothing);
      expect(find.text('Discard this line?'), findsNothing);
      await tapBack(tester);

      expect(
        find.text('This line has not been added to the estimate.'),
        findsOneWidget,
      );
    });

    testWidgets('makes Keep editing the filled button and Discard the '
        'outlined one', (tester) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');

      await tapBack(tester);

      Finder labelIn(Key key) =>
          find.descendant(of: find.byKey(key), matching: find.byType(Text));
      BoxDecoration decorationOf(Key key) =>
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byKey(key),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(
        tester.widget<Text>(labelIn(ConfirmationDialog.primaryButtonKey)).data,
        'Keep editing',
      );
      expect(
        tester
            .widget<Text>(labelIn(ConfirmationDialog.secondaryButtonKey))
            .data,
        'Discard',
      );
      expect(decorationOf(ConfirmationDialog.primaryButtonKey).color!.a, 1.0);
      expect(decorationOf(ConfirmationDialog.secondaryButtonKey).color!.a, 0.0);
    });

    testWidgets('Keep editing stays on the sheet with every value', (
      tester,
    ) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');
      await tapBack(tester);

      await tester.tap(find.byKey(ConfirmationDialog.primaryButtonKey));
      await tester.pumpAndSettle();

      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsOneWidget);
      expect(find.text('Interior paint'), findsOneWidget);
    });

    testWidgets('Discard closes the sheet and saves nothing', (tester) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');
      await tapBack(tester);

      await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
      await tester.pumpAndSettle();

      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsNothing);
      expect(database.executeCalls, isEmpty);
    });

    testWidgets('a tap outside the dialog means Keep editing', (tester) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');
      await tapBack(tester);

      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();

      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsOneWidget);
    });

    testWidgets('a tap on the dimmed background asks too', (tester) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');

      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();

      expect(dialogTitle(), findsOneWidget);
    });

    testWidgets('a swipe down on the sheet asks too', (tester) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');

      await tester.fling(
        find.byKey(SheetHeader.backButtonKey),
        const Offset(0, 500),
        1500,
      );
      await tester.pumpAndSettle();

      expect(dialogTitle(), findsOneWidget);
      expect(find.text('New material cost'), findsOneWidget);
    });

    testWidgets('with the keyboard up, the first back only closes the '
        'keyboard', (tester) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      await tapBack(tester);
      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsOneWidget);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tapBack(tester);
      expect(dialogTitle(), findsOneWidget);
    });

    testWidgets('with the keyboard up and nothing typed, the first back only '
        'closes the keyboard', (tester) async {
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('material_name_field')));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      await tapBack(tester);
      expect(find.text('New material cost'), findsOneWidget);
      expect(dialogTitle(), findsNothing);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tapBack(tester);
      expect(find.text('New material cost'), findsNothing);
      expect(dialogTitle(), findsNothing);
    });

    testWidgets('with the keyboard up and nothing typed, a tap on the dimmed '
        'background only closes the keyboard', (tester) async {
      await openSheet(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();

      expect(find.text('New material cost'), findsOneWidget);
    });

    testWidgets('pulling a scrolling form down past its top closes it when '
        'nothing was typed', (tester) async {
      await openSheet(tester, size: const Size(412, 480));

      await tester.drag(
        find.byKey(const Key('material_name_field')),
        const Offset(0, 250),
      );
      await tester.pumpAndSettle();

      expect(find.text('New material cost'), findsNothing);
    });

    testWidgets('pulling a scrolling form down past its top asks when '
        'something was typed', (tester) async {
      await openSheet(tester, size: const Size(412, 480));
      await typeName(tester, 'Interior paint');

      await tester.drag(
        find.byKey(const Key('material_name_field')),
        const Offset(0, 250),
      );
      await tester.pumpAndSettle();

      expect(dialogTitle(), findsOneWidget);
    });

    testWidgets('on iOS, pulling a scrolling form down past its top closes it '
        'when nothing was typed', (tester) async {
      await openSheet(
        tester,
        size: const Size(412, 480),
        platform: TargetPlatform.iOS,
      );

      await tester.drag(
        find.byKey(const Key('material_name_field')),
        const Offset(0, 250),
      );
      await tester.pumpAndSettle();

      expect(find.text('New material cost'), findsNothing);
    });

    testWidgets('on iOS, pulling a scrolling form down past its top asks '
        'when something was typed', (tester) async {
      await openSheet(
        tester,
        size: const Size(412, 480),
        platform: TargetPlatform.iOS,
      );
      await typeName(tester, 'Interior paint');

      await tester.drag(
        find.byKey(const Key('material_name_field')),
        const Offset(0, 250),
      );
      await tester.pumpAndSettle();

      expect(dialogTitle(), findsOneWidget);
    });

    testWidgets('on iOS, a small pull that springs back does not close it', (
      tester,
    ) async {
      await openSheet(
        tester,
        size: const Size(412, 480),
        platform: TargetPlatform.iOS,
      );

      await tester.drag(
        find.byKey(const Key('material_name_field')),
        const Offset(0, 30),
      );
      await tester.pumpAndSettle();

      expect(find.text('New material cost'), findsOneWidget);
    });

    testWidgets('scrolling a long form down and back up part way does not '
        'close it', (tester) async {
      await openSheet(tester, size: const Size(412, 480));

      await tester.drag(
        find.byKey(const Key('material_name_field')),
        const Offset(0, -60),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('material_name_field')),
        const Offset(0, 40),
      );
      await tester.pumpAndSettle();

      expect(find.text('New material cost'), findsOneWidget);
      expect(dialogTitle(), findsNothing);
    });

    testWidgets('closes without asking when a typed value is cleared again', (
      tester,
    ) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');
      await typeName(tester, '');

      await tapBack(tester);

      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsNothing);
    });

    testWidgets('asks again after a failed save leaves the values in place', (
      tester,
    ) async {
      database.executeError = StateError('disk full');
      await openSheet(tester);
      await fillAllFields(tester);
      await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
      await tester.pump();
      await tester.pump();
      await tester.pump(kToastDismissDuration);

      await tapBack(tester);

      expect(dialogTitle(), findsOneWidget);
    });

    testWidgets('while a Save as my default runs, back waits for it to end '
        'and only then asks', (tester) async {
      await openSheet(tester);
      await typeName(tester, 'Interior paint');
      final bloc = BlocProvider.of<MaterialCostFormBloc>(
        tester.element(find.byKey(SheetHeader.backButtonKey)),
      );
      bloc.add(const MaterialRateSaveRunningChanged(isRunning: true));
      await tester.pumpAndSettle();

      await tapBack(tester);

      expect(dialogTitle(), findsNothing);
      expect(find.text('New material cost'), findsOneWidget);

      bloc.add(const MaterialRateSaveRunningChanged(isRunning: false));
      await tester.pumpAndSettle();

      expect(find.text('Discard this line?'), findsOneWidget);
    });
  });
  group('number pad', () {
    final quantity = find.byKey(const Key('material_quantity_field'));
    final numberPad = find.byType(CoreNumberKeypad);
    final panel = find.byKey(AddToEstimateFooter.panelKey);

    String quantityText(WidgetTester tester) => tester
        .widget<TextField>(
          find.descendant(of: quantity, matching: find.byType(TextField)),
        )
        .controller!
        .text;

    Future<void> tapKey(WidgetTester tester, String name) async {
      await tester.tap(find.byKey(Key('calc_key_$name')));
      await tester.pump();
    }

    Future<void> openPadOnQuantity(WidgetTester tester) async {
      await tester.tap(quantity);
      await tester.pumpAndSettle();
    }

    testWidgets('opens on the quantity in place of the form button, with the '
        'card pinned on top of it', (tester) async {
      await openSheet(tester);

      await openPadOnQuantity(tester);

      expect(numberPad, findsOneWidget);
      expect(find.byKey(AddToEstimateFooter.buttonKey), findsNothing);
      expect(find.text('Clear'), findsOneWidget);
      final pad = tester.getRect(numberPad);
      expect(tester.getRect(panel).bottom + CoreSpacing.space4, pad.top);
      expect(
        tester.getRect(quantity).bottom,
        lessThan(tester.getRect(panel).top),
      );
      expect(
        tester.getRect(find.byType(CostItemFormScreen)).bottom,
        greaterThanOrEqualTo(pad.bottom),
      );
    });

    testWidgets('keys replace the selected quantity; a tap on the title '
        'closes the pad, keeps the number and adds nothing', (tester) async {
      await openSheet(tester);
      await tester.enterText(quantity, '3');
      await tester.pumpAndSettle();
      await tester.tap(find.text('New material cost'));
      await tester.pumpAndSettle();

      await openPadOnQuantity(tester);
      expect(find.text('Back to 3'), findsOneWidget);
      await tapKey(tester, 'two');
      await tapKey(tester, 'five');
      await tester.tap(find.text('New material cost'));
      await tester.pumpAndSettle();

      expect(numberPad, findsNothing);
      expect(quantityText(tester), '25');
      expect(find.byKey(AddToEstimateFooter.buttonKey), findsOneWidget);
      expect(database.executeCalls, isEmpty);
    });

    testWidgets('a tap on the pinned card closes the pad and keeps the '
        'number', (tester) async {
      await openSheet(tester);
      await openPadOnQuantity(tester);
      await tapKey(tester, 'seven');
      expect(
        tester.getRect(panel).bottom + CoreSpacing.space4,
        tester.getRect(numberPad).top,
      );

      await tester.tap(panel);
      await tester.pumpAndSettle();

      expect(numberPad, findsNothing);
      expect(quantityText(tester), '7');
    });

    testWidgets('the put-back key restores the opened value and closes the '
        'pad', (tester) async {
      await openSheet(tester);
      await tester.enterText(quantity, '3');
      await tester.pumpAndSettle();
      await tester.tap(find.text('New material cost'));
      await tester.pumpAndSettle();
      await openPadOnQuantity(tester);
      await tapKey(tester, 'nine');

      await tester.tap(find.byKey(CoreNumberKeypad.clearButtonKey));
      await tester.pumpAndSettle();

      expect(quantityText(tester), '3');
      expect(numberPad, findsNothing);
    });

    testWidgets('the pad\'s Add to estimate adds the whole cost', (
      tester,
    ) async {
      await openSheet(tester);
      await fillAllFields(tester);
      await openPadOnQuantity(tester);

      await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
      await tester.pumpAndSettle();

      expect(database.rows, hasLength(1));
      expect(find.byType(CostItemFormScreen), findsNothing);
    });

    testWidgets('the back arrow and a swipe on the handle first close only '
        'the pad', (tester) async {
      await openSheet(tester);
      await openPadOnQuantity(tester);

      await tester.tap(find.byKey(SheetHeader.backButtonKey));
      await tester.pumpAndSettle();
      expect(numberPad, findsNothing);
      expect(find.byType(CostItemFormScreen), findsOneWidget);

      await openPadOnQuantity(tester);
      await tester.fling(
        find.byKey(GuardedQuickSheet.handleKey),
        const Offset(0, 300),
        1500,
      );
      await tester.pumpAndSettle();
      expect(numberPad, findsNothing);
      expect(find.byType(CostItemFormScreen), findsOneWidget);
    });

    testWidgets('a drag on the form scrolls it and keeps the pad up', (
      tester,
    ) async {
      await openSheet(tester, size: const Size(375, 667));
      await openPadOnQuantity(tester);

      await tester.drag(quantity, const Offset(0, -40));
      await tester.pumpAndSettle();

      expect(numberPad, findsOneWidget);
    });

    testWidgets('a11y: with the pad up every tap target on the sheet has a '
        'label and a 48 dp size, and a tap on the form background adds no '
        'unlabelled action', (tester) async {
      final handle = tester.ensureSemantics();
      await openSheet(tester);
      await openPadOnQuantity(tester);

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('the name field closes the pad before its own keyboard', (
      tester,
    ) async {
      await openSheet(tester);
      await openPadOnQuantity(tester);

      await tester.tap(find.byKey(const Key('material_name_field')));
      await tester.pump();

      expect(numberPad, findsNothing);
    });

    for (final size in const [Size(375, 667), Size(360, 640)]) {
      testWidgets('on a ${size.height.toInt()} dp phone the card scrolls with '
          'the form and the quantity stays above the pad', (tester) async {
        await openSheet(tester, size: size);

        await openPadOnQuantity(tester);

        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: find.byType(MaterialCostFormFields),
            matching: panel,
          ),
          findsOneWidget,
        );
        expect(
          tester.getRect(quantity).bottom,
          lessThan(tester.getRect(numberPad).top),
        );
        expect(numberPad, findsOneWidget);
      });
    }

    testWidgets('on a tall phone the card stays pinned at 2.0 text scale or '
        'scrolls, and nothing overflows', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSheet(tester);
      // The Rate placeholder alone is wider than the row at 2.0; it scrolls
      // in its field instead of pushing the row off the screen.
      expect(tester.takeException(), isNull);
      final rateText = find.descendant(
        of: find.byKey(const Key('material_rate_field')),
        matching: find.byType(TextField),
      );
      expect(tester.getRect(rateText).right, lessThanOrEqualTo(412));

      await openPadOnQuantity(tester);

      expect(tester.takeException(), isNull);
      expect(numberPad, findsOneWidget);
      expect(
        tester.getRect(quantity).top,
        lessThan(tester.getRect(numberPad).top),
      );
    });
  });
  group('keyboard layout rule', () {
    final quantity = find.byKey(const Key('material_quantity_field'));
    final rate = find.byKey(const Key('material_rate_field'));
    final name = find.byKey(const Key('material_name_field'));
    final panel = find.byKey(AddToEstimateFooter.panelKey);
    final scrolledLine = find.byKey(CostItemFormScreen.scrolledLineKey);
    // A row's bottom edge is its underline.
    final rateRow = find.byKey(const Key('material_rate_row'));
    final rateHint = find.byKey(const Key('material_rate_lookup_hint'));
    final nameRow = find.byKey(const Key('material_name_row'));

    Future<void> focus(WidgetTester tester, Finder field) async {
      await tester.showKeyboard(field);
      await tester.pumpAndSettle();
    }

    testWidgets('a field already in view does not scroll when the pad opens', (
      tester,
    ) async {
      await openSheet(tester);

      await focus(tester, quantity);

      expect(find.byType(CoreNumberKeypad), findsOneWidget);
      expect(Scrollable.of(tester.element(quantity)).position.pixels, 0);
      expect(scrolledLine, findsNothing);
    });

    testWidgets('a field below the view scrolls, with the hint under it, to '
        'sit 12 above the pinned card, and a line appears under the title', (
      tester,
    ) async {
      await openSheet(tester);
      expect(Scrollable.of(tester.element(rate)).position.pixels, 0);

      await focus(tester, rate);

      // The card's own 16 dp margin is part of what is pinned, as in the
      // storyboard's CSS, so the 12 is measured from the form's visible end.
      final form = Scrollable.of(tester.element(rate)).context;
      final visibleEnd = tester.getRect(find.byWidget(form.widget)).bottom;
      expect(find.byType(CoreNumberKeypad), findsOneWidget);
      expect(visibleEnd - tester.getRect(rateHint).bottom, 12);
      expect(
        tester.getRect(rateRow).bottom,
        lessThanOrEqualTo(tester.getRect(rateHint).top),
      );
      expect(tester.getRect(panel).top, visibleEnd + CoreSpacing.space4);
      expect(scrolledLine, findsOneWidget);
    });

    testWidgets('after a sample pick, the save line under the rate scrolls '
        'up with it, to sit 12 above the pinned card', (tester) async {
      await openSheet(tester);
      BlocProvider.of<MaterialCostFormBloc>(tester.element(rate)).add(
        const MaterialSampleRatePicked(
          itemName: 'Interior paint',
          rate: 52,
          unit: Unit.gallons,
        ),
      );
      await tester.pumpAndSettle();
      final saveLine = find.byKey(const Key('save_as_default_helper_text'));
      expect(saveLine, findsOneWidget);

      await focus(tester, rate);

      final form = Scrollable.of(tester.element(rate)).context;
      final visibleEnd = tester.getRect(find.byWidget(form.widget)).bottom;
      expect(visibleEnd - tester.getRect(saveLine).bottom, 12);
      expect(
        tester.getRect(rateRow).bottom,
        lessThanOrEqualTo(tester.getRect(saveLine).top),
      );
    });

    testWidgets('on a short phone, where the card scrolls with the form, the '
        'field and its hint still sit 12 above the pad', (tester) async {
      await openSheet(tester, size: const Size(393, 780));

      await focus(tester, rate);

      final form = Scrollable.of(tester.element(rate)).context;
      final visibleEnd = tester.getRect(find.byWidget(form.widget)).bottom;
      expect(visibleEnd - tester.getRect(rateHint).bottom, 12);
      expect(
        find.descendant(of: find.byWidget(form.widget), matching: panel),
        findsOneWidget,
      );
    });

    testWidgets('on a short phone, the card scrolled with the form to its end '
        'sits 16 above the pad, as the pinned card does', (tester) async {
      await openSheet(tester, size: const Size(393, 780));
      await focus(tester, rate);
      final form = Scrollable.of(tester.element(rate));

      form.position.jumpTo(form.position.maxScrollExtent);
      await tester.pumpAndSettle();

      final padTop = tester.getRect(find.byType(CoreNumberKeypad)).top;
      expect(padTop - tester.getRect(panel).bottom, CoreSpacing.space4);
    });

    for (final size in const [
      Size(393, 802),
      Size(393, 804),
      Size(375, 812),
      Size(393, 820),
      Size(393, 822),
      Size(393, 824),
    ]) {
      testWidgets('on a ${size.width.toInt()} x ${size.height.toInt()} phone, '
          'too short for the rate row and 12 above the pinned card, the card '
          'scrolls and the rate row sits at least 12 above the pad', (
        tester,
      ) async {
        await openSheet(tester, size: size);

        await focus(tester, rate);

        final form = Scrollable.of(tester.element(rate)).context;
        final visibleEnd = tester.getRect(find.byWidget(form.widget)).bottom;
        expect(
          visibleEnd - tester.getRect(rateRow).bottom,
          greaterThanOrEqualTo(12),
        );
        expect(
          find.descendant(of: find.byWidget(form.widget), matching: panel),
          findsOneWidget,
        );
      });
    }

    testWidgets('on a 393 x 825 phone, just tall enough for the rate row and '
        '12, the card stays pinned and the rate row sits 12.5 above it', (
      tester,
    ) async {
      await openSheet(tester, size: const Size(393, 825));

      await focus(tester, rate);

      final form = Scrollable.of(tester.element(rate)).context;
      final visibleEnd = tester.getRect(find.byWidget(form.widget)).bottom;
      expect(visibleEnd - tester.getRect(rateRow).bottom, 12.5);
      expect(
        find.descendant(of: find.byWidget(form.widget), matching: panel),
        findsNothing,
      );
      expect(tester.getRect(panel).top, visibleEnd + CoreSpacing.space4);
    });

    testWidgets('at 2.0 text on a 412 x 1060 phone, with room for the '
        'tallest row and 12, the card stays pinned and the quantity row sits '
        'at least 12 above it', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final quantityRow = find.byKey(const Key('material_quantity_row'));
      await openSheet(tester, size: const Size(412, 1060));

      await focus(tester, quantity);

      final form = Scrollable.of(tester.element(quantity)).context;
      final visibleEnd = tester.getRect(find.byWidget(form.widget)).bottom;
      expect(
        visibleEnd - tester.getRect(quantityRow).bottom,
        greaterThanOrEqualTo(12),
      );
      expect(
        find.descendant(of: find.byWidget(form.widget), matching: panel),
        findsNothing,
      );
    });

    testWidgets('on a phone tall enough for the whole form, the card sits 16 '
        'under the Waste row with the pad up', (tester) async {
      final wasteRow = find.byKey(const Key('material_waste_row'));
      await openSheet(tester, size: const Size(412, 1400));

      await focus(tester, quantity);

      expect(find.byType(CoreNumberKeypad), findsOneWidget);
      expect(
        tester.getRect(panel).top - tester.getRect(wasteRow).bottom,
        CoreSpacing.space4,
      );
    });

    testWidgets('a long name scrolling its own field sideways draws no line', (
      tester,
    ) async {
      await openSheet(tester);

      await tester.enterText(name, 'a' * 80);
      await tester.pumpAndSettle();

      expect(Scrollable.of(tester.element(name)).position.pixels, 0);
      expect(scrolledLine, findsNothing);
    });

    testWidgets('the line goes when closing the pad brings the form back to '
        'the top', (tester) async {
      await openSheet(tester);
      await focus(tester, rate);
      expect(scrolledLine, findsOneWidget);

      await tester.tap(
        find.text(
          lookupAppLocalizations(const Locale('en')).newMaterialCostSheetTitle,
        ),
      );
      await tester.pumpAndSettle();

      expect(Scrollable.of(tester.element(rate)).position.pixels, 0);
      expect(scrolledLine, findsNothing);
    });

    testWidgets('the line goes when the form is scrolled back to the top', (
      tester,
    ) async {
      await openSheet(tester, size: const Size(393, 780));
      await focus(tester, rate);
      expect(scrolledLine, findsOneWidget);

      await tester.drag(quantity, const Offset(0, 300));
      await tester.pumpAndSettle();

      expect(scrolledLine, findsNothing);
    });

    testWidgets('the phone keyboard on the name: no pad, the form button is '
        'back between the card and the keyboard, and the name stays clear '
        'of the card', (tester) async {
      await openSheet(tester, size: const Size(393, 780));
      await focus(tester, quantity);

      await focus(tester, name);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      expect(find.byType(CoreNumberKeypad), findsNothing);
      final button = tester.getRect(find.byKey(AddToEstimateFooter.buttonKey));
      expect(button.top, greaterThan(tester.getRect(panel).bottom));
      expect(button.bottom, lessThanOrEqualTo(780 - 300));
      final form = Scrollable.of(tester.element(name)).context;
      final visible = tester.getRect(find.byWidget(form.widget));
      expect(
        tester.getRect(nameRow).bottom,
        lessThanOrEqualTo(visible.bottom - 12),
      );
      expect(tester.getRect(name).top, greaterThanOrEqualTo(visible.top));
    });
  });

  group('opened from Your recents', () {
    String fieldText(WidgetTester tester, String key) => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;

    testWidgets('a picked saved rate with no unit opens the full form with '
        'its name and rate', (tester) async {
      await openSheet(
        tester,
        initialRateEntry: YourRateEntry(
          id: 'paint-rate',
          companyId: 'company-1',
          itemName: 'Interior paint',
          category: CostItemType.material,
          rate: const Money(amount: 52),
          savedAt: DateTime.utc(2026, 1, 10),
        ),
      );

      expect(fieldText(tester, 'material_name_field'), 'Interior paint');
      expect(fieldText(tester, 'material_rate_field'), '52');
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

    testWidgets('a saved rate with a unit titles the sheet with its name and '
        'saved price, as the storyboard\'s quantity screen does', (
      tester,
    ) async {
      await openSheet(tester, initialRateEntry: drywall);

      final header = find.byType(SheetHeader);
      expect(
        find.descendant(of: header, matching: find.text('5/8" Type-X drywall')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: header,
          matching: find.text(r'$14.75 / sheet · your default'),
        ),
        findsOneWidget,
      );
      expect(find.text('New material cost'), findsNothing);
    });

    Finder inHeader(String text) => find.descendant(
      of: find.byType(SheetHeader),
      matching: find.text(text),
    );

    Future<void> enterQuantityAndClosePad(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const Key('material_quantity_field')),
        '25',
      );
      await tester.pumpAndSettle();
      await tester.tap(inHeader('5/8" Type-X drywall'));
      await tester.pumpAndSettle();
    }

    testWidgets('the title keeps the saved name and price while the quantity '
        'is typed and cleared, with no name or rate to edit', (tester) async {
      await openSheet(tester, initialRateEntry: drywall);

      await enterQuantityAndClosePad(tester);
      expect(inHeader('5/8" Type-X drywall'), findsOneWidget);
      expect(inHeader(r'$14.75 / sheet · your default'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('material_quantity_field')),
        '',
      );
      await tester.pumpAndSettle();
      expect(inHeader(r'$14.75 / sheet · your default'), findsOneWidget);
      expect(find.byKey(const Key('material_rate_field')), findsNothing);
      expect(find.byKey(const Key('material_name_field')), findsNothing);
    });

    testWidgets('keeps the saved name and price in the title while the line '
        'is being saved', (tester) async {
      await openSheet(tester, initialRateEntry: drywall);
      await enterQuantityAndClosePad(tester);
      database.writeGate = Completer<void>();

      await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
      await tester.pump();

      expect(inHeader('5/8" Type-X drywall'), findsOneWidget);
      expect(inHeader(r'$14.75 / sheet · your default'), findsOneWidget);
      database.writeGate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('keeps the saved name and price in the title when adding '
        'fails', (tester) async {
      database.executeError = StateError('disk full');
      await openSheet(tester, initialRateEntry: drywall);
      await enterQuantityAndClosePad(tester);

      await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
      await tester.pump();
      await tester.pump();

      expect(inHeader('5/8" Type-X drywall'), findsOneWidget);
      expect(inHeader(r'$14.75 / sheet · your default'), findsOneWidget);
      expect(isAddDisabled(tester), isFalse);
      await tester.pump(kToastDismissDuration);
    });

    group('quantity-only, with the number pad', () {
      final quantity = find.byKey(const Key('material_quantity_field'));
      final numberPad = find.byType(CoreNumberKeypad);

      Future<void> tapKey(WidgetTester tester, String name) async {
        await tester.tap(find.byKey(Key('calc_key_$name')));
        await tester.pump();
      }

      Future<void> closePad(WidgetTester tester) async {
        await tester.tap(find.text('5/8" Type-X drywall'));
        await tester.pumpAndSettle();
      }

      testWidgets('the Waste row sits under the quantity, starts empty, and '
          'a typed waste reaches the card', (tester) async {
        final wasteRow = find.byKey(const Key('material_waste_row'));
        final wasteSummary = find.text('Waste —', findRichText: true);
        await openSheet(tester, initialRateEntry: drywall);
        await enterQuantityAndClosePad(tester);

        expect(wasteSummary, findsOneWidget);
        expect(
          tester.getRect(wasteRow).top,
          greaterThanOrEqualTo(tester.getRect(quantity).bottom),
        );

        await tester.tap(wasteSummary);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('material_waste_field')),
          '10',
        );
        await tester.pumpAndSettle();

        expect(find.text('incl. 10% waste'), findsOneWidget);
      });

      testWidgets('the card sits 16 under the Waste row with the pad up and '
          'down, as in storyboard screen 4', (tester) async {
        final wasteRow = find.byKey(const Key('material_waste_row'));
        final panel = find.byKey(AddToEstimateFooter.panelKey);
        // Taller than the 917 golden phone: the test font draws taller text.
        await openSheet(
          tester,
          size: const Size(412, 1000),
          initialRateEntry: drywall,
        );

        await tester.showKeyboard(quantity);
        await tester.pumpAndSettle();

        expect(numberPad, findsOneWidget);
        expect(
          tester.getRect(panel).top - tester.getRect(wasteRow).bottom,
          CoreSpacing.space4,
        );

        await closePad(tester);

        expect(numberPad, findsNothing);
        expect(
          tester.getRect(panel).top - tester.getRect(wasteRow).bottom,
          CoreSpacing.space4,
        );
      });

      testWidgets('the quantity cannot be changed while the line is being '
          'saved', (tester) async {
        await openSheet(tester, initialRateEntry: drywall);
        await enterQuantityAndClosePad(tester);
        database.writeGate = Completer<void>();

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pump();

        expect(
          tester
              .widget<TextField>(
                find.descendant(of: quantity, matching: find.byType(TextField)),
              )
              .readOnly,
          isTrue,
        );
        database.writeGate!.complete();
        await tester.pumpAndSettle();
      });

      testWidgets('a failed add keeps the quantity-only sheet and the typed '
          'quantity', (tester) async {
        database.executeError = StateError('disk full');
        await openSheet(tester, initialRateEntry: drywall);
        await enterQuantityAndClosePad(tester);

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pump();
        await tester.pump();

        expect(find.text('25'), findsOneWidget);
        expect(find.text('How many sheets?'), findsOneWidget);
        expect(find.byKey(const Key('material_rate_field')), findsNothing);
        expect(isAddDisabled(tester), isFalse);
        await tester.pump(kToastDismissDuration);
      });

      testWidgets('a tap on the number opens the pad in place of the form '
          'button, and its keys fill the quantity and the card', (
        tester,
      ) async {
        await openSheet(tester, initialRateEntry: drywall);

        await tester.tap(quantity);
        await tester.pumpAndSettle();
        expect(numberPad, findsOneWidget);
        expect(find.byKey(AddToEstimateFooter.buttonKey), findsNothing);
        expect(find.text('Clear'), findsOneWidget);

        await tapKey(tester, 'two');
        await tapKey(tester, 'five');

        expect(find.text('sheets'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(AddToEstimateFooter.panelKey),
            matching: find.text(r'$368.75'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('the pad opened again names the kept number, and its '
          'put-back key restores it', (tester) async {
        await openSheet(tester, initialRateEntry: drywall);
        await tester.tap(quantity);
        await tester.pumpAndSettle();
        await tapKey(tester, 'two');
        await tapKey(tester, 'five');
        await closePad(tester);
        expect(numberPad, findsNothing);

        await tester.tap(quantity);
        await tester.pumpAndSettle();
        expect(find.text('Back to 25'), findsOneWidget);
        await tapKey(tester, 'nine');
        await tester.tap(find.byKey(CoreNumberKeypad.clearButtonKey));
        await tester.pumpAndSettle();

        expect(numberPad, findsNothing);
        expect(find.text('25'), findsOneWidget);
      });

      testWidgets('the back arrow with the pad up closes only the pad', (
        tester,
      ) async {
        await openSheet(tester, initialRateEntry: drywall);
        await tester.tap(quantity);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(numberPad, findsNothing);
        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('untouched, the back arrow closes the sheet without asking', (
        tester,
      ) async {
        await openSheet(tester, initialRateEntry: drywall);

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(find.text('Discard this line?'), findsNothing);
        expect(find.byType(CostItemFormScreen), findsNothing);
      });

      testWidgets('with a typed quantity, the back arrow asks before '
          'discarding', (tester) async {
        await openSheet(tester, initialRateEntry: drywall);
        await tester.tap(quantity);
        await tester.pumpAndSettle();
        await tapKey(tester, 'three');
        await closePad(tester);

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(find.text('Discard this line?'), findsOneWidget);
      });
    });

    testWidgets('a saved rate with no unit keeps the New material cost title', (
      tester,
    ) async {
      await openSheet(
        tester,
        initialRateEntry: drywall.copyWith(unit: clearField),
      );

      expect(
        find.descendant(
          of: find.byType(SheetHeader),
          matching: find.text('New material cost'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('your default'), findsNothing);
    });

    testWidgets('a name typed on the search opens the form with that name', (
      tester,
    ) async {
      await openSheet(tester, initialName: 'primer');

      expect(fieldText(tester, 'material_name_field'), 'primer');
      expect(fieldText(tester, 'material_rate_field'), isEmpty);
    });
  });
}
