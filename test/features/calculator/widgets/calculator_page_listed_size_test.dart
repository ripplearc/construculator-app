import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../utils/calculator_test_harness.dart';

void main() {
  setUpAll(loadAppFontsAll);

  setUp(CoreToast.disableTimers);

  tearDown(() {
    CoreToast.cleanup();
    CoreToast.enableTimers();
  });

  final l10n = AppLocalizationsEn();
  const panel = Key('calculator_detail_panel');
  final widthTitle = '${l10n.calculatorSizeEditorWidthField}*';
  final feetInTheList = l10n.calculatorSizeEditorAlreadyListedAsError(
    '4ft x 8ft',
    '48in x 96in',
  );

  Future<void> pumpPage(
    WidgetTester tester, {
    FakeTradeStoresRepository? stores,
    Size size = const Size(390, 844),
  }) async {
    final harness = CalculatorTestHarness.disposedAfterTest(stores: stores);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: createTestTheme(),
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
    tester.element(find.byType(CoreKeyboard).first),
  );

  List<String> sizes(WidgetTester tester) => [
    for (final row in blocOf(tester).state.sizeTable!.rows) row.sizeText,
  ];

  Finder inEditor(Finder finder) =>
      find.descendant(of: find.byType(CoreValueEditorSheet), matching: finder);

  Finder field(String text) => inEditor(
    find.byWidgetPredicate(
      (widget) => widget is EditableText && widget.controller.text == text,
    ),
  );

  Finder underWidth(String error) => find.descendant(
    of: inEditor(find.widgetWithText(CoreTextField, widthTitle)),
    matching: find.text(error),
  );

  Future<void> tapShown(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> type180SquareFeet(WidgetTester tester) async {
    for (final key in const ['one', 'eight', 'zero', 'feet', 'feet']) {
      await tester.tap(find.byKey(ValueKey('calc_key_$key')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> foldKeypad(WidgetTester tester) async {
    await tester.tap(
      find.bySemanticsLabel(l10n.calculatorKeypadHandleHideSemantics),
    );
    await tester.pumpAndSettle();
  }

  Future<void> typeInEditor(WidgetTester tester, List<String> keys) async {
    for (final key in keys) {
      await tester.tap(inEditor(find.byKey(ValueKey('calc_key_$key'))));
      await tester.pump();
    }
  }

  Future<void> openAddSize(WidgetTester tester) => tapShown(
    tester,
    find.bySemanticsLabel(l10n.calculatorSheetTableAddButton),
  );

  Future<void> openPencil(WidgetTester tester, String rowId) => tapShown(
    tester,
    find.byKey(CoreGeometryArea.editRowKey('sheet-quantities', rowId)),
  );

  Future<void> tapAddOrUpdate(WidgetTester tester) async {
    await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
    await tester.pumpAndSettle();
  }

  Future<void> typeSize(
    WidgetTester tester,
    List<String> length,
    List<String> width,
  ) async {
    await typeInEditor(tester, length);
    await tapShown(tester, inEditor(find.text(widthTitle)));
    await typeInEditor(tester, width);
  }

  group('CA-1630: the size editor refuses a size already in the list (rows '
      '496 and 526)', () {
    for (final (length, width, error) in [
      (const ['four', 'feet'], const ['eight', 'feet'], feetInTheList),
      (
        const ['four', 'eight', 'inch'],
        const ['nine', 'six', 'inch'],
        l10n.calculatorSizeEditorAlreadyListedError('48in x 96in'),
      ),
    ]) {
      testWidgets('Add says "$error" under the field as often as it is tapped, '
          'adds nothing and keeps the focus there; the next key clears the '
          'words and a new size is added', (tester) async {
        await pumpPage(tester);
        await type180SquareFeet(tester);
        await foldKeypad(tester);

        await openAddSize(tester);
        await typeSize(tester, length, width);
        for (var tap = 0; tap < 2; tap++) {
          await tapAddOrUpdate(tester);
          expect(underWidth(error), findsOneWidget);
          expect(find.byKey(CoreValueEditorSheet.submitErrorKey), findsNothing);
          expect(sizes(tester), hasLength(3));
        }

        // The keys reach the field the refusal put the focus on.
        await typeInEditor(tester, const ['clearAll']);
        expect(inEditor(find.text(error)), findsNothing);
        await typeInEditor(tester, const ['one', 'two', 'feet']);
        await tapAddOrUpdate(tester);

        expect(find.byType(CoreValueEditorSheet), findsNothing);
        expect(sizes(tester).last, '48in x 144in');
      });
    }

    testWidgets('the words show as soon as the last field is left, and a key '
        'in the other field clears them', (tester) async {
      await pumpPage(tester);
      await type180SquareFeet(tester);
      await foldKeypad(tester);

      await openAddSize(tester);
      await typeSize(tester, const ['four', 'feet'], const ['eight', 'feet']);
      expect(inEditor(find.text(feetInTheList)), findsNothing);
      await tapShown(tester, field('4Feet'));
      expect(underWidth(feetInTheList), findsOneWidget);

      await typeInEditor(tester, const ['clearAll', 'five']);
      expect(inEditor(find.text(feetInTheList)), findsNothing);
    });

    testWidgets('an empty Width keeps its own words', (tester) async {
      await pumpPage(tester);
      await type180SquareFeet(tester);
      await foldKeypad(tester);

      await openAddSize(tester);
      await typeInEditor(tester, const ['four', 'feet']);
      await tapAddOrUpdate(tester);

      expect(underWidth(l10n.calculatorSizeEditorSizeError), findsOneWidget);
      expect(
        inEditor(find.textContaining('is already in the list')),
        findsNothing,
      );
    });

    testWidgets('Update of the 48in x 108in row to 48in x 8ft is refused under '
        'the field and the row keeps its size', (tester) async {
      await pumpPage(tester);
      await type180SquareFeet(tester);
      await foldKeypad(tester);

      await openPencil(tester, 'sheet_48x108in');
      await tapShown(tester, field('108 Inch'));
      await typeInEditor(tester, const ['clearAll', 'eight', 'feet']);
      await tapAddOrUpdate(tester);

      expect(
        underWidth(
          l10n.calculatorSizeEditorAlreadyListedAsError(
            '48in x 8ft',
            '48in x 96in',
          ),
        ),
        findsOneWidget,
      );
      expect(sizes(tester), ['48in x 96in', '48in x 108in', '48in x 120in']);
    });

    testWidgets('Update with nothing changed closes the editor: a row is not '
        'refused for its own size, and no row is named to flash', (
      tester,
    ) async {
      await pumpPage(tester);
      await type180SquareFeet(tester);
      await foldKeypad(tester);

      await openPencil(tester, 'sheet_48x96in');
      await tapShown(tester, field('96 Inch'));
      await tapAddOrUpdate(tester);

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(blocOf(tester).state.sizeRowChange, isNull);
    });

    testWidgets('Update from the pill of a count is refused the same way and '
        'the count stays 5.63 sheets', (tester) async {
      await pumpPage(tester);
      await type180SquareFeet(tester);
      final bloc = blocOf(tester);
      bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
      await tester.pumpAndSettle();

      await tapShown(
        tester,
        find.byKey(CoreDisplayArea.dependentKeyTestKey(0)),
      );
      await tapShown(tester, field('96 Inch'));
      await typeInEditor(tester, const ['clearAll', 'nine', 'feet']);
      await tapAddOrUpdate(tester);

      expect(
        underWidth(
          l10n.calculatorSizeEditorAlreadyListedAsError(
            '48in x 9ft',
            '48in x 108in',
          ),
        ),
        findsOneWidget,
      );
      expect(bloc.state.valueText, '5.63');
      expect(bloc.state.sizeNotAdded, isFalse);
    });

    testWidgets('Update from the pill with nothing changed closes the editor', (
      tester,
    ) async {
      await pumpPage(tester);
      await type180SquareFeet(tester);
      final bloc = blocOf(tester);
      bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
      await tester.pumpAndSettle();

      await tapShown(
        tester,
        find.byKey(CoreDisplayArea.dependentKeyTestKey(0)),
      );
      await tapShown(tester, field('96 Inch'));
      await tapAddOrUpdate(tester);

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(bloc.state.valueText, '5.63');
    });

    testWidgets('the words fit a 320 px wide phone at text scale 2.0', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpPage(tester, size: const Size(320, 844));
      await type180SquareFeet(tester);
      // TODO: [CA-1737] Fold the keypad with no error to catch once the
      // "Dimensions" and "Expand" line of CoreUI's detail panel fits here.
      // https://ripplearc.youtrack.cloud/issue/CA-1737
      final errors = <String>[];
      final reportError = FlutterError.onError;
      FlutterError.onError = (details) => errors.add('$details');
      await foldKeypad(tester);
      FlutterError.onError = reportError;
      expect(
        errors.single,
        allOf(
          contains('A RenderFlex overflowed by'),
          contains('pixels on the right.'),
          contains('geometry_area/parts/dimensions_section.dart'),
        ),
      );

      await openAddSize(tester);
      await typeSize(tester, const ['four', 'feet'], const ['eight', 'feet']);
      await tapAddOrUpdate(tester);

      expect(underWidth(feetInTheList), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('CA-1630: the row that Add or Update changed comes into view and '
      'flashes (row 230)', () {
    Future<FakeTradeStoresRepository> longList() async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      for (var side = 50; side < 66; side++) {
        await stores.addSize(
          StoredSize(
            store: SizeStore.sheet,
            width: Length(side * Length.ticksPerInch, unit: Unit.inch),
            height: const Length(96 * Length.ticksPerInch, unit: Unit.inch),
            position: 0,
          ),
        );
      }
      return stores;
    }

    Finder card(String rowId) =>
        find.byKey(CoreGeometryArea.rowCardKey('sheet-quantities', rowId));

    void expectInView(WidgetTester tester, String rowId) {
      final shown = tester.getRect(find.byKey(panel));
      final row = tester.getRect(card(rowId));
      expect(row.top, greaterThanOrEqualTo(shown.top));
      expect(row.bottom, lessThanOrEqualTo(shown.bottom));
    }

    bool flashes(WidgetTester tester, String rowId) {
      final ring = tester.widget<Container>(card(rowId)).foregroundDecoration;
      return ring is BoxDecoration && ring.border != null;
    }

    for (final phone in const [Size(390, 844), Size(320, 640)]) {
      testWidgets('after Add the new row at the end of a long list, on a '
          '${phone.width} x ${phone.height} phone', (tester) async {
        await pumpPage(tester, size: phone, stores: await longList());
        await type180SquareFeet(tester);
        await foldKeypad(tester);
        await openAddSize(tester);
        await typeSize(
          tester,
          const ['four', 'feet'],
          const ['one', 'two', 'feet'],
        );
        // The table measures the panel once, when the change arrives, so the
        // panel must keep its place from the tap until the editor is gone.
        final panelBefore = tester.getRect(find.byKey(panel));
        await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
        while (find.byType(CoreValueEditorSheet).evaluate().isNotEmpty) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.getRect(find.byKey(panel)), panelBefore);
        }

        final rowId = blocOf(tester).state.sizeTable!.rows.last.id;
        expect(flashes(tester, rowId), isTrue);
        await tester.pumpAndSettle();
        expect(sizes(tester).last, '48in x 144in');
        expectInView(tester, rowId);
        expect(flashes(tester, rowId), isFalse);
      });
    }

    testWidgets('after Update from the pencil the row in its place, and once '
        'more when the same row is changed again', (tester) async {
      await pumpPage(tester, stores: await longList());
      await type180SquareFeet(tester);
      await foldKeypad(tester);
      for (final (opened, key, size) in const [
        ('96 Inch', 'nine', '55in x 108in'),
        ('108 Inch', 'seven', '55in x 84in'),
      ]) {
        final row = blocOf(tester).state.sizeTable!.rows[8];
        await openPencil(tester, row.id);
        await tapShown(tester, field(opened));
        await typeInEditor(tester, ['clearAll', key, 'feet']);
        await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        final rowId = blocOf(tester).state.sizeRowChange!.rowId;
        expect(sizes(tester)[8], size);
        expect(flashes(tester, rowId), isTrue);
        await tester.pumpAndSettle();
        expect(flashes(tester, rowId), isFalse);
        expectInView(tester, rowId);
      }
    });

    testWidgets('after Update from the pill of a count over the folded '
        'keypad', (tester) async {
      await pumpPage(tester, stores: await longList());
      await type180SquareFeet(tester);
      final bloc = blocOf(tester);
      final last = bloc.state.suggestions.lastWhere(
        (offer) => offer.kind == CalculatorSuggestionKind.materialCount,
      );
      bloc.add(CalculatorSuggestionAccepted(last));
      await tester.pumpAndSettle();
      await foldKeypad(tester);
      await tapShown(
        tester,
        find.byKey(CoreDisplayArea.dependentKeyTestKey(0)),
      );
      await tapShown(tester, field('96 Inch'));
      await typeInEditor(tester, const ['clearAll', 'nine', 'feet']);
      await tapAddOrUpdate(tester);

      expect(sizes(tester).last, '65in x 108in');
      expectInView(tester, bloc.state.sizeTable!.rows.last.id);
    });
  });
}
