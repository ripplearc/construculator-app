import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/features/calculator/presentation/widgets/alert_above_editor.dart';
import 'package:construculator/features/calculator/presentation/widgets/calculator_store_editor.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  setUpAll(loadAppFontsAll);

  final l10n = AppLocalizationsEn();
  final editor = find.byType(CoreValueEditorSheet);
  final alert = find.byKey(CalculatorStoreEditor.alertKey);
  final add = find.byKey(CoreResultButton.testKey);
  Finder closeKey() => find.descendant(
    of: alert,
    matching: find.bySemanticsLabel(l10n.closeButton),
  );

  void setScreen(
    WidgetTester tester,
    Size size, {
    double statusBar = 0,
    double textScale = 1,
  }) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..padding = FakeViewPadding(top: statusBar)
      ..viewPadding = FakeViewPadding(top: statusBar);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<void> openEditor(
    WidgetTester tester, {
    required Future<CalculatorToast?> Function(List<String> fields)? onSubmit,
    ValueChanged<SizeEntryResult?>? onClosed,
  }) async {
    const openKey = Key('open_editor');
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(
          builder: (context) => TextButton(
            key: openKey,
            onPressed: () async {
              final result = await CalculatorStoreEditor.show(
                context: context,
                labels: CalculatorLabelFormatter(l10n),
                onSubmit: onSubmit,
                editorBuilder: (onSubmit) => CoreValueEditorSheet(
                  titles: [
                    l10n.calculatorSizeEditorLengthField,
                    l10n.calculatorSizeEditorWidthField,
                  ],
                  addSizeTitle: l10n.calculatorSheetTableAddButton,
                  editSizeTitle: l10n.calculatorSizeEditorEditTitle,
                  resultLabel: l10n.calculatorSizeEditorAddButton,
                  onSubmit: onSubmit,
                ),
              );
              onClosed?.call(result);
            },
            child: const SizedBox(),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(openKey));
    await tester.pumpAndSettle();
  }

  Future<CalculatorToast?> refuse(List<String> fields) async =>
      const CalculatorSizeNotAddedToast();

  void expectFieldsAndAddAreFree(WidgetTester tester) {
    final fields = find.descendant(
      of: editor,
      matching: find.byType(CoreTextField),
    );
    for (final name in [
      l10n.calculatorSizeEditorLengthField,
      l10n.calculatorSizeEditorWidthField,
    ]) {
      final field = find.ancestor(of: find.text('$name*'), matching: fields);
      expect(field.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(field).top,
        greaterThanOrEqualTo(tester.getRect(alert).bottom),
      );
    }
    expect(add.hitTestable(), findsOneWidget);
  }

  group('The red Alert above the editor sheet (rows 505 and 525)', () {
    for (final (name, size, statusBar, textScale) in const [
      ('a phone of today', Size(390, 844), 47.0, 1.0),
      ('a small Android phone', Size(360, 640), 24.0, 1.0),
      ('a phone of today with large text', Size(390, 844), 47.0, 1.3),
    ]) {
      testWidgets('on $name it ends 4 px above the sheet', (tester) async {
        setScreen(tester, size, statusBar: statusBar, textScale: textScale);
        await openEditor(tester, onSubmit: refuse);
        final sheet = tester.getRect(editor);
        await tester.tap(add);
        await tester.pumpAndSettle();

        final toast = find.descendant(of: alert, matching: find.byType(Toast));
        expect(sheet.top - tester.getRect(toast).bottom, 4);
        expect(tester.getRect(toast).top, greaterThan(statusBar));
        expect(tester.getRect(editor), sheet);
        expectFieldsAndAddAreFree(tester);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (name, size, statusBar, textScale) in const [
      ('the smallest phone', Size(320, 568), 20.0, 1.0),
      ('the largest text', Size(390, 844), 47.0, 2.0),
      ('the smallest phone with the largest text', Size(320, 568), 20.0, 2.0),
    ]) {
      testWidgets('on $name it sits under the status bar and covers neither a '
          'field nor Add, and its close key can be reached', (tester) async {
        setScreen(tester, size, statusBar: statusBar, textScale: textScale);
        await openEditor(tester, onSubmit: refuse);
        final sheet = tester.getRect(editor);
        await tester.tap(add);
        await tester.pumpAndSettle();

        expect(tester.getRect(alert).top, statusBar);
        expect(tester.getRect(alert).bottom, greaterThan(sheet.top));
        expect(tester.getRect(editor), sheet);
        expectFieldsAndAddAreFree(tester);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(closeKey());
        await tester.pump();
        await tester.tap(closeKey());
        await tester.pumpAndSettle();
        expect(alert, findsNothing);
        expect(tester.getRect(editor), sheet);
      });
    }

    testWidgets('a sheet as tall as the screen, a phone on its side, keeps it '
        'on the screen, under the status bar and above Add', (tester) async {
      setScreen(tester, const Size(844, 390), statusBar: 24);
      await openEditor(tester, onSubmit: refuse);
      final sheet = tester.getRect(editor);
      await tester.tap(add);
      await tester.pumpAndSettle();

      expect(tester.getRect(alert).top, 24);
      expect(tester.getRect(alert).height, greaterThan(0));
      expect(tester.getRect(editor), sheet);
      expect(add.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(closeKey());
      await tester.pump();
      await tester.tap(closeKey());
      await tester.pumpAndSettle();
      expect(alert, findsNothing);
    });

    testWidgets('a phone turned on its side while it shows moves it with the '
        'sheet', (tester) async {
      setScreen(tester, const Size(390, 844), statusBar: 47);
      await openEditor(tester, onSubmit: refuse);
      await tester.tap(add);
      await tester.pumpAndSettle();

      setScreen(tester, const Size(320, 568), statusBar: 20);
      await tester.pumpAndSettle();

      expect(tester.getRect(alert).top, 20);
      expectFieldsAndAddAreFree(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a status bar that changes its height moves it, also when '
        'nothing else on the screen changes', (tester) async {
      setScreen(tester, const Size(400, 600));
      const alertKey = Key('alert');
      for (final statusBarHeight in [20.0, 47.0, 0.0]) {
        await tester.pumpWidget(
          Align(
            alignment: Alignment.bottomCenter,
            child: AlertAboveEditor(
              statusBarHeight: statusBarHeight,
              editorFields: null,
              alert: const SizedBox(key: alertKey, height: 200),
              editor: const SizedBox(height: 500),
            ),
          ),
        );

        expect(tester.getRect(find.byKey(alertKey)).top, statusBarHeight);
      }
    });

    testWidgets('an editor with no store to ask closes on the commit with its '
        'fields and shows no Alert', (tester) async {
      setScreen(tester, const Size(390, 844));
      final closed = <SizeEntryResult?>[];
      await openEditor(tester, onSubmit: null, onClosed: closed.add);
      await tester.tap(add);
      await tester.pumpAndSettle();

      expect(editor, findsNothing);
      expect(alert, findsNothing);
      expect(
        closed.single,
        isA<SizeEntryResult>().having((r) => r.values, 'values', ['', '']),
      );
    });
  });
}
