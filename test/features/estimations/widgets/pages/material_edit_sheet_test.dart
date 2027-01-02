import 'dart:async';

import 'package:construculator/features/estimation/data/models/cost_item_dto.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/your_rates_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_your_rates_database.dart';
import '../../../../utils/start_test_session.dart';

void main() {
  late FakeSupabaseWrapper fakeSupabase;
  late FakeYourRatesDatabase database;
  final l10n = lookupAppLocalizations(const Locale('en'));

  setUpAll(() {
    fakeSupabase = FakeSupabaseWrapper(clock: FakeClockImpl());
    database = FakeYourRatesDatabase();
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
    database.reset();
    Modular.get<CurrentCompanyResolver>().clearCache();
    fakeSupabase.setRpcResponse(
      DatabaseConstants.getMyCompanyIdRpcFunction,
      'company-1',
    );
  });

  tearDown(() => fakeSupabase.reset());

  final rebar = MaterialCostItem(
    id: 'item-1',
    estimateId: 'estimate-1',
    itemName: 'Rebar',
    calculation: const {'unit_price': 100.0, 'quantity': 5.0},
    itemTotalCost: 500.0,
    createdAt: DateTime.utc(2024),
    updatedAt: DateTime.utc(2024),
    currency: 'USD',
    unitPrice: const Money(amount: 100.0),
    quantity: const Quantity(value: 5.0, unit: Unit.pieces),
    rateStatus: RateStatus.ownRateConfirmed,
    quantityProvenance: QuantityProvenance.manual,
  );

  late MaterialCostFormBloc sheetBloc;

  Future<void> openEditSheet(
    WidgetTester tester, {
    MaterialCostItem? line,
  }) async {
    final edited = line ?? rebar;
    fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
      CostItemDto.fromEntity(edited).toJson(),
    ]);
    tester.view.physicalSize = const Size(412, 917);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    sheetBloc = Modular.get<MaterialCostFormBloc>();
    addTearDown(sheetBloc.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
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
                  value: sheetBloc,
                  child: CostItemFormScreen(
                    type: CostItemType.material,
                    estimationId: 'estimate-1',
                    router: FakeAppRouter(),
                    yourRatesBlocFactory: () => Modular.get<YourRatesBloc>(),
                    clock: FakeClockImpl(),
                    presentAsSheet: true,
                    editedMaterialItem: edited,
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

  Finder dialogTitle() => find.byKey(ConfirmationDialog.titleKey);

  Finder inField(String key, String text) => find.descendant(
    of: find.byKey(Key(key)),
    matching: find.textContaining(text),
  );

  Future<void> enter(WidgetTester tester, String key, String text) async {
    await tester.enterText(find.byKey(Key(key)), text);
    await tester.pumpAndSettle();
  }

  Future<void> tapBack(WidgetTester tester) async {
    await tester.tap(find.byKey(SheetHeader.backButtonKey));
    await tester.pumpAndSettle();
  }

  /// The first back with the number pad up only closes the pad, as the
  /// storyboard's CUJ 4 closing rules ask.
  Future<void> closeNumberPad(WidgetTester tester) => tapBack(tester);

  Future<MaterialCostItem> storedLine() async {
    final items = await Modular.get<CostItemRepository>()
        .getCostItemsForEstimate('estimate-1');
    return items.getRightOrNull()!.single as MaterialCostItem;
  }

  group('the material sheet opened on a line already on the estimate', () {
    testWidgets('is headed by the item name', (tester) async {
      await openEditSheet(tester);

      expect(
        find.descendant(
          of: find.byType(SheetHeader),
          matching: find.text('Rebar'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('keeps the stored name in the header while it is retyped', (
      tester,
    ) async {
      await openEditSheet(tester);

      await enter(tester, 'material_name_field', 'Steel bar');

      expect(
        find.descendant(
          of: find.byType(SheetHeader),
          matching: find.text('Rebar'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows the stored values in the fields', (tester) async {
      await openEditSheet(tester);

      expect(inField('material_name_field', 'Rebar'), findsOneWidget);
      expect(inField('material_quantity_field', '5'), findsOneWidget);
      expect(inField('material_rate_field', '100'), findsOneWidget);
      expect(find.byKey(const Key('material_unit_pill')), findsOneWidget);
    });

    testWidgets('shows a stored line with no waste as a dash and saves a '
        'change with no waste added', (tester) async {
      await openEditSheet(tester);
      expect(find.text('Waste —', findRichText: true), findsOneWidget);
      expect(find.text(l10n.noChangeYetLabel), findsOneWidget);
      await tester.tap(find.text('Waste —', findRichText: true));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const Key('material_waste_field')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        isEmpty,
      );

      await enter(tester, 'material_quantity_field', '6');
      await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
      await tester.pumpAndSettle();

      final line = await storedLine();
      expect(line.wastePercent, isNull);
      expect(line.itemTotalCost, 600.0);
    });

    testWidgets('shows a stored waste with no new-material hint', (
      tester,
    ) async {
      await openEditSheet(
        tester,
        line: MaterialCostItem(
          id: 'item-1',
          estimateId: 'estimate-1',
          itemName: 'Rebar',
          calculation: const {'unit_price': 100.0, 'quantity': 5.0},
          itemTotalCost: 550.0,
          createdAt: DateTime.utc(2024),
          updatedAt: DateTime.utc(2024),
          currency: 'USD',
          unitPrice: const Money(amount: 100.0),
          quantity: const Quantity(value: 5.0, unit: Unit.pieces),
          rateStatus: RateStatus.ownRateConfirmed,
          quantityProvenance: QuantityProvenance.manual,
          wastePercent: 10.0,
        ),
      );
      await tester.tap(find.text('Waste 10%', findRichText: true));
      await tester.pumpAndSettle();

      expect(inField('material_waste_field', '10'), findsOneWidget);
      expect(find.text(l10n.materialWasteSuggestedHint), findsNothing);
      expect(find.text(l10n.noChangeYetLabel), findsOneWidget);
    });

    testWidgets('opens the waste row on a stored note and shows the note in '
        'full', (tester) async {
      await openEditSheet(
        tester,
        line: MaterialCostItem(
          id: 'item-1',
          estimateId: 'estimate-1',
          itemName: 'Rebar',
          calculation: const {'unit_price': 100.0, 'quantity': 5.0},
          itemTotalCost: 500.0,
          createdAt: DateTime.utc(2024),
          updatedAt: DateTime.utc(2024),
          currency: 'USD',
          unitPrice: const Money(amount: 100.0),
          quantity: const Quantity(value: 5.0, unit: Unit.pieces),
          rateStatus: RateStatus.ownRateConfirmed,
          quantityProvenance: QuantityProvenance.manual,
          description: 'Back wall only',
        ),
      );

      expect(inField('material_note_field', 'Back wall only'), findsOneWidget);
      expect(find.text(l10n.noChangeYetLabel), findsOneWidget);
    });

    testWidgets('offers Save this line and says no change yet', (tester) async {
      await openEditSheet(tester);

      expect(
        tester
            .widget<CoreButton>(find.byKey(AddToEstimateFooter.buttonKey))
            .label,
        l10n.saveThisLineButton,
      );
      expect(find.text(l10n.noChangeYetLabel), findsOneWidget);
    });

    testWidgets('titles the card Changes this estimate after only a rename', (
      tester,
    ) async {
      await openEditSheet(tester);

      await enter(tester, 'material_name_field', 'Steel bar');

      expect(find.text(l10n.changesThisEstimateLabel), findsOneWidget);
      expect(find.text(l10n.noChangeYetLabel), findsNothing);
      expect(find.text('+\$0.00'), findsOneWidget);
    });

    testWidgets(
      'titles the card Changes this estimate when the quantity and rate '
      'change but the total stays the same',
      (tester) async {
        await openEditSheet(tester);

        await enter(tester, 'material_quantity_field', '10');
        await enter(tester, 'material_rate_field', '50');

        expect(find.text(l10n.changesThisEstimateLabel), findsOneWidget);
        expect(find.text(l10n.noChangeYetLabel), findsNothing);
        expect(find.text('+\$0.00'), findsOneWidget);
      },
    );

    testWidgets('closes at once on back when nothing was touched', (
      tester,
    ) async {
      await openEditSheet(tester);

      await tapBack(tester);

      expect(dialogTitle(), findsNothing);
      expect(find.byType(SheetHeader), findsNothing);
    });

    testWidgets('keeps the stored rate confirmed after opening', (
      tester,
    ) async {
      await openEditSheet(tester);

      expect(sheetBloc.state.data.rateStatus, RateStatus.ownRateConfirmed);
    });

    testWidgets('asks "Discard changes?" once the quantity is changed', (
      tester,
    ) async {
      await openEditSheet(tester);
      await enter(tester, 'material_quantity_field', '7');

      await closeNumberPad(tester);
      await tapBack(tester);

      expect(find.text(l10n.discardChangesDialogTitle), findsOneWidget);
      expect(
        find.text(l10n.discardChangesDialogBody('Rebar', '\$500.00')),
        findsOneWidget,
      );
      expect(find.text(l10n.discardLineDialogTitle), findsNothing);
    });

    testWidgets('Discard closes the sheet and leaves the stored line alone', (
      tester,
    ) async {
      await openEditSheet(tester);
      await enter(tester, 'material_quantity_field', '7');
      await closeNumberPad(tester);
      await tapBack(tester);

      await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
      await tester.pumpAndSettle();

      expect((await storedLine()).quantity.value, 5.0);
      expect(fakeSupabase.getMethodCallsFor('update'), isEmpty);
    });

    testWidgets('shows the rise in the estimate once the quantity is changed', (
      tester,
    ) async {
      await openEditSheet(tester);

      await enter(tester, 'material_quantity_field', '7');

      expect(find.text('+\$200.00'), findsOneWidget);
    });

    testWidgets('Save this line stores the change and closes the sheet', (
      tester,
    ) async {
      await openEditSheet(tester);
      await enter(tester, 'material_quantity_field', '7');

      await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
      await tester.pumpAndSettle();

      final line = await storedLine();
      expect(line.quantity.value, 7.0);
      expect(line.itemTotalCost, 700.0);
      expect(line.rateStatus, RateStatus.ownRateConfirmed);
      expect(fakeSupabase.getMethodCallsFor('insert'), isEmpty);
      expect(find.byType(SheetHeader), findsNothing);
    });

    testWidgets('names the pad\'s confirm key Save this line', (tester) async {
      await openEditSheet(tester);

      await tester.tap(find.byKey(const Key('material_quantity_field')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<CoreNumberKeypad>(find.byType(CoreNumberKeypad))
            .confirmLabel,
        l10n.saveThisLineButton,
      );
    });

    group('deleting the line', () {
      Future<void> tapDelete(WidgetTester tester) async {
        await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
        await tester.pumpAndSettle();
      }

      testWidgets('asks first, naming the line and the estimate', (
        tester,
      ) async {
        await openEditSheet(tester);

        await tapDelete(tester);

        expect(find.text(l10n.deleteLineDialogTitle), findsOneWidget);
        expect(
          find.text(
            'Rebar will be deleted from Bedroom 2. This cannot be undone.',
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(ConfirmationDialog.primaryButtonKey),
            matching: find.text('No, keep it'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(ConfirmationDialog.secondaryButtonKey),
            matching: find.text('Yes, delete'),
          ),
          findsOneWidget,
        );
        expect(fakeSupabase.getMethodCallsFor('delete'), isEmpty);
      });

      testWidgets('No, keep it leaves the line stored and the sheet open', (
        tester,
      ) async {
        await openEditSheet(tester);
        await tapDelete(tester);

        await tester.tap(find.byKey(ConfirmationDialog.primaryButtonKey));
        await tester.pumpAndSettle();

        expect((await storedLine()).id, 'item-1');
        expect(find.byType(SheetHeader), findsOneWidget);
        expect(dialogTitle(), findsNothing);
      });

      testWidgets('Yes, delete removes the stored line and closes the sheet', (
        tester,
      ) async {
        await openEditSheet(tester);
        await tapDelete(tester);

        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        final items = await Modular.get<CostItemRepository>()
            .getCostItemsForEstimate('estimate-1');
        expect(items.getRightOrNull(), isEmpty);
        expect(find.byType(SheetHeader), findsNothing);
      });

      testWidgets('a failed delete says so and keeps the sheet open', (
        tester,
      ) async {
        await openEditSheet(tester);
        fakeSupabase.shouldThrowOnDelete = true;
        await tapDelete(tester);

        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.text(l10n.deleteLineFailedError), findsOneWidget);
        expect(find.byType(SheetHeader), findsOneWidget);
      });

      testWidgets('focus goes back to Delete this line after a failed delete', (
        tester,
      ) async {
        await openEditSheet(tester);
        fakeSupabase.shouldThrowOnDelete = true;
        await tapDelete(tester);

        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        final deleteFocus = tester
            .widget<Focus>(
              find.descendant(
                of: find.byKey(AddToEstimateFooter.deleteButtonKey),
                matching: find.byType(Focus),
              ),
            )
            .focusNode!;
        expect(deleteFocus.hasPrimaryFocus, isTrue);
      });

      testWidgets('a failed save says the change was not saved', (
        tester,
      ) async {
        await openEditSheet(tester);
        await enter(tester, 'material_quantity_field', '7');
        fakeSupabase.shouldThrowOnUpdate = true;

        await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
        await tester.pumpAndSettle();

        expect(find.text(l10n.saveLineFailedError), findsOneWidget);
        expect(find.text(l10n.addToEstimateFailedError), findsNothing);
      });
    });
  });

  group('the material sheet opened on a saved sample-rate line', () {
    final paint = rebar.copyWith(
      itemName: 'Interior paint · ProClassic',
      typedSearchName: 'Interior paint',
      itemTotalCost: 171.6,
      unitPrice: const Money(amount: 52.0),
      quantity: const Quantity(value: 3.0, unit: Unit.gallons),
      wastePercent: 10.0,
      rateStatus: RateStatus.sampleRateUnverified,
    );
    final badge = find.byKey(const Key('rate_status_badge'));
    final link = find.byKey(const Key('save_as_default_link'));

    Future<void> saveAsDefault(WidgetTester tester) async {
      await tester.tap(link);
      await tester.pumpAndSettle();
    }

    testWidgets('shows the Sample rate tag, Save as my default and its hint, '
        'which names the typed name', (tester) async {
      await openEditSheet(tester, line: paint);

      expect(badge, findsOneWidget);
      expect(link, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('save_as_default_helper_text')),
          matching: find.text(
            l10n.materialSaveAsDefaultHelperText(
              r'$52.00 /gal',
              l10n.yourRatesName,
              'interior paint',
            ),
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.noChangeYetLabel), findsOneWidget);
    });

    testWidgets('Save as my default saves the price to Your rates under the '
        'material name, and the tag and the link go', (tester) async {
      await openEditSheet(tester, line: paint);

      await saveAsDefault(tester);

      final rates = await Modular.get<YourRatesRepository>().search(
        '',
        category: CostItemType.material,
        companyId: 'company-1',
      );
      final saved = rates.getRightOrNull()!.single;
      expect(saved.itemName, 'Interior paint · ProClassic');
      expect(saved.rate.amount, 52);
      expect(saved.unit, Unit.gallons);
      expect(badge, findsNothing);
      expect(link, findsNothing);
      expect(
        find.text(
          l10n.materialSavedToYourRatesHint(
            l10n.yourRatesName,
            'interior paint',
          ),
          findRichText: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('a failed Save as my default says so, keeps the tag and the '
        'link, and is no change to the line', (tester) async {
      await openEditSheet(tester, line: paint);
      database.failRowInserts = true;

      await saveAsDefault(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('save_as_default_error')),
          matching: find.text(l10n.yourRatesSaveFailedError),
        ),
        findsOneWidget,
      );
      expect(badge, findsOneWidget);
      expect(link, findsOneWidget);
      expect(find.text(l10n.noChangeYetLabel), findsOneWidget);
    });

    testWidgets('Delete this line asks only after a running Save as my default '
        'ends', (tester) async {
      await openEditSheet(tester, line: paint);
      final saveOnPhone = Completer<void>();
      database.insertGate = saveOnPhone;
      await saveAsDefault(tester);

      await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
      await tester.pumpAndSettle();

      expect(dialogTitle(), findsNothing);

      saveOnPhone.complete();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
      await tester.pumpAndSettle();

      expect(find.text(l10n.deleteLineDialogTitle), findsOneWidget);
    });

    testWidgets('going back after Save as my default asks "Discard changes?" '
        'and names the saved default', (tester) async {
      await openEditSheet(tester, line: paint);
      await saveAsDefault(tester);

      await tapBack(tester);

      expect(dialogTitle(), findsOneWidget);
      expect(
        find.text(
          'Your changes to Interior paint · ProClassic will be lost. The line '
          r'stays at $171.60. Your default is now $52.00.',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('Save this line after Save as my default takes the tag off '
        'the stored line', (tester) async {
      await openEditSheet(tester, line: paint);
      await saveAsDefault(tester);

      await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
      await tester.pumpAndSettle();

      final line = await storedLine();
      expect(line.rateStatus, RateStatus.ownRateConfirmed);
      expect(line.itemTotalCost, 171.6);
    });
  });

  group('the material sheet for a new line', () {
    testWidgets('has no Delete this line button', (tester) async {
      sheetBloc = Modular.get<MaterialCostFormBloc>();
      addTearDown(sheetBloc.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: BlocProvider<MaterialCostFormBloc>.value(
              value: sheetBloc,
              child: CostItemFormScreen(
                type: CostItemType.material,
                estimationId: 'estimate-1',
                router: FakeAppRouter(),
                yourRatesBlocFactory: () => Modular.get<YourRatesBloc>(),
                clock: FakeClockImpl(),
                presentAsSheet: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(AddToEstimateFooter.deleteButtonKey), findsNothing);
      expect(
        tester
            .widget<CoreButton>(find.byKey(AddToEstimateFooter.buttonKey))
            .label,
        isNot(l10n.saveThisLineButton),
      );
    });
  });
}
