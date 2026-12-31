import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../utils/calculator_test_harness.dart';

void main() {
  setUpAll(loadAppFontsAll);

  final l10n = AppLocalizationsEn();

  Finder inEditor(Finder finder) =>
      find.descendant(of: find.byType(CoreValueEditorSheet), matching: finder);

  Future<void> typeInEditor(WidgetTester tester, List<String> keys) async {
    for (final key in keys) {
      await tester.tap(inEditor(find.byKey(ValueKey('calc_key_$key'))));
      await tester.pump();
    }
  }

  Future<void> openTheTable(WidgetTester tester, ThemeData theme) async {
    await tester.pumpWidget(
      MaterialApp(
        key: ValueKey(theme.brightness),
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );
    await tester.pump();
    BlocProvider.of<CalculatorBloc>(tester.element(find.byType(CoreKeyboard)))
      ..add(const CalculatorDigitPressed('1'))
      ..add(const CalculatorDigitPressed('8'))
      ..add(const CalculatorDigitPressed('0'))
      ..add(const CalculatorUnitSelected(Unit.foot))
      ..add(const CalculatorUnitSelected(Unit.foot));
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel(l10n.calculatorKeypadHandleHideSemantics),
    );
    await tester.pumpAndSettle();
  }

  Future<void> expectReadable(WidgetTester tester, String words) async {
    final error = inEditor(find.text(words));
    expect(error, findsOneWidget);
    expect(inEditor(find.bySemanticsLabel(words)), findsOneWidget);
    await expectLater(
      tester,
      meetsGuideline(CustomMinimumContrastGuideline(finder: error)),
    );
    await expectMeetsTapTargetAndLabelGuidelines(
      tester,
      error,
      checkTapTargetSize: false,
      checkTextContrast: false,
    );
  }

  for (final theme in kA11yTestThemes) {
    testWidgets('the words for a size already in the list are read by a screen '
        'reader and have enough contrast, on Add and on Update, in the '
        '${theme.brightness.name} theme (CA-1630; rows 496 and 526)', (
      tester,
    ) async {
      await setupA11yTest(tester);
      await openTheTable(tester, theme);

      await tester.tap(
        find.bySemanticsLabel(l10n.calculatorSheetTableAddButton),
      );
      await tester.pumpAndSettle();
      await typeInEditor(tester, const ['four', 'feet']);
      await tester.tap(
        inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
      );
      await tester.pumpAndSettle();
      await typeInEditor(tester, const ['eight', 'feet']);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();
      await expectReadable(
        tester,
        l10n.calculatorSizeEditorAlreadyListedAsError(
          '4ft x 8ft',
          '48in x 96in',
        ),
      );
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(
          CoreGeometryArea.editRowKey('sheet-quantities', 'sheet_48x108in'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        inEditor(
          find.byWidgetPredicate(
            (widget) =>
                widget is EditableText && widget.controller.text == '108 Inch',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await typeInEditor(tester, const ['clearAll', 'nine', 'six', 'inch']);
      await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
      await tester.pumpAndSettle();
      await expectReadable(
        tester,
        l10n.calculatorSizeEditorAlreadyListedError('48in x 96in'),
      );
    });
  }
}
