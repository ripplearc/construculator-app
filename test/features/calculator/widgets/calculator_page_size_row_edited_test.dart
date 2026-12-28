import 'dart:async';

import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../utils/calculator_test_harness.dart';

void main() {
  setUpAll(loadAppFontsAll);

  // A save with no profile signed in raises an error toast, whose timer
  // would outlive the test.
  setUp(CoreToast.disableTimers);

  tearDown(() {
    CoreToast.cleanup();
    CoreToast.enableTimers();
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    FakeTradeStoresRepository? stores,
    bool signedIn = false,
  }) async {
    final harness = CalculatorTestHarness.disposedAfterTest(stores: stores);
    if (signedIn) harness.signIn(harness.userWith({}));
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: harness.createBloc,
        ),
      ),
    );
  }

  CalculatorBloc blocOf(WidgetTester tester) => BlocProvider.of<CalculatorBloc>(
    tester.element(find.byType(CoreKeyboard)),
  );

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(CoreKeyboard)))!;

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  group('CA-1524: a sheet table row\'s pencil opens the size editor on the '
      'stored size (Section 1.4; walkthrough 11.5; term 2.18)', () {
    const panel = Key('calculator_detail_panel');

    Finder handle() => find.bySemanticsLabel(
      AppLocalizationsEn().calculatorKeypadHandleHideSemantics,
    );

    Finder inPanel(String text) =>
        find.descendant(of: find.byKey(panel), matching: find.text(text));

    Finder inEditor(Finder finder) => find.descendant(
      of: find.byType(CoreValueEditorSheet),
      matching: finder,
    );

    List<String> editorFields(WidgetTester tester) => tester
        .widgetList<EditableText>(inEditor(find.byType(EditableText)))
        .map((field) => field.controller.text)
        .toList();

    Future<void> foldOn180SquareFeet(WidgetTester tester) async {
      for (final key in const [
        'calc_key_one',
        'calc_key_eight',
        'calc_key_zero',
        'calc_key_feet',
        'calc_key_feet',
      ]) {
        await press(tester, key);
      }
      await settle(tester);
      await tester.tap(handle());
      await settle(tester);
    }

    Future<void> typeInEditor(WidgetTester tester, List<String> keys) async {
      for (final key in keys) {
        await tester.tap(inEditor(find.byKey(ValueKey(key))));
        await tester.pump();
      }
    }

    String spoken48By96(AppLocalizations l10n) =>
        l10n.calculatorSheetTableSpokenSize(
          l10n.calculatorSheetTableSpokenSide(48, '48', 'inch'),
          l10n.calculatorSheetTableSpokenSide(96, '96', 'inch'),
        );

    Finder pencilOf48By96(WidgetTester tester) => find.bySemanticsLabel(
      l10nOf(
        tester,
      ).calculatorSheetTableEditSemantics(spoken48By96(l10nOf(tester))),
    );

    Future<void> openPencilOf48By96(WidgetTester tester) async {
      await tester.tap(pencilOf48By96(tester));
      await tester.pumpAndSettle();
    }

    // A filled field is reached by what it holds, since its floating label
    // takes no tap; the caret is put after the stored faces, so the stored
    // height is deleted before the new one is typed.
    Future<void> retypeWidthAs(
      WidgetTester tester,
      AppLocalizations l10n,
      List<String> keys,
    ) async {
      final widthField = inEditor(
        find.byWidgetPredicate(
          (widget) =>
              widget is EditableText && widget.controller.text == '96 Inch',
        ),
      );
      await tester.tap(widthField);
      await tester.pump();
      tester.widget<EditableText>(widthField).controller.selection =
          const TextSelection.collapsed(offset: '96 Inch'.length);
      await tester.pump();
      for (var i = 0; i < '96 Inch'.length; i++) {
        await typeInEditor(tester, const ['calc_key_delete']);
      }
      await typeInEditor(tester, keys);
    }

    testWidgets('the pencil read as "Edit 48 inches by 96 inches" opens the '
        'editor titled Edit size with Length "48 Inch" and Width "96 Inch" '
        'filled and an Update key (rows 221, 222 and 633)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);

      await openPencilOf48By96(tester);

      expect(
        inEditor(find.text(l10n.calculatorSizeEditorEditTitle)),
        findsOneWidget,
      );
      expect(editorFields(tester), ['48 Inch', '96 Inch']);
      expect(
        inEditor(find.text(l10n.calculatorSizeEditorUpdateButton)),
        findsOneWidget,
      );
      expect(
        inEditor(find.text(l10n.calculatorSizeEditorAddButton)),
        findsNothing,
      );
    });

    testWidgets('Update with Width retyped as 100 [Inch] rewrites the row '
        'in its place: it reads 48in x 100in at 5.40, the other rows and '
        'Area 180ft² stay (rule 4.7)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final tape = blocOf(tester).state.tape;

      await openPencilOf48By96(tester);
      await retypeWidthAs(tester, l10n, const [
        'calc_key_one',
        'calc_key_zero',
        'calc_key_zero',
        'calc_key_inch',
      ]);
      expect(editorFields(tester), ['48 Inch', '100Inch']);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(inPanel('48in x 100in'), findsOneWidget);
      expect(inPanel('5.40'), findsOneWidget);
      expect(inPanel('48in x 96in'), findsNothing);
      expect(inPanel('48in x 108in'), findsOneWidget);
      expect(inPanel('48in x 120in'), findsOneWidget);
      final rows = blocOf(tester).state.sizeTable!.rows;
      expect(rows.map((row) => row.sizeText).first, '48in x 100in');
      expect(blocOf(tester).state.tape, tape);
    });

    testWidgets('a width of zero is refused on Update: the field says "Size '
        'must be more than zero.", the editor stays and the row keeps its '
        'size (term 2.16)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final bloc = blocOf(tester);

      await openPencilOf48By96(tester);
      await retypeWidthAs(tester, l10n, const [
        'calc_key_zero',
        'calc_key_inch',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      expect(
        inEditor(find.text(l10n.calculatorSizeEditorSizeError)),
        findsOneWidget,
      );
      expect(bloc.state.sizeTable!.rows.first.sizeText, '48in x 96in');
    });

    testWidgets('under Metric a side too large to spell opens on '
        '"508000000 MM", and with only Width retyped Update is refused under '
        'that field: the editor stays and nothing is written', (tester) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      final largest = const SizeEntryParser().lengthOf(
        '19999999.99Inch',
        MeasurementSystem.imperial,
      )!;
      await stores.addSize(
        StoredSize(
          store: SizeStore.sheet,
          width: largest,
          height: const Length(96 * Length.ticksPerInch, unit: Unit.inch),
          position: 0,
        ),
      );
      await pumpPage(tester, stores: stores, signedIn: true);
      final l10n = l10nOf(tester);
      blocOf(tester).add(const CalculatorUnitSystemChanged(UnitSystem.metric));
      await settle(tester);
      for (final key in const [
        'calc_key_one',
        'calc_key_seven',
        'calc_key_meter',
        'calc_key_meter',
      ]) {
        await press(tester, key);
      }
      await settle(tester);
      await tester.tap(handle());
      await settle(tester);
      final table = tester
          .widget<CoreGeometryArea>(find.byType(CoreGeometryArea))
          .tables
          .single;
      table.onEdit!(table.rows.last, table.rows.length - 1);
      await tester.pumpAndSettle();
      expect(editorFields(tester), ['508000000 MM', '2438 MM']);

      final widthField = inEditor(
        find.byWidgetPredicate(
          (widget) =>
              widget is EditableText && widget.controller.text == '2438 MM',
        ),
      );
      await tester.tap(widthField);
      await tester.pump();
      tester.widget<EditableText>(widthField).controller.selection =
          const TextSelection.collapsed(offset: '2438 MM'.length);
      await tester.pump();
      for (var i = 0; i < '2438 MM'.length; i++) {
        await typeInEditor(tester, const ['calc_key_delete']);
      }
      await typeInEditor(tester, const [
        'calc_key_one',
        'calc_key_zero',
        'calc_key_zero',
        'calc_key_inch',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      expect(
        inEditor(find.text(l10n.calculatorSizeEditorTooLargeError)),
        findsOneWidget,
      );
      final kept =
          (await stores
                  .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                  .first)
              .last;
      expect(
        (kept.width, kept.height),
        (largest, const Length(96 * Length.ticksPerInch, unit: Unit.inch)),
      );
    });

    Finder inPageAlert(Finder finder) => find.descendant(
      of: find.byKey(const ValueKey('calculator_alert')),
      matching: finder,
    );

    Future<Completer<void>> holdARefusedUpdate(
      WidgetTester tester,
      AppLocalizations l10n,
      FakeTradeStoresRepository stores,
    ) async {
      final storeAnswers = Completer<void>();
      stores
        ..writeGate = storeAnswers.future
        ..writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
      await openPencilOf48By96(tester);
      await retypeWidthAs(tester, l10n, const [
        'calc_key_one',
        'calc_key_zero',
        'calc_key_zero',
        'calc_key_inch',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pump();
      return storeAnswers;
    }

    Future<void> dragEditorClosed(
      WidgetTester tester,
      AppLocalizations l10n,
    ) async {
      await tester.drag(
        inEditor(find.text(l10n.calculatorSizeEditorEditTitle)),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CoreValueEditorSheet), findsNothing);
    }

    testWidgets('the editor dragged closed while Update waits for the store '
        'stays closed: a refusal that comes after it shows the page\'s red '
        'Alert "Size not added", the row stays, and the pencil closes the '
        'Alert as it opens the editor again (rows 505, 525 and 683)', (
      tester,
    ) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await pumpPage(tester, stores: stores);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);

      final storeAnswers = await holdARefusedUpdate(tester, l10n, stores);
      await dragEditorClosed(tester, l10n);
      expect(inPageAlert(find.byType(Text)), findsNothing);
      storeAnswers.complete();
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(
        inPageAlert(find.text(l10n.calculatorToastSizeNotAddedTitle)),
        findsOneWidget,
      );
      expect(
        inPageAlert(find.text(l10n.calculatorToastSizeNotAddedBody)),
        findsOneWidget,
      );
      expect(inPanel('48in x 96in'), findsOneWidget);

      await openPencilOf48By96(tester);

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      expect(find.text(l10n.calculatorToastSizeNotAddedTitle), findsNothing);
    });

    testWidgets('a refusal that comes while the Update editor is still open '
        'stays in the editor: the page shows no second Alert, not even once '
        'the editor is dragged closed (rows 505 and 525)', (tester) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await pumpPage(tester, stores: stores);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);

      final storeAnswers = await holdARefusedUpdate(tester, l10n, stores);
      storeAnswers.complete();
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: inEditor(find.byKey(CoreValueEditorSheet.submitErrorKey)),
          matching: find.text(l10n.calculatorToastSizeNotAddedTitle),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.calculatorToastSizeNotAddedTitle), findsOneWidget);

      await dragEditorClosed(tester, l10n);

      expect(find.text(l10n.calculatorToastSizeNotAddedTitle), findsNothing);
      expect(inPanel('48in x 96in'), findsOneWidget);
    });

    testWidgets('a size the store refuses keeps the editor open with the '
        'fields as typed and says "Size not added" above them; Update again '
        'once the store takes it rewrites the row (rows 505 and 525)', (
      tester,
    ) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await pumpPage(tester, stores: stores);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final bloc = blocOf(tester);
      stores.writeFailure = const CalculatorFailure(
        errorType: CalculatorErrorType.storageError,
      );

      await openPencilOf48By96(tester);
      await retypeWidthAs(tester, l10n, const [
        'calc_key_one',
        'calc_key_zero',
        'calc_key_zero',
        'calc_key_inch',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      final error = inEditor(find.byKey(CoreValueEditorSheet.submitErrorKey));
      expect(
        find.descendant(
          of: error,
          matching: find.text(l10n.calculatorToastSizeNotAddedTitle),
        ),
        findsOneWidget,
      );
      expect(editorFields(tester), ['48 Inch', '100Inch']);
      expect(find.byType(Toast), findsNothing);
      expect(bloc.state.sizeTable!.rows.first.sizeText, '48in x 96in');

      stores.writeFailure = null;
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(inPanel('48in x 100in'), findsOneWidget);
    });

    testWidgets('a second edit call while the editor is open opens no '
        'second editor (CoreSizesTableData.onEdit is called on every tap)', (
      tester,
    ) async {
      await pumpPage(tester);
      await foldOn180SquareFeet(tester);
      final table = tester
          .widget<CoreGeometryArea>(find.byType(CoreGeometryArea))
          .tables
          .single;
      final row = table.rows.singleWhere((row) => row.id == 'sheet_48x96in');

      table.onEdit!(row, 0);
      await tester.pumpAndSettle();
      table.onEdit!(row, 0);
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      expect(
        find.byType(CoreValueEditorSheet, skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('closed without Update, the editor opens again from the '
        'pencil', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);

      await openPencilOf48By96(tester);
      await tester.drag(
        inEditor(find.text(l10n.calculatorSizeEditorEditTitle)),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CoreValueEditorSheet), findsNothing);
      await openPencilOf48By96(tester);

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      expect(editorFields(tester), ['48 Inch', '96 Inch']);
    });

    testWidgets('the 48in x 96in default edited to 48in x 100in is the '
        'user\'s size: switched to Metric through View all, the table shows '
        'it as 1219mm x 2540mm beside the metric defaults, and back under '
        'Imperial it still reads 48in x 100in (row 632)', (tester) async {
      await pumpPage(tester, signedIn: true);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      await openPencilOf48By96(tester);
      await retypeWidthAs(tester, l10n, const [
        'calc_key_one',
        'calc_key_zero',
        'calc_key_zero',
        'calc_key_inch',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();
      expect(inPanel('48in x 100in'), findsOneWidget);

      // The system changes on an empty tape only, so the tape is cleared
      // and an area typed again in the new system's units.
      Future<void> switchSystemAndType(List<String> area) async {
        await tester.tap(
          find.bySemanticsLabel(l10n.calculatorKeypadHandleShowSemantics),
        );
        await settle(tester);
        await press(tester, 'calc_key_clearAll');
        await settle(tester);
        await tester.tap(find.text(l10n.calculatorViewAllButton));
        await settle(tester);
        final unitSystemSwitch = find.bySemanticsLabel(
          l10n.calculatorUnitSystemSwitchSemantics,
        );
        await tester.tap(unitSystemSwitch);
        await settle(tester);
        await tester.drag(unitSystemSwitch, const Offset(0, 600));
        await settle(tester);
        for (final key in area) {
          await press(tester, key);
        }
        await settle(tester);
        await tester.tap(handle());
        await settle(tester);
      }

      await switchSystemAndType(const [
        'calc_key_one',
        'calc_key_seven',
        'calc_key_meter',
        'calc_key_meter',
      ]);

      expect(inPanel('1219mm x 2540mm'), findsOneWidget);
      expect(inPanel('1200mm x 2400mm'), findsOneWidget);
      expect(inPanel('48in x 100in'), findsNothing);

      await switchSystemAndType(const [
        'calc_key_one',
        'calc_key_eight',
        'calc_key_zero',
        'calc_key_feet',
        'calc_key_feet',
      ]);

      expect(inPanel('48in x 100in'), findsOneWidget);
      expect(inPanel('48in x 96in'), findsNothing);
      expect(inPanel('1219mm x 2540mm'), findsNothing);
    });

    testWidgets('a card the table no longer holds is read by its size as '
        'written, so its pencil and trash keep a label', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final table = tester
          .widget<CoreGeometryArea>(find.byType(CoreGeometryArea))
          .tables
          .single;
      const gone = CoreSizeCardData(id: 'gone', values: ['50in x 90in', '6']);

      expect(
        (
          table.editRowSemanticsLabelBuilder!(gone),
          table.deleteRowSemanticsLabelBuilder!(gone),
        ),
        (
          l10n.calculatorSheetTableEditSemantics('50in x 90in'),
          l10n.calculatorSheetTableDeleteSemantics('50in x 90in'),
        ),
      );
    });

    testWidgets('a side of exactly one is said in the singular: the user\'s '
        '1in x 96in row is read as "Delete 1 inch by 96 inches" (row 633)', (
      tester,
    ) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await stores.addSize(
        const StoredSize(
          store: SizeStore.sheet,
          width: Length(Length.ticksPerInch, unit: Unit.inch),
          height: Length(96 * Length.ticksPerInch, unit: Unit.inch),
          position: 0,
        ),
      );
      await pumpPage(tester, stores: stores);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final oneInch = l10n.calculatorSheetTableSpokenSide(1, '1', 'inch');

      expect(oneInch, '1 inch');
      expect(
        find.bySemanticsLabel(
          l10n.calculatorSheetTableDeleteSemantics(
            l10n.calculatorSheetTableSpokenSize(
              oneInch,
              l10n.calculatorSheetTableSpokenSide(96, '96', 'inch'),
            ),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the trash button of the 48in x 96in row is read as "Delete '
        '48 inches by 96 inches" (row 633)', (tester) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);

      expect(
        find.bySemanticsLabel(
          l10n.calculatorSheetTableDeleteSemantics(spoken48By96(l10n)),
        ),
        findsOneWidget,
      );
    });
  });
}
