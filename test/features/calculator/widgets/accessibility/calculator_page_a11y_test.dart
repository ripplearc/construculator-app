import 'dart:math';

import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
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

// TODO: [CA-1474] The Width, Rise and Slope function keys draw their text
// below 4.5:1 in the light theme (coreui 0.99.0 and later), and the page-wide
// text contrast guideline reads every key on the strip. Until CoreUI fixes the
// key colours, the light theme checks the text of the element under test
// alone (an icon's glyph is no text, as for the page-wide guideline); the
// dark theme still runs the
// page-wide guideline. https://ripplearc.youtrack.cloud/issue/CA-1474
Future<void> _expectLightThemeContrastOf(
  WidgetTester tester,
  ThemeData theme,
  Finder finder, {
  Finder? except,
}) async {
  if (theme.brightness == Brightness.dark) return;
  final leftOut = except?.evaluate().toSet() ?? const <Element>{};
  final text = find.descendant(
    of: finder,
    matching: find.byElementPredicate(
      (element) =>
          element.widget is RichText &&
          element.findAncestorWidgetOfExactType<Icon>() == null &&
          !_isInside(element, leftOut),
    ),
    matchRoot: true,
  );
  expect(text, findsWidgets);
  await expectLater(
    tester,
    meetsGuideline(CustomMinimumContrastGuideline(finder: text)),
  );
}

bool _isInside(Element element, Set<Element> outer) {
  var isInside = false;
  element.visitAncestorElements((ancestor) {
    isInside = outer.contains(ancestor);
    return !isInside;
  });
  return isInside;
}

double _drawnContrastOnChip(WidgetTester tester, Finder label) {
  final chip = tester.widget<Container>(
    find.ancestor(of: label, matching: find.byKey(CoreCalculatorChip.pillKey)),
  );
  final textLuminance = tester
      .widget<Text>(label)
      .style!
      .color!
      .computeLuminance();
  final chipLuminance = (chip.decoration! as BoxDecoration).color!
      .computeLuminance();
  return (max(textLuminance, chipLuminance) + 0.05) /
      (min(textLuminance, chipLuminance) + 0.05);
}

void main() {
  setUpAll(() async {
    await loadAppFontsAll();
  });

  Widget makeTestableWidget({ThemeData? theme}) {
    return MaterialApp(
      theme: theme ?? createTestTheme(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CalculatorPage(
        router: FakeAppRouter(),
        calculatorBlocFactory: calculatorBlocForTests,
      ),
    );
  }

  group('CalculatorPage – accessibility', () {
    testWidgets(
      'the "Saved to history" card\'s Undo and View meet the label and text '
      'contrast guidelines in both themes (S2b, CA-1091)',
      (tester) async {
        await setupA11yTest(tester);
        for (final theme in [createTestTheme(), createTestThemeDark()]) {
          await tester.pumpWidget(makeTestableWidget(theme: theme));
          await tester.pumpAndSettle();
          final bloc = BlocProvider.of<CalculatorBloc>(
            tester.element(find.byType(CoreKeyboard)),
          );
          bloc.add(
            CalculatorSessionBanked(
              (const Tape().typeDigit('2') as TapeChanged).tape,
            ),
          );
          await tester.pumpAndSettle();
          for (final label in [
            AppLocalizationsEn().calculatorUndoButton,
            AppLocalizationsEn().calculatorViewHistoryButton,
          ]) {
            // the display area's own close button is 40 dp (CoreUI), as the
            // close-button test above notes; the card's buttons are checked
            // for their labels and their contrast
            await expectMeetsTapTargetAndLabelGuidelines(
              tester,
              find.bySemanticsLabel(label),
              checkTapTargetSize: false,
              checkTextContrast: theme.brightness == Brightness.dark,
            );
            await _expectLightThemeContrastOf(
              tester,
              theme,
              find.bySemanticsLabel(label),
            );
          }
        }
      },
    );

    testWidgets(
      'the "Saved to history" card is read once, by its own live region, '
      'with the result it names (Section 1.7; CA-1091)',
      (tester) async {
        await setupA11yTest(tester);
        await tester.pumpWidget(makeTestableWidget());
        await tester.pumpAndSettle();
        final bloc = BlocProvider.of<CalculatorBloc>(
          tester.element(find.byType(CoreKeyboard)),
        );
        final l10n = AppLocalizationsEn();
        var finished = const Tape();
        for (final step in <TapeOutcome Function(Tape)>[
          (tape) => tape.typeDigit('2'),
          (tape) => tape.pressOperator(Operator.add),
          (tape) => tape.typeDigit('3'),
          (tape) => tape.pressEquals(),
        ]) {
          finished = (step(finished) as TapeChanged).tape;
        }
        tester.takeAnnouncements();

        bloc.add(CalculatorSessionBanked(finished));
        await tester.pumpAndSettle();

        expect(
          tester.takeAnnouncements().map(
            (announcement) => announcement.message,
          ),
          isNot(contains(l10n.calculatorToastSavedToHistory)),
          reason:
              'the card is a live region of its own; a second reading from '
              'the page would say it twice, the second time without Calc 5',
        );
        expect(
          tester.getSemantics(
            find.bySemanticsLabel(
              RegExp(
                '^${RegExp.escape(l10n.calculatorToastSavedToHistory)}.*Calc 5',
              ),
            ),
          ),
          isSemantics(isLiveRegion: true),
        );
      },
    );

    testWidgets(
      'the earlier session peeking above the tape after a swipe down reads '
      'its date, chips and result at the text contrast guideline in both '
      'themes (Section 1.6; U2, CA-1098)',
      (tester) async {
        await setupA11yTest(tester);
        for (final theme in [createTestTheme(), createTestThemeDark()]) {
          final history = FakeCalculationSessionRepository();
          addTearDown(history.dispose);
          // a fresh page per theme: the page keeps its bloc and the display
          // its stage across a theme change
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: CalculatorPage(
                router: FakeAppRouter(),
                calculatorBlocFactory: () =>
                    calculatorBlocForTests(history: history),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          final bloc = BlocProvider.of<CalculatorBloc>(
            tester.element(find.byType(CoreKeyboard)),
          );
          bloc
            ..add(const CalculatorDigitPressed('2'))
            ..add(const CalculatorOperatorPressed(Operator.add))
            ..add(const CalculatorDigitPressed('3'))
            ..add(const CalculatorEqualsPressed())
            ..add(const CalculatorDigitPressed('9'));
          if (bloc.state.history.isEmpty) {
            await tester.runAsync(
              () => bloc.stream.firstWhere((state) => state.history.isNotEmpty),
            );
          }
          bloc.add(const CalculatorToastClosed());
          // the typing dots beside "Value" never settle, so the frames are
          // pumped by hand
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          await tester.fling(
            find.byType(CoreDisplayArea),
            const Offset(0, 300),
            1000,
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);

          final section = find.byKey(
            const Key('display_area_previous_section'),
          );
          expect(section, findsOneWidget);
          expect(
            find.descendant(
              of: section,
              matching: find.text(AppLocalizationsEn().calculatorHistoryToday),
            ),
            findsOneWidget,
          );
          // The "Calc" chip label is thin 12px text: the sampler reads its
          // half-drawn edge as the text colour (2.34:1 in the dark theme), so
          // that label is checked by the colours it is drawn with.
          final calcLabel = AppLocalizationsEn().calculatorResultCalc;
          expect(
            _drawnContrastOnChip(
              tester,
              find.descendant(of: section, matching: find.text(calcLabel)),
            ),
            greaterThanOrEqualTo(4.5),
          );
          final handle = tester.ensureSemantics();
          // the text of the section alone, in each theme of the loop: over
          // the whole section the sampler reads 0.78 in the dark theme,
          // below any text it draws
          final text = find.descendant(
            of: section,
            matching: find.byElementPredicate(
              (element) =>
                  element.widget is RichText &&
                  element.findAncestorWidgetOfExactType<Icon>() == null &&
                  (element.widget as RichText).text.toPlainText() != calcLabel,
            ),
          );
          await expectLater(
            tester,
            meetsGuideline(CustomMinimumContrastGuideline(finder: text)),
          );
          handle.dispose();
        }
      },
    );

    testWidgets(
      'C at the peek puts the display back to its closed stage, where the '
      'close button is read by its label again in both themes (row 607; U2, '
      'CA-1098)',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        for (final theme in [createTestTheme(), createTestThemeDark()]) {
          final history = FakeCalculationSessionRepository();
          addTearDown(history.dispose);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: CalculatorPage(
                router: FakeAppRouter(),
                calculatorBlocFactory: () =>
                    calculatorBlocForTests(history: history),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          final bloc = BlocProvider.of<CalculatorBloc>(
            tester.element(find.byType(CoreKeyboard)),
          );
          bloc
            ..add(const CalculatorDigitPressed('2'))
            ..add(const CalculatorOperatorPressed(Operator.add))
            ..add(const CalculatorDigitPressed('3'))
            ..add(const CalculatorEqualsPressed())
            ..add(const CalculatorDigitPressed('9'));
          if (bloc.state.history.isEmpty) {
            await tester.runAsync(
              () => bloc.stream.firstWhere((state) => state.history.isNotEmpty),
            );
          }
          bloc.add(const CalculatorToastClosed());
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          await tester.fling(
            find.byType(CoreDisplayArea),
            const Offset(0, 300),
            1000,
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.bySemanticsLabel(l10n.closeButton), findsNothing);

          bloc.add(const CalculatorControlActioned(ControlAction.clearAll));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.bySemanticsLabel(l10n.closeButton),
            checkTapTargetSize: false,
            checkTextContrast: false,
          );
        }
      },
    );

    testWidgets(
      'close button meets label guidelines in both themes, and text contrast in dark',
      (tester) async {
        await setupA11yTest(tester);
        // Tap target size is disabled: CoreUI's close button is designed at
        // 40×40 (per Figma spec), below the 48dp Android / 44pt iOS minimums.
        // Tracked separately in the CoreUI design system.
        // TODO: [CA-1474] The Width and Rise function keys draw their text
        // below 4.5:1 in the light theme, so the text contrast check stays off
        // there until CoreUI fixes the key colors.
        // https://ripplearc.youtrack.cloud/issue/CA-1474
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => makeTestableWidget(theme: theme),
          find.bySemanticsLabel(AppLocalizationsEn().closeButton),
          checkTapTargetSize: false,
          checkTextContrast: false,
        );

        await tester.pumpWidget(
          makeTestableWidget(theme: createTestThemeDark()),
        );
        await tester.pumpAndSettle();
        await expectMeetsTapTargetAndLabelGuidelines(
          tester,
          find.bySemanticsLabel(AppLocalizationsEn().closeButton),
          checkTapTargetSize: false,
          checkLabeledTapTarget: false,
        );
      },
    );

    testWidgets(
      'a drag handle in "View all" is read by its localized name and meets '
      'the tap target, label and text contrast guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        final shapesHandle = find.bySemanticsLabel(
          RegExp(
            RegExp.escape(
              l10n.calculatorReorderGroupSemantics(l10n.calculatorGroupShapes),
            ),
          ),
        );
        // Each theme gets a tree of its own, keyed by its brightness: the
        // sheet is a route, and a route survives a rebuild of the same app.
        // TODO: [CA-1474] The function keys on the sheet draw their text
        // below 4.5:1 in the light theme, so there the text of the keys is
        // left out of the contrast check until CoreUI fixes their colours.
        // https://ripplearc.youtrack.cloud/issue/CA-1474
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey(theme.brightness),
              child: makeTestableWidget(theme: theme),
            ),
          );
          await tester.pump();
          await tester.tap(find.text(l10n.calculatorViewAllButton));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            shapesHandle,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          await _expectLightThemeContrastOf(
            tester,
            theme,
            find.byType(CoreFunctionKeyBottomSheet),
            except: find.byType(FunctionKeyTile),
          );
        }
      },
    );

    testWidgets(
      'the bracket key is read by its localized name and meets the label '
      'and contrast guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        final bracketKey = find.byKey(const ValueKey('calc_key_paren'));
        // Tap target size is disabled as in the close-button test: the
        // guideline reads the whole page, where CoreUI's close button is
        // 40 × 40 dp by design (CA-1446).
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(makeTestableWidget(theme: theme));
          await tester.pumpAndSettle();
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            bracketKey,
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          await _expectLightThemeContrastOf(tester, theme, bracketKey);
        }

        final semantics = tester.getSemantics(bracketKey);
        expect(semantics.label, contains(l10n.calculatorBracketKeySemantics));
        expect(semantics.hint, l10n.calculatorBracketKeyHint);
      },
    );

    testWidgets(
      'a suggestion chip and a conversion chip meet the label and contrast '
      'guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        Future<void> type(List<String> keys) async {
          for (final key in keys) {
            await tester.tap(find.byKey(ValueKey(key)));
            await tester.pump();
          }
          await tester.pump();
          await tester.pump(CoreSuggestionArea.animationDuration);
          await tester.pump();
        }

        // The themes are pumped by hand: the shared helper waits for the
        // page to settle, and a strip chip animates while it is on screen.
        // Tap target size is disabled as in the close-button test: the
        // guideline reads the whole page, where CoreUI's close button is
        // 40 × 40 dp by design (CA-1446).
        for (final theme in kA11yTestThemes) {
          // A Slope answer fills row 1 and leaves row 2 empty, so the
          // contrast guideline, which also reads the whole page, judges the
          // suggestion chips alone.
          await tester.pumpWidget(makeTestableWidget(theme: theme));
          await type(const ['calc_key_Slope', 'calc_key_seven']);
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(CoreSuggestionArea.chipTestKey(0)),
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          await _expectLightThemeContrastOf(
            tester,
            theme,
            find.byKey(CoreSuggestionArea.chipTestKey(0)),
          );

          await tester.pumpWidget(makeTestableWidget(theme: theme));
          await type(const [
            'calc_key_Length',
            'calc_key_two',
            'calc_key_two',
            'calc_key_feet',
          ]);
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(CoreSuggestionArea.conversionChipTestKey(0)),
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          await _expectLightThemeContrastOf(
            tester,
            theme,
            find.byKey(CoreSuggestionArea.conversionChipTestKey(0)),
          );
        }
      },
    );

    testWidgets(
      'a conversion chip is read with its unit in words, "264in, in inches" '
      '(CA-1073, 6 December 2026, item 1)',
      (tester) async {
        await setupA11yTest(tester);
        final handle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(makeTestableWidget());
          for (final key in const [
            'calc_key_Length',
            'calc_key_two',
            'calc_key_two',
            'calc_key_feet',
          ]) {
            await tester.tap(find.byKey(ValueKey(key)));
            await tester.pump();
          }
          await tester.pump(CoreSuggestionArea.animationDuration);

          expect(
            tester
                .getSemantics(
                  find.byKey(CoreSuggestionArea.conversionChipTestKey(0)),
                )
                .label,
            contains(
              AppLocalizationsEn().calculatorConversionSemantics(
                '264in',
                AppLocalizationsEn().calculatorUnitName(Unit.inch.name),
              ),
            ),
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'the value row reading Error under an error chip meets the contrast '
      'guideline in both themes',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(makeTestableWidget(theme: theme));
          BlocProvider.of<CalculatorBloc>(
              tester.element(find.byType(CoreDisplayArea)),
            )
            ..add(const CalculatorDigitPressed('7'))
            ..add(const CalculatorDigitPressed('8'))
            ..add(const CalculatorKeySelected('lbs'))
            ..add(const CalculatorOperatorPressed(Operator.divide))
            ..add(const CalculatorDigitPressed('1'))
            ..add(const CalculatorDigitPressed('2'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorEqualsPressed());
          await tester.pump();
          await tester.pump(CoreSuggestionArea.animationDuration);
          await tester.pump();

          // Tap target size is disabled as in the close-button test. The
          // tape is a Dimension Error rather than 5 ÷ 0 =: in the CI image
          // the guideline samples the error chip that sits before a reopened
          // divisor at 2.9:1 in the light theme (CA-1441, CoreUI), while the
          // same chip as the last one passes in both themes.
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.text(l10n.calculatorValueError),
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          await _expectLightThemeContrastOf(
            tester,
            theme,
            find.text(l10n.calculatorValueError),
          );
        }
      },
    );

    testWidgets('the label row with a reading meets the contrast guideline in both '
        'themes', (tester) async {
      await setupA11yTest(tester);
      final l10n = AppLocalizationsEn();
      for (final theme in kA11yTestThemes) {
        await tester.pumpWidget(makeTestableWidget(theme: theme));
        for (final key in const [
          'calc_key_clearAll',
          'calc_key_Pitch',
          'calc_key_eight',
          'calc_key_decimal',
          'calc_key_four',
          'calc_key_five',
        ]) {
          await tester.tap(find.byKey(ValueKey(key)));
          await tester.pump();
        }
        await tester.pump(CoreSuggestionArea.animationDuration);
        await tester.pump();

        // Tap target size is disabled as in the close-button test.
        await expectMeetsTapTargetAndLabelGuidelines(
          tester,
          find.text(
            '${l10n.calculatorKeyPitch} · ${l10n.calculatorReadingRisePerFoot}',
          ),
          checkTapTargetSize: false,
          checkTextContrast: theme.brightness == Brightness.dark,
        );
        await _expectLightThemeContrastOf(
          tester,
          theme,
          find.text(
            '${l10n.calculatorKeyPitch} · ${l10n.calculatorReadingRisePerFoot}',
          ),
        );
      }
    });

    testWidgets('the Read-as pill meets the label and contrast guidelines '
        'in both themes, and say what a tap does', (tester) async {
      await setupA11yTest(tester);
      final l10n = AppLocalizationsEn();
      Future<void> type(List<String> keys) async {
        for (final key in keys) {
          await tester.tap(find.byKey(ValueKey(key)));
          await tester.pump();
        }
        await tester.pump(CoreSuggestionArea.animationDuration);
        await tester.pump();
      }

      final pill = find.byKey(CoreDisplayArea.dependentKeyTestKey(0));
      // Tap target size is disabled as in the close-button test.
      for (final theme in kA11yTestThemes) {
        // The page keeps its bloc across the theme pumps, so each round
        // starts from an empty tape.
        await tester.pumpWidget(makeTestableWidget(theme: theme));
        await type(const [
          'calc_key_clearAll',
          'calc_key_Pitch',
          'calc_key_eight',
          'calc_key_decimal',
          'calc_key_four',
          'calc_key_five',
        ]);
        await expectMeetsTapTargetAndLabelGuidelines(
          tester,
          pill,
          checkTapTargetSize: false,
          checkTextContrast: theme.brightness == Brightness.dark,
        );
        await _expectLightThemeContrastOf(tester, theme, pill);
        expect(tester.getSemantics(pill).hint, l10n.calculatorPillReadAsHint);
      }
    });

    testWidgets('the Sheet size pill under an accepted count meets the label '
        'and contrast guidelines in both themes, and says what a tap '
        'does', (tester) async {
      await setupA11yTest(tester);
      final l10n = AppLocalizationsEn();
      Future<void> type(List<String> keys) async {
        for (final key in keys) {
          await tester.tap(find.byKey(ValueKey(key)));
          await tester.pump();
        }
        await tester.pump();
        await tester.pump(CoreSuggestionArea.animationDuration);
        await tester.pump();
      }

      final pill = find.byKey(CoreDisplayArea.dependentKeyTestKey(0));
      // Tap target size is disabled as in the close-button test.
      for (final theme in kA11yTestThemes) {
        // The page keeps its bloc across the theme pumps, so each round
        // starts from an empty tape.
        await tester.pumpWidget(makeTestableWidget(theme: theme));
        await type(const [
          'calc_key_clearAll',
          'calc_key_one',
          'calc_key_eight',
          'calc_key_zero',
          'calc_key_feet',
          'calc_key_feet',
        ]);
        await tester.tap(find.byKey(CoreSuggestionArea.chipTestKey(0)));
        await tester.pump();
        // A tapped chip keeps its highlight for a second.
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();

        await expectMeetsTapTargetAndLabelGuidelines(
          tester,
          pill,
          checkTapTargetSize: false,
          checkTextContrast: theme.brightness == Brightness.dark,
        );
        await _expectLightThemeContrastOf(tester, theme, pill);
        expect(
          tester.getSemantics(pill).label,
          contains(l10n.calculatorPillSheetSize),
        );
        expect(tester.getSemantics(pill).hint, l10n.calculatorPillEditSizeHint);
      }
    });

    testWidgets('a strip note meets the contrast guideline in both themes', (
      tester,
    ) async {
      await setupA11yTest(tester);
      final l10n = AppLocalizationsEn();
      for (final theme in kA11yTestThemes) {
        await tester.pumpWidget(makeTestableWidget(theme: theme));
        for (final key in const [
          'calc_key_clearAll',
          'calc_key_Pitch',
          'calc_key_nine',
          'calc_key_five',
        ]) {
          await tester.tap(find.byKey(ValueKey(key)));
          await tester.pump();
        }
        await tester.pump(CoreSuggestionArea.animationDuration);
        await tester.pump();

        // Tap target size is disabled as in the close-button test.
        await expectMeetsTapTargetAndLabelGuidelines(
          tester,
          find.text(l10n.calculatorNotePitchUnderRightAngle),
          checkTapTargetSize: false,
          checkTextContrast: theme.brightness == Brightness.dark,
        );
        await _expectLightThemeContrastOf(
          tester,
          theme,
          find.text(l10n.calculatorNotePitchUnderRightAngle),
        );
      }
    });

    testWidgets(
      'the value row is a live region, so a screen reader announces the '
      'value as it changes (CA-1043)',
      (tester) async {
        await tester.pumpWidget(makeTestableWidget());

        await tester.tap(find.byKey(const ValueKey('calc_key_Length')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('calc_key_two')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('calc_key_four')));
        await tester.pump();

        // The chip reads "Length 24"; only the value row's node is "24".
        final valueRow = find.semantics.byLabel('24').evaluate().single;
        expect(valueRow.flagsCollection.isLiveRegion, isTrue);
      },
    );

    testWidgets(
      'a chip on the tape is read by the name of its key and its value, and '
      'a bracket chip in words that tell an open bracket from a closed one, '
      'led by the operator before it',
      (tester) async {
        final l10n = AppLocalizationsEn();
        await tester.pumpWidget(makeTestableWidget());

        await tester.tap(find.byKey(const ValueKey('calc_key_Length')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('calc_key_two')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('calc_key_feet')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('calc_key_add')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('calc_key_paren')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('calc_key_three')));
        await tester.pump();

        Finder chip(CoreCalculatorChipType type) => find.byWidgetPredicate(
          (widget) => widget is CoreCalculatorChip && widget.type == type,
        );
        final length = tester.getSemantics(
          chip(CoreCalculatorChipType.editable),
        );
        expect(length.label, contains(l10n.calculatorKeyLength));
        expect(length.label, contains('2ft'));
        expect(
          tester.getSemantics(chip(CoreCalculatorChipType.bracketOpen)).label,
          '+${l10n.calculatorBracketOpenSemantics('3')}',
        );

        await tester.tap(find.byKey(const ValueKey('calc_key_paren')));
        await tester.pump();

        expect(
          tester.getSemantics(chip(CoreCalculatorChipType.bracketClosed)).label,
          '+${l10n.calculatorBracketClosedSemantics('3')}',
        );
      },
    );

    testWidgets(
      'the close button of the editing guard\'s toast is labelled and meets '
      'the tap target guideline, and the toast\'s text the contrast '
      'guideline, in both themes',
      (tester) async {
        await setupA11yTest(tester);
        // Each theme gets a tree of its own, keyed by its brightness, so the
        // bloc and its Alert start afresh with it.
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey(theme.brightness),
              child: makeTestableWidget(theme: theme),
            ),
          );
          await tester.pump();
          for (final key in const [
            'calc_key_Length',
            'calc_key_one',
            'calc_key_eight',
            'calc_key_Width',
          ]) {
            await tester.tap(find.byKey(ValueKey(key)));
            await tester.pump();
          }
          await tester.pump(const Duration(seconds: 1));

          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(const Key('toast_close_button')),
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          // The CI image samples the Alert's 12 px body text at its
          // anti-aliased edge (1.24:1), though the body is drawn in the
          // title's textDark on alertRed; the title stands for both.
          await _expectLightThemeContrastOf(
            tester,
            theme,
            find.descendant(
              of: find.byKey(const ValueKey('calculator_alert')),
              matching: find.text(
                AppLocalizationsEn().calculatorToastFinishValueTitle,
              ),
            ),
          );
        }
      },
    );

    testWidgets(
      'the "Length must be more than zero" Alert of a Materials key meets '
      'the label and contrast guidelines in both themes, and its close '
      'button is labelled (CA-1582)',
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
          await tester.pump();
          for (final key in const ['calc_key_zero', 'calc_key_feet']) {
            await tester.tap(find.byKey(ValueKey(key)));
            await tester.pump();
          }
          BlocProvider.of<CalculatorBloc>(
            tester.element(find.byType(CoreKeyboard)),
          ).add(const CalculatorGroupSelected(2));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('calc_key_Footng')));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(
            find.text(l10n.calculatorToastLengthMoreThanZeroTitle),
            findsOneWidget,
          );

          for (final finder in [
            find.text(l10n.calculatorToastLengthMoreThanZeroTitle),
            find.text(l10n.calculatorToastLengthMoreThanZeroBody),
            find.byKey(const Key('toast_close_button')),
          ]) {
            await expectMeetsTapTargetAndLabelGuidelines(
              tester,
              finder,
              checkTapTargetSize: false,
              checkTextContrast: theme.brightness == Brightness.dark,
            );
          }
          // The light theme reads the title alone, as for the editing
          // guard's toast. The guideline samples the blurred
          // edges of the 12px body and reads 1.79:1 in the x86 CI image,
          // while the body is drawn in textDark (#1D2939) on alertRed
          // (#FEE4E2), about 12.6:1; the drawn colour is pinned instead.
          expect(theme.extension<AppColorsExtension>(), isNotNull);
          if (theme.extension<AppColorsExtension>() case final colors?) {
            final body = tester.widget<Text>(
              find.text(l10n.calculatorToastLengthMoreThanZeroBody),
            );
            expect(body.style, isA<TextStyle>());
            if (body.style case final style?) {
              expect(style.color, colors.textDark);
            }
          }
          await _expectLightThemeContrastOf(
            tester,
            theme,
            find.text(l10n.calculatorToastLengthMoreThanZeroTitle),
          );
        }
      },
    );

    testWidgets(
      'the close button of the red Alert "Not saved to history" is labelled '
      'and meets the tap target and contrast guidelines in both themes '
      '(CA-1555)',
      (tester) async {
        await setupA11yTest(tester);
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey(theme.brightness),
              child: makeTestableWidget(theme: theme),
            ),
          );
          await tester.pump();
          final bloc = BlocProvider.of<CalculatorBloc>(
            tester.element(find.byType(CoreKeyboard)),
          );
          bloc.add(
            const CalculatorSessionNotBanked(
              Tape(
                chips: [
                  ResultChip(
                    key: Tape.calcKey,
                    value: Area(
                      60.0 *
                          Area.squareInchesPerSquareFoot *
                          Area.squareTicksPerSquareInch,
                    ),
                  ),
                ],
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          final l10n = AppLocalizationsEn();
          final name = '${l10n.calculatorResultCalc} 60ft²';
          final title = find.text(l10n.calculatorToastNotSavedToHistoryTitle);
          final body = find.text(
            l10n.calculatorToastNotSavedToHistoryBody(name),
          );
          // Tap target size is disabled as in the close-button test: the
          // Alert's close button is CoreUI's 40×40 button (CA-1447).
          for (final finder in [
            title,
            body,
            find.byKey(const Key('toast_close_button')),
          ]) {
            await expectMeetsTapTargetAndLabelGuidelines(
              tester,
              finder,
              checkTapTargetSize: false,
              checkTextContrast: theme.brightness == Brightness.dark,
            );
          }
          await _expectLightThemeContrastOf(tester, theme, title);
        }
      },
    );

    testWidgets(
      'the Close action of the "Editing this group" receipt is labelled and '
      'meets the tap target and contrast guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey(theme.brightness),
              child: makeTestableWidget(theme: theme),
            ),
          );
          await tester.pump();
          for (final key in const [
            'calc_key_two',
            'calc_key_add',
            'calc_key_paren',
            'calc_key_three',
            'calc_key_paren',
          ]) {
            await tester.tap(find.byKey(ValueKey(key)));
            await tester.pump();
          }
          await tester.tap(find.byKey(const ValueKey('calc_chip_1')));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          // Tap target size is disabled as in the close-button test: the
          // receipt's action is CoreUI's 40×40 button (CA-1447).
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(const Key('toast_action_button')),
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          await _expectLightThemeContrastOf(
            tester,
            theme,
            find.byKey(const Key('toast_action_button')),
          );
        }
      },
    );

    testWidgets(
      'a closed bracket chip says that a tap edits it, and the open one that '
      'a tap closes it',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        await tester.pumpWidget(makeTestableWidget());

        for (final key in const [
          'calc_key_two',
          'calc_key_add',
          'calc_key_paren',
          'calc_key_three',
          'calc_key_paren',
        ]) {
          await tester.tap(find.byKey(ValueKey(key)));
          await tester.pump();
        }
        final bracket = find.byKey(const ValueKey('calc_chip_1'));
        expect(
          tester.getSemantics(bracket).hintOverrides!.onTapHint,
          l10n.calculatorChipTapToEdit,
        );

        await tester.tap(bracket);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        expect(
          tester.getSemantics(bracket).hintOverrides!.onTapHint,
          l10n.calculatorChipTapToClose,
        );
      },
    );

    testWidgets(
      'a finished chip says that a tap edits it, the chip being typed that '
      'a tap finishes the edit, and a result chip says nothing',
      (tester) async {
        final l10n = AppLocalizationsEn();
        await tester.pumpWidget(makeTestableWidget());

        for (final key in const [
          'calc_key_two',
          'calc_key_feet',
          'calc_key_multiply',
          'calc_key_three',
          'calc_key_feet',
        ]) {
          await tester.tap(find.byKey(ValueKey(key)));
          await tester.pump();
        }
        final typed = tester.getSemantics(
          find.byKey(const ValueKey('calc_chip_1')),
        );
        expect(typed.hintOverrides!.onTapHint, l10n.calculatorChipTapToFinish);

        await tester.tap(find.byKey(CoreResultButton.testKey));
        await tester.pump();

        final input = tester.getSemantics(
          find.byKey(const ValueKey('calc_chip_0')),
        );
        expect(input.hintOverrides!.onTapHint, l10n.calculatorChipTapToEdit);
        final result = tester.getSemantics(
          find.byKey(const ValueKey('calc_chip_2')),
        );
        expect(result.hintOverrides, isNull);
      },
    );

    testWidgets(
      'the System of units pill meets the label and contrast guidelines in '
      'both themes, and says what a tap does',
      (tester) async {
        await setupA11yTest(tester);
        // Tap target size is disabled as in the close-button test: the
        // guideline reads the whole page, where CoreUI's close button is
        // 40 × 40 dp by design (tracked in CoreUI).
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(makeTestableWidget(theme: theme));
          await tester.pumpAndSettle();
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(CalculatorPage.unitsPillKey),
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          await _expectLightThemeContrastOf(
            tester,
            theme,
            find.byKey(CalculatorPage.unitsPillKey),
          );
        }
        // The pill's own target is measured here.
        final pill = tester.getSize(find.byKey(CalculatorPage.unitsPillKey));
        expect(pill.height, greaterThanOrEqualTo(48));
        expect(pill.width, greaterThanOrEqualTo(48));
        expect(
          tester.getSemantics(find.byKey(CalculatorPage.unitsPillKey)).hint,
          AppLocalizationsEn().calculatorUnitsSwitchToMetric,
        );
      },
    );

    testWidgets(
      'a setting sheet\'s options and Update meet the tap target and label '
      'guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        for (final theme in kA11yTestThemes) {
          await tester.pumpWidget(makeTestableWidget(theme: theme));
          BlocProvider.of<CalculatorBloc>(
            tester.element(find.byType(CoreKeyboard)),
          ).add(
            const CalculatorSettingSheetOpened(
              CalculatorSetting.fractionResolution,
            ),
          );
          await tester.pump();
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          // Tap target size is disabled as in the close-button test (the
          // guideline reads the whole page, where CoreUI's close button sits
          // below 48dp), so Update and an option row are measured below.
          // Text contrast is not checked over the open sheet: the guideline
          // samples the sheet's text at the page behind it (a 1.05 ratio),
          // the sampling CA-1377 takes up; CorePreferenceOptionSheet's own
          // a11y tests in CoreUI cover its contrast.
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(CalculatorPage.settingUpdateKey),
            checkTapTargetSize: false,
            checkTextContrast: false,
          );
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(CalculatorPage.settingOptionKey('half')),
            checkTapTargetSize: false,
            checkTextContrast: false,
          );
          expect(
            tester.getSize(find.byKey(CalculatorPage.settingUpdateKey)).height,
            greaterThanOrEqualTo(48),
          );
          expect(
            tester
                .getSize(find.byKey(CalculatorPage.settingOptionKey('half')))
                .height,
            greaterThanOrEqualTo(48),
          );

          await tester.tap(
            find.bySemanticsLabel(AppLocalizationsEn().calculatorSettingBack),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        }
      },
    );

    testWidgets('an abbreviated key is read by its full name', (tester) async {
      final l10n = AppLocalizationsEn();
      await tester.pumpWidget(makeTestableWidget());

      final diag = tester.getSemantics(
        find.byKey(const ValueKey('calc_key_Diag')),
      );

      expect(diag.label, equals(l10n.calculatorKeyDiagFullName));
      expect(diag.hint, isEmpty);
    });

    testWidgets(
      'the detail panel under the folded keypad: its Expand button is read '
      'by its localized name, a tile reads its name and value, and both '
      'meet the label and contrast guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        final expand = find.bySemanticsLabel(l10n.calculatorDetailExpandButton);
        // Each theme gets a tree of its own, keyed by its brightness, so the
        // second theme starts from an empty tape and an unfolded keypad.
        // Tap target size is disabled as in the close-button test: the
        // guideline reads the whole page, where CoreUI's close button is
        // 40 × 40 dp by design (CA-1446).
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
            ..add(const CalculatorKeySelected('Length'))
            ..add(const CalculatorDigitPressed('2'))
            ..add(const CalculatorDigitPressed('0'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorKeySelected('Height'))
            ..add(const CalculatorDigitPressed('9'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorEqualsPressed());
          await tester.pump();
          await tester.tap(
            find.bySemanticsLabel(l10n.calculatorKeypadHandleHideSemantics),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            expand,
            checkTapTargetSize: false,
          );
          expect(
            find.bySemanticsLabel('${l10n.calculatorAnswerDiagonal}: 21.93ft'),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel('${l10n.calculatorAnswerPerimeter}: 58ft'),
            findsOneWidget,
          );
        }
      },
    );

    testWidgets(
      'the keypad handle is read by what a tap on it will do, "Hide keypad" '
      'while the keys are up and "Show keypad" while they are folded, and '
      'each name meets the label guidelines in both themes '
      '(Section 1.4, decision tree row 412; CA-1535)',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        final hideKeypad = find.bySemanticsLabel(
          l10n.calculatorKeypadHandleHideSemantics,
        );
        final showKeypad = find.bySemanticsLabel(
          l10n.calculatorKeypadHandleShowSemantics,
        );
        Widget pageIn(ThemeData theme) => KeyedSubtree(
          key: ValueKey(theme.brightness),
          child: makeTestableWidget(theme: theme),
        );
        Future<void> acceptArea(WidgetTester tester) async {
          BlocProvider.of<CalculatorBloc>(
              tester.element(find.byType(CoreKeyboard)),
            )
            ..add(const CalculatorKeySelected('Length'))
            ..add(const CalculatorDigitPressed('2'))
            ..add(const CalculatorDigitPressed('0'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorKeySelected('Height'))
            ..add(const CalculatorDigitPressed('9'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorEqualsPressed());
          await tester.pump();
          expect(showKeypad, findsNothing);
        }

        // Tap target size is disabled as in the close-button test: the
        // guideline reads the whole page, where CoreUI's close button and
        // keypad handle sit below 48dp (the handle's 48dp height is CA-1361).
        // Text contrast is off too: after the area, Width, Rise and Slope are
        // disabled keys, which WCAG 1.4.3 does not hold to a contrast ratio,
        // and CoreUI draws them at 2.4 to 3.1:1 in the light theme.
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          pageIn,
          hideKeypad,
          checkTapTargetSize: false,
          checkTextContrast: false,
          setupAfterPump: acceptArea,
        );
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          pageIn,
          showKeypad,
          checkTapTargetSize: false,
          checkTextContrast: false,
          setupAfterPump: (tester) async {
            await acceptArea(tester);
            await tester.tap(hideKeypad);
            await tester.pump();
            await tester.pump(const Duration(seconds: 1));
            expect(hideKeypad, findsNothing);
          },
        );
      },
    );

    testWidgets(
      'the sheet table under the folded keypad: each trash button is read '
      'as "Delete" and its size, is at least 48 x 48, and the table meets '
      'the label and contrast guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        final deleteFirst = find.bySemanticsLabel(
          l10n.calculatorSheetTableDeleteSemantics('48in x 96in'),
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

          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            deleteFirst,
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          final delete = tester.getSemantics(deleteFirst).getSemanticsData();
          expect(delete.flagsCollection.isButton, isTrue);
          expect(delete.hasAction(SemanticsAction.tap), isTrue);
          final button = tester.getSize(
            find.byKey(
              CoreGeometryArea.deleteRowKey(
                'sheet-quantities',
                'sheet_48x96in',
              ),
            ),
          );
          expect(button.width, greaterThanOrEqualTo(48));
          expect(button.height, greaterThanOrEqualTo(48));
          for (final text in [
            l10n.calculatorSheetTableTitle('180ft²'),
            l10n.calculatorSheetTableCountColumn,
            '48in x 96in',
            '5.63',
          ]) {
            await _expectLightThemeContrastOf(
              tester,
              theme,
              find.descendant(
                of: find.byKey(const Key('calculator_detail_panel')),
                matching: find.text(text),
              ),
            );
          }
        }
      },
    );

    testWidgets(
      '"+ Add size" in the sheet table is a button read as "Add size", and '
      'the table meets the label guideline in both themes',
      (tester) async {
        await setupA11yTest(tester);
        final l10n = AppLocalizationsEn();
        final addSize = find.bySemanticsLabel(
          l10n.calculatorSheetTableAddButton,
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

          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            addSize,
            checkTapTargetSize: false,
            checkTextContrast: theme.brightness == Brightness.dark,
          );
          final data = tester.getSemantics(addSize).getSemanticsData();
          // the tap target guideline reads the whole page, so the button is
          // measured on its own
          expect(data.rect.height, greaterThanOrEqualTo(48));
          expect(data.flagsCollection.isButton, isTrue);
          expect(data.hasAction(SemanticsAction.tap), isTrue);
          await _expectLightThemeContrastOf(
            tester,
            theme,
            find.descendant(
              of: find.byKey(const Key('calculator_detail_panel')),
              matching: find.text(l10n.calculatorSheetTableAddButton),
            ),
          );
        }
      },
    );
  });
}
