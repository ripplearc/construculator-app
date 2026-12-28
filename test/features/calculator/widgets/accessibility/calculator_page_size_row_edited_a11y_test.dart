import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../utils/calculator_test_harness.dart';

Future<void> expectLightThemeContrastOf(
  WidgetTester tester,
  ThemeData theme,
  Finder finder,
) async {
  // TODO: [CA-1474] The page-wide text contrast guideline reads every key on
  // the strip, and three of them draw their text below 4.5:1 in the light
  // theme, so the light theme checks the element under test alone.
  // https://ripplearc.youtrack.cloud/issue/CA-1474
  if (theme.brightness == Brightness.dark) return;
  final text = find.descendant(
    of: finder,
    matching: find.byElementPredicate(
      (element) =>
          element.widget is RichText &&
          element.findAncestorWidgetOfExactType<Icon>() == null,
    ),
    matchRoot: true,
  );
  expect(text, findsWidgets);
  await expectLater(
    tester,
    meetsGuideline(CustomMinimumContrastGuideline(finder: text)),
  );
}

void main() {
  setUpAll(loadAppFontsAll);

  Widget makeTestableWidget({
    ThemeData? theme,
    FakeTradeStoresRepository? stores,
  }) {
    return MaterialApp(
      theme: theme ?? createTestTheme(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CalculatorPage(
        router: FakeAppRouter(),
        calculatorBlocFactory: () => calculatorBlocForTests(stores: stores),
      ),
    );
  }

  group('The pencil of a sheet table row – accessibility', () {
    testWidgets(
      'the pencil of a sheet table row is a button read as "Edit 48 inches '
      'by 96 inches" that meets the tap-target and label guidelines in both themes, '
      'and the editor it opens is titled "Edit size" (CA-1524)',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        final pencil = find.bySemanticsLabel(
          l10n.calculatorSheetTableEditSemantics(
            l10n.calculatorSheetTableSpokenSize(
              l10n.calculatorSheetTableSpokenSide(48, '48', 'inch'),
              l10n.calculatorSheetTableSpokenSide(96, '96', 'inch'),
            ),
          ),
        );
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey(theme.brightness),
              child: makeTestableWidget(theme: theme),
            ),
          );
          await tester.pump();
          BlocProvider.of<CalculatorBloc>(
              tester.element(find.byType(CoreKeyboard)),
            )
            ..add(const CalculatorDigitPressed('1'))
            ..add(const CalculatorDigitPressed('8'))
            ..add(const CalculatorDigitPressed('0'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorUnitSelected(Unit.foot));
          await tester.pump();
          await tester.tap(
            find.bySemanticsLabel(l10n.calculatorKeypadHandleHideSemantics),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          // The page-wide tap-target guideline trips on CoreUI's own 40 dp
          // close button (CA-1447), so the pencil's size is checked alone.
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            pencil,
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          final button = tester.getSize(pencil);
          expect(button.width, greaterThanOrEqualTo(48));
          expect(button.height, greaterThanOrEqualTo(48));
          final data = tester.getSemantics(pencil).getSemanticsData();
          expect(data.flagsCollection.isButton, isTrue);
          expect(data.hasAction(SemanticsAction.tap), isTrue);

          await tester.tap(pencil);
          await tester.pumpAndSettle();
          final title = find.descendant(
            of: find.byType(CoreValueEditorSheet),
            matching: find.text(l10n.calculatorSizeEditorEditTitle),
          );
          expect(title, findsOneWidget);
          await expectLightThemeContrastOf(tester, theme, title);
        }
      },
    );
  });
}
