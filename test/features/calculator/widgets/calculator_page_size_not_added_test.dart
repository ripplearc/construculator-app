import 'dart:async';

import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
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
    required FakeTradeStoresRepository stores,
  }) async {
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
          calculatorBlocFactory: () => calculatorBlocForTests(stores: stores),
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

  Finder handle() => find.bySemanticsLabel(
    AppLocalizationsEn().calculatorKeypadHandleHideSemantics,
  );

  Finder inPanel(String text) => find.descendant(
    of: find.byKey(const Key('calculator_detail_panel')),
    matching: find.text(text),
  );

  Finder inEditor(Finder finder) =>
      find.descendant(of: find.byType(CoreValueEditorSheet), matching: finder);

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

  Future<void> openAddSize(WidgetTester tester) async {
    await tester.tap(
      find.bySemanticsLabel(l10nOf(tester).calculatorSheetTableAddButton),
    );
    await tester.pumpAndSettle();
  }

  group('A size the store refuses in the size editor opened by "+ Add size" '
      '(term 2.16; decision tree rows 505, 525 and 683; CA-1538)', () {
    testWidgets('a size the store refuses keeps the editor open with Length '
        'and Width as typed and says "Size not added" above the fields; the '
        'page shows no Alert; Add again once the store takes it closes the '
        'editor (rows 505 and 525; CA-1538)', (tester) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await pumpPage(tester, stores: stores);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final bloc = blocOf(tester);
      stores.writeFailure = const CalculatorFailure(
        errorType: CalculatorErrorType.storageError,
      );

      await openAddSize(tester);
      await typeInEditor(tester, const ['calc_key_four', 'calc_key_feet']);
      await tester.tap(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
      );
      await tester.pump();
      await typeInEditor(tester, const [
        'calc_key_one',
        'calc_key_two',
        'calc_key_feet',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      final error = inEditor(find.byKey(CoreValueEditorSheet.submitErrorKey));
      expect(error, findsOneWidget);
      expect(
        find.descendant(
          of: error,
          matching: find.text(l10n.calculatorToastSizeNotAddedTitle),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: error,
          matching: find.text(l10n.calculatorToastSizeNotAddedBody),
        ),
        findsOneWidget,
      );
      final fields = tester
          .widgetList<EditableText>(inEditor(find.byType(EditableText)))
          .map((field) => field.controller.text)
          .toList();
      expect(fields, ['4Feet', '12Feet']);
      expect(find.byType(Toast), findsNothing);
      expect(bloc.state.sizeTable!.rows, hasLength(3));

      stores.writeFailure = null;
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(inPanel('48in x 144in'), findsOneWidget);
    });

    testWidgets('with nobody signed in Add closes the editor with no words '
        'of its own and adds nothing: the sign-in screen answers it (N2)', (
      tester,
    ) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await pumpPage(tester, stores: stores);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final bloc = blocOf(tester);
      stores.signedIn = false;

      await openAddSize(tester);
      await typeInEditor(tester, const ['calc_key_four', 'calc_key_feet']);
      await tester.tap(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
      );
      await tester.pump();
      await typeInEditor(tester, const [
        'calc_key_one',
        'calc_key_two',
        'calc_key_feet',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(find.byType(Toast), findsNothing);
      expect(find.text(l10n.calculatorToastSizeNotAddedTitle), findsNothing);
      expect(bloc.state.sizeTable!.rows, hasLength(3));
    });

    testWidgets('the editor can be dragged down and closed while it says '
        '"Size not added" (row 505)', (tester) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await pumpPage(tester, stores: stores);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final bloc = blocOf(tester);
      stores.writeFailure = const CalculatorFailure(
        errorType: CalculatorErrorType.storageError,
      );

      await openAddSize(tester);
      await typeInEditor(tester, const ['calc_key_four', 'calc_key_feet']);
      await tester.tap(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
      );
      await tester.pump();
      await typeInEditor(tester, const [
        'calc_key_one',
        'calc_key_two',
        'calc_key_feet',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();
      expect(
        inEditor(find.byKey(CoreValueEditorSheet.submitErrorKey)),
        findsOneWidget,
      );

      await tester.drag(
        inEditor(find.text(l10n.calculatorSheetTableAddButton)),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      expect(find.byType(Toast), findsNothing);
      expect(bloc.state.sizeTable!.rows, hasLength(3));
    });

    testWidgets('the editor dragged closed while Add waits for the store '
        'stays closed: a refusal that comes after it shows the page\'s red '
        'Alert "Size not added" and adds nothing, and its Close closes it '
        '(row 683)', (tester) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await pumpPage(tester, stores: stores);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final bloc = blocOf(tester);
      final storeAnswers = Completer<void>();
      stores
        ..writeGate = storeAnswers.future
        ..writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );

      await openAddSize(tester);
      await typeInEditor(tester, const ['calc_key_four', 'calc_key_feet']);
      await tester.tap(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
      );
      await tester.pump();
      await typeInEditor(tester, const [
        'calc_key_one',
        'calc_key_two',
        'calc_key_feet',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pump();
      await tester.drag(
        inEditor(find.text(l10n.calculatorSheetTableAddButton)),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CoreValueEditorSheet), findsNothing);

      storeAnswers.complete();
      await tester.pumpAndSettle();

      expect(find.byType(CoreValueEditorSheet), findsNothing);
      final alert = find.byKey(const ValueKey('calculator_alert'));
      expect(
        find.descendant(
          of: alert,
          matching: find.text(l10n.calculatorToastSizeNotAddedTitle),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: alert,
          matching: find.text(l10n.calculatorToastSizeNotAddedBody),
        ),
        findsOneWidget,
      );
      expect(bloc.state.sizeTable!.rows, hasLength(3));

      await tester.tap(
        find.descendant(
          of: alert,
          matching: find.bySemanticsLabel(l10n.closeButton),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.calculatorToastSizeNotAddedTitle), findsNothing);
    });

    testWidgets('"+ Add size" closes the page\'s "Size not added" Alert as '
        'it opens the editor (row 683)', (tester) async {
      final stores = FakeTradeStoresRepository();
      addTearDown(stores.dispose);
      await pumpPage(tester, stores: stores);
      final l10n = l10nOf(tester);
      await foldOn180SquareFeet(tester);
      final storeAnswers = Completer<void>();
      stores
        ..writeGate = storeAnswers.future
        ..writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
      await openAddSize(tester);
      await typeInEditor(tester, const ['calc_key_four', 'calc_key_feet']);
      await tester.tap(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
      );
      await tester.pump();
      await typeInEditor(tester, const [
        'calc_key_one',
        'calc_key_two',
        'calc_key_feet',
      ]);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pump();
      await tester.drag(
        inEditor(find.text(l10n.calculatorSheetTableAddButton)),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      storeAnswers.complete();
      await tester.pumpAndSettle();
      expect(find.text(l10n.calculatorToastSizeNotAddedTitle), findsOneWidget);

      await openAddSize(tester);

      expect(find.byType(CoreValueEditorSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('calculator_alert')),
          matching: find.text(l10n.calculatorToastSizeNotAddedTitle),
        ),
        findsNothing,
      );
    });
  });
}
