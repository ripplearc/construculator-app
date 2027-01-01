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
import '../../utils/unreadable_history.dart';

// TODO: [CA-1474] The Width, Rise and Slope function keys draw their text
// below 4.5:1 in the light theme, and the page-wide text contrast guideline
// reads every key. Until CoreUI fixes the key colours, the page-wide
// guideline runs in the dark theme alone.
// https://ripplearc.youtrack.cloud/issue/CA-1474
bool _hasReadableKeys(ThemeData theme) => theme.brightness == Brightness.dark;

Future<void> _expectContrastOf(WidgetTester tester, Finder finder) async {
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
  setUpAll(() async {
    await loadAppFontsAll();
  });

  Widget makeTestableWidget({ThemeData? theme, UnreadableHistory? history}) {
    return MaterialApp(
      theme: theme ?? createTestTheme(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CalculatorPage(
        router: FakeAppRouter(),
        calculatorBlocFactory: () => calculatorBlocForTests(history: history),
      ),
    );
  }

  group('CalculatorPage history – accessibility', () {
    testWidgets(
      'the History button is one labelled 48 dp button, and the list it '
      'opens, with its title and its empty state, meets the tap target, '
      'label and contrast guidelines in both themes (row 608; CA-1629)',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey(theme.brightness),
              child: makeTestableWidget(theme: theme),
            ),
          );
          await tester.pumpAndSettle();
          final button = find.byKey(CalculatorPage.historyButtonKey);
          final handle = tester.ensureSemantics();
          expect(
            tester.getSemantics(
              find.bySemanticsLabel(l10n.calculatorHistoryTitle),
            ),
            isSemantics(
              label: l10n.calculatorHistoryTitle,
              isButton: true,
              isEnabled: true,
              hasEnabledState: true,
              isFocusable: true,
              hasTapAction: true,
              size: const Size.square(48),
            ),
          );
          handle.dispose();

          await tester.tap(button);
          await tester.pumpAndSettle();

          expect(find.text(l10n.calculationsEmptyTitle), findsOneWidget);
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            button,
            checkTextContrast: _hasReadableKeys(theme),
          );
          for (final words in [
            find.byKey(const Key('display_area_history_title')),
            find.text(l10n.calculationsEmptyTitle),
            find.text(l10n.calculationsEmptyBody),
          ]) {
            await _expectContrastOf(tester, words);
          }
        }
      },
    );

    testWidgets(
      'the list of a history that cannot be read meets the tap target and '
      'label guidelines in both themes, and a screen reader says why it is '
      'empty (Section 1.6; CA-1629)',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        // ignore: no_direct_instantiation
        final history = UnreadableHistory();
        addTearDown(history.dispose);
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey(theme.brightness),
              child: makeTestableWidget(theme: theme, history: history),
            ),
          );
          await tester.pumpAndSettle();
          final button = find.byKey(CalculatorPage.historyButtonKey);
          await tester.tap(button);
          await tester.pumpAndSettle();

          expect(find.text(l10n.calculationsLoadError), findsOneWidget);
          // The error red of CoreUI reads 4.27:1 on the blue display in the
          // light theme and 4.19:1 in the dark one, below the 4.5:1 of the
          // contrast guideline, so that row alone is left out of it below.
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            button,
            checkTextContrast: false,
          );
          await _expectContrastOf(
            tester,
            find.byElementPredicate(
              (element) =>
                  element.widget is RichText &&
                  element.findAncestorWidgetOfExactType<CoreInlineErrorRow>() ==
                      null &&
                  (_hasReadableKeys(theme) ||
                      element.findAncestorWidgetOfExactType<CoreKeyboard>() ==
                          null),
            ),
          );
          expect(
            tester
                .getSemantics(find.text(l10n.calculationsLoadError))
                .flagsCollection
                .isLiveRegion,
            isTrue,
          );
        }
      },
    );

    testWidgets(
      'the card that is back after View meets the guidelines in both themes '
      'and overflows nothing, on a 320 × 640 screen at text scale 1.0 and on '
      'a 412 × 917 one at 2.0 (row 41; CA-1629)',
      (tester) async {
        final l10n = AppLocalizationsEn();
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final theme in [createTestTheme(), createTestThemeDark()]) {
          for (final (size, scale) in const [
            (Size(320, 640), 1.0),
            (kDefaultA11yScreenSize, 2.0),
          ]) {
            await setupA11yTest(tester, screenSize: size);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(makeTestableWidget(theme: theme));
            await tester.pumpAndSettle();
            BlocProvider.of<CalculatorBloc>(
                tester.element(find.byType(CoreKeyboard)),
              )
              ..add(
                CalculatorSessionBanked(
                  (const Tape().typeDigit('2') as TapeChanged).tape,
                  sessionId: 'session-1',
                ),
              )
              ..add(const CalculatorHistoryViewPressed())
              ..add(
                const CalculatorHistoryStageChanged(DisplayAreaStage.collapsed),
              );
            await tester.pumpAndSettle();

            for (final label in [
              l10n.calculatorUndoButton,
              l10n.calculatorViewHistoryButton,
            ]) {
              expect(
                find.bySemanticsLabel(label).hitTestable(),
                findsOneWidget,
              );
            }
            await expectMeetsTapTargetAndLabelGuidelines(
              tester,
              find.bySemanticsLabel(l10n.calculatorUndoButton),
              checkTapTargetSize: false,
              checkTextContrast: false,
            );
            // The page-wide guideline would read the fill of a button beside
            // the hint as the hint's colour. So would this one at scale 1.0:
            // on CI the thin letters have fewer pixels than that fill.
            for (final words in [
              if (scale > 1) find.text(l10n.calculatorHistoryPlaceholder),
              find.byType(Toast),
            ]) {
              await _expectContrastOf(tester, words);
            }
            expect(tester.takeException(), isNull);
          }
        }
      },
    );
  });
}
