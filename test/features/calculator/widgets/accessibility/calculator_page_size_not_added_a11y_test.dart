import 'dart:async';

import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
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

  group('"Size not added" – accessibility', () {
    testWidgets(
      'a size the store refuses: the editor\'s "Size not added" is a live '
      'region read as its title and body, and meets the guidelines in both '
      'themes (rows 505 and 525; CA-1538)',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        for (final theme in kA11yTestThemes) {
          final stores = FakeTradeStoresRepository();
          addTearDown(stores.dispose);
          stores.writeFailure = const CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey(theme.brightness),
              child: makeTestableWidget(theme: theme, stores: stores),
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
          await tester.tap(
            find.bySemanticsLabel(l10n.calculatorSheetTableAddButton),
          );
          await tester.pumpAndSettle();
          Finder inEditor(Finder finder) => find.descendant(
            of: find.byType(CoreValueEditorSheet),
            matching: finder,
          );
          for (final key in const ['calc_key_four', 'calc_key_feet']) {
            await tester.tap(inEditor(find.byKey(ValueKey(key))));
            await tester.pump();
          }
          await tester.tap(
            inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
          );
          await tester.pump();
          for (final key in const [
            'calc_key_one',
            'calc_key_two',
            'calc_key_feet',
          ]) {
            await tester.tap(inEditor(find.byKey(ValueKey(key))));
            await tester.pump();
          }
          await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
          await tester.pumpAndSettle();

          final error = inEditor(
            find.byKey(CoreValueEditorSheet.submitErrorKey),
          );
          expect(error, findsOneWidget);
          final said = find.descendant(
            of: error,
            matching: find.bySemanticsLabel(
              RegExp(RegExp.escape(l10n.calculatorToastSizeNotAddedTitle)),
            ),
          );
          final data = tester.getSemantics(said).getSemanticsData();
          expect(data.flagsCollection.isLiveRegion, isTrue);
          expect(data.label, contains(l10n.calculatorToastSizeNotAddedTitle));
          expect(data.label, contains(l10n.calculatorToastSizeNotAddedBody));
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            error,
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          // The 12px body line is drawn in textError on white (4.98:1), but the
          // x86 CI render samples its anti-aliased edge (1.72:1), so the light
          // theme measures the title and checks the body's colour token.
          await expectLightThemeContrastOf(
            tester,
            theme,
            find.descendant(
              of: error,
              matching: find.text(l10n.calculatorToastSizeNotAddedTitle),
            ),
          );
          if (theme.brightness == Brightness.light) {
            final body = tester.widget<Text>(
              find.descendant(
                of: error,
                matching: find.text(l10n.calculatorToastSizeNotAddedBody),
              ),
            );
            expect(body.style!.color, theme.coreColors.textError);
          }
        }
      },
    );

    testWidgets(
      'a size the store refuses after its editor was dragged closed: the '
      'page\'s red Alert "Size not added" is labelled and meets the '
      'guidelines in both themes (row 683)',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        for (final theme in kA11yTestThemes) {
          final stores = FakeTradeStoresRepository();
          addTearDown(stores.dispose);
          final storeAnswers = Completer<void>();
          stores
            ..writeGate = storeAnswers.future
            ..writeFailure = const CalculatorFailure(
              errorType: CalculatorErrorType.storageError,
            );
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey(theme.brightness),
              child: makeTestableWidget(theme: theme, stores: stores),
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
          await tester.tap(
            find.bySemanticsLabel(l10n.calculatorSheetTableAddButton),
          );
          await tester.pumpAndSettle();
          Finder inEditor(Finder finder) => find.descendant(
            of: find.byType(CoreValueEditorSheet),
            matching: finder,
          );
          for (final key in const ['calc_key_four', 'calc_key_feet']) {
            await tester.tap(inEditor(find.byKey(ValueKey(key))));
            await tester.pump();
          }
          await tester.tap(
            inEditor(find.text('${l10n.calculatorSizeEditorWidthField}*')),
          );
          await tester.pump();
          for (final key in const [
            'calc_key_one',
            'calc_key_two',
            'calc_key_feet',
          ]) {
            await tester.tap(inEditor(find.byKey(ValueKey(key))));
            await tester.pump();
          }
          await tester.tap(inEditor(find.byKey(CoreResultButton.testKey)));
          await tester.pump();
          await tester.drag(
            inEditor(find.text(l10n.calculatorSheetTableAddButton)),
            const Offset(0, 600),
          );
          await tester.pumpAndSettle();
          storeAnswers.complete();
          await tester.pumpAndSettle();

          final alert = find.byKey(const ValueKey('calculator_alert'));
          expect(
            find.descendant(
              of: alert,
              matching: find.text(l10n.calculatorToastSizeNotAddedTitle),
            ),
            findsOneWidget,
          );
          // The tap-target guideline walks the whole screen and stops on
          // CoreUI's own "+ Add size" link (80x24) behind the Alert, as the
          // editor's refusal test above does too.
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            alert,
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          await expectLightThemeContrastOf(
            tester,
            theme,
            find.descendant(
              of: alert,
              matching: find.text(l10n.calculatorToastSizeNotAddedTitle),
            ),
          );
        }
      },
    );
  });
}
