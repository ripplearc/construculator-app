import 'dart:ui' show Tristate;

import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../utils/calculator_page_history_driver.dart';
import '../utils/unreadable_history.dart';

void main() {
  setUpAll(loadAppFontsAll);

  // An error toast's timer would outlive the test.
  setUp(CoreToast.disableTimers);

  tearDown(() {
    CoreToast.cleanup();
    CoreToast.enableTimers();
  });

  List<Object?> screenReaderFocusMoves(WidgetTester tester) {
    final moves = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
      SystemChannels.accessibility,
      (message) async {
        if (message case {'type': 'focus', 'nodeId': final node}) {
          moves.add(node);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
        SystemChannels.accessibility,
        null,
      ),
    );
    return moves;
  }

  SemanticsFinder stopOffering(String action) => find.semantics.byPredicate(
    (node) => switch (node.getSemanticsData()) {
      SemanticsData(customSemanticsActionIds: final ids?) => ids.any(
        (id) =>
            CustomSemanticsAction.getAction(id) ==
            CustomSemanticsAction(label: action),
      ),
      _ => false,
    },
  );

  group('what closes and brings back over the open history (CA-1629)', () {
    final card = find.textContaining(
      AppLocalizationsEn().calculatorToastSavedToHistory,
      findRichText: true,
    );

    Future<CalculatorBloc> openedByView(
      WidgetTester tester,
      FakeCalculationSessionRepository history,
    ) async {
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      await type(tester, const [
        'calc_key_two',
        'calc_key_add',
        'calc_key_three',
      ]);
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await press(tester, 'calc_key_nine');
      await historyArrives(tester, bloc);
      await settle(tester);
      expect(card, findsOneWidget);
      await tester.tap(
        find.text(
          l10nOf(tester).calculatorViewHistoryButton,
          findRichText: true,
        ),
      );
      await settle(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
      expect(card, findsNothing);
      return bloc;
    }

    testWidgets('the "Saved to history" card is back once the history is '
        'closed; its Undo brings the tape back and moves a screen reader '
        'to the big number (row 319)', (tester) async {
      final handle = tester.ensureSemantics();
      final focusMoves = screenReaderFocusMoves(tester);
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      final bloc = await openedByView(tester, history);
      focusMoves.clear();

      await swipeUp(tester);
      await swipeUp(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(card, findsOneWidget);
      focusMoves.clear();

      await tester.tap(
        find.text(l10nOf(tester).calculatorUndoButton, findRichText: true),
      );
      await settle(tester);

      expect(bloc.state.valueText, '5');
      expect(card, findsNothing);
      expect(history.sessions, isEmpty);
      expect(focusMoves, [
        tester.getSemantics(find.byKey(const Key('display_area_value'))).id,
      ]);
      handle.dispose();
    });

    testWidgets('the list View opened takes the focus to its title, and to '
        'the History button once it is closed; a list a swipe opens after '
        'that moves no focus (row 608)', (tester) async {
      final handle = tester.ensureSemantics();
      final focusMoves = screenReaderFocusMoves(tester);
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      final bloc = await openedByView(tester, history);
      final title = tester.getSemantics(find.byKey(historyTitleKey));
      expect(title, isSemantics(isHeader: true, isFocused: true));
      expect(focusMoves, [title.id]);

      focusMoves.clear();
      await swipeUp(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      final button = tester.getSemantics(
        find.bySemanticsLabel(l10nOf(tester).calculatorHistoryTitle),
      );
      expect(button, isSemantics(isButton: true, isFocused: true));
      expect(focusMoves, [button.id]);

      focusMoves.clear();
      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
      await swipeUp(tester);
      expect(focusMoves, isEmpty);
      handle.dispose();
    });

    testWidgets('Undo on a card that came over the list the History button '
        'opened moves a screen reader to the big number, not back to the '
        'button', (tester) async {
      final handle = tester.ensureSemantics();
      final focusMoves = screenReaderFocusMoves(tester);
      await pumpPage(tester);
      final bloc = blocOf(tester);
      await tester.tap(find.byKey(CalculatorPage.historyButtonKey));
      await settle(tester);
      final five = (const Tape().typeDigit('5') as TapeChanged).tape;
      bloc.add(CalculatorSessionBanked(five, sessionId: 'session-1'));
      await settle(tester);
      focusMoves.clear();

      await tester.tap(
        find.text(l10nOf(tester).calculatorUndoButton, findRichText: true),
      );
      await settle(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(focusMoves, [
        tester.getSemantics(find.byKey(const Key('display_area_value'))).id,
      ]);
      handle.dispose();
    });

    testWidgets('the system Back closes the history, keeps the typed '
        'number and shows the card again; only the next Back leaves', (
      tester,
    ) async {
      final left = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') left.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      final bloc = await openedByView(tester, history);

      await tester.binding.handlePopRoute();
      await settle(tester);

      expect(left, isEmpty);
      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(bloc.state.valueText, '9');
      expect(card, findsOneWidget);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(left, hasLength(1));
    });

    testWidgets('the system Back closes a display one swipe down in one '
        'step', (tester) async {
      await pumpPage(tester);
      final bloc = blocOf(tester);
      for (final stage in [
        DisplayAreaStage.expandedCurrent,
        DisplayAreaStage.expandedPrevious,
      ]) {
        bloc.add(CalculatorHistoryStageChanged(stage));
        await settle(tester);
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(
          bloc.state.historyStage,
          DisplayAreaStage.collapsed,
          reason: stage.name,
        );
      }
    });

    testWidgets('with a setting sheet over the open display the system Back '
        'closes the sheet alone', (tester) async {
      await pumpPage(tester);
      final bloc = blocOf(tester);
      bloc
        ..add(
          const CalculatorHistoryStageChanged(DisplayAreaStage.expandedCurrent),
        )
        ..add(
          const CalculatorSettingSheetOpened(CalculatorSetting.metreDisplay),
        );
      await tester.pumpAndSettle();
      expect(find.byType(CorePreferenceOptionSheet), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(CorePreferenceOptionSheet), findsNothing);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedCurrent);
    });
  });

  group('the History button (row 608; CA-1629)', () {
    testWidgets('it is on the centre line of the round ✕, after the units '
        'pill, and typing hides the pill and leaves it where it is', (
      tester,
    ) async {
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      final place = tester.getRect(historyButton);
      final pill = tester.getRect(find.byKey(CalculatorPage.unitsPillKey));

      expect(place.size, const Size.square(48));
      expect(
        place.center.dy,
        tester.getCenter(find.bySemanticsLabel(l10n.closeButton)).dy,
      );
      expect(pill.right, lessThanOrEqualTo(place.left));

      await type(tester, const ['calc_key_two', 'calc_key_add']);
      await settle(tester);

      expect(find.byKey(CalculatorPage.unitsPillKey), findsNothing);
      expect(tester.getRect(historyButton), place);
    });

    for (final width in const [320.0, 360.0]) {
      testWidgets('on an empty display $width wide with text at 2.0 the whole '
          'hint shows and stays clear of the button (row 834)', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpPage(tester, size: Size(width, 844));

        final hint = find.text(l10nOf(tester).calculatorHistoryPlaceholder);
        final words = tester.renderObject<RenderParagraph>(
          find.descendant(of: hint, matching: find.byType(RichText)),
        );
        final place = tester.getRect(hint);

        expect(place.overlaps(tester.getRect(historyButton)), isFalse);
        expect(words.didExceedMaxLines, isFalse);
        expect(
          place.bottom,
          lessThanOrEqualTo(
            tester.getRect(find.byType(CoreDisplayArea)).bottom,
          ),
        );
        expect(tester.takeException(), isNull);
      });
    }

    for (final from in DisplayAreaStage.values) {
      testWidgets('one tap at the ${from.name} stage opens the full list '
          'and moves the focus to its title, and closing the list brings '
          'the focus back to the button', (tester) async {
        final handle = tester.ensureSemantics();
        final focusMoves = screenReaderFocusMoves(tester);
        final history = FakeCalculationSessionRepository();
        addTearDown(history.dispose);
        await pumpPage(tester, history: history);
        final bloc = blocOf(tester);
        await bankFiveAndType(tester, bloc, 6);
        bloc.add(CalculatorHistoryStageChanged(from));
        await settle(tester);
        final place = tester.getRect(historyButton);
        expect(focusMoves, isEmpty);

        await tester.tap(historyButton);
        await settle(tester);

        expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
        expect(find.byKey(previousSection), findsOneWidget);
        expect(tester.getRect(historyButton), place);
        expect(
          tester.getSemantics(find.byKey(historyTitleKey)),
          isSemantics(
            label: l10nOf(tester).calculatorHistoryTitle,
            isHeader: true,
            isFocusable: true,
            isFocused: from != DisplayAreaStage.fullScreen,
          ),
        );
        expect(focusMoves, [
          if (from != DisplayAreaStage.fullScreen)
            tester.getSemantics(find.byKey(historyTitleKey)).id,
        ]);

        focusMoves.clear();
        await swipeUp(tester);

        expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
        final name = l10nOf(tester).calculatorHistoryTitle;
        expect(
          tester.getSemantics(find.bySemanticsLabel(name)),
          isSemantics(label: name, isButton: true, isFocused: true),
        );
        expect(focusMoves, [
          tester.getSemantics(find.bySemanticsLabel(name)).id,
        ]);
        handle.dispose();
      });
    }

    testWidgets('a list a swipe opens and closes moves no focus, also after '
        'one the button opened', (tester) async {
      final focusMoves = screenReaderFocusMoves(tester);
      final handle = tester.ensureSemantics();
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      await bankFiveAndType(tester, bloc, 1);
      await tester.tap(historyButton);
      await settle(tester);
      await swipeUp(tester);
      focusMoves.clear();

      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
      await swipeUp(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);

      expect(focusMoves, isEmpty);
      handle.dispose();
    });

    testWidgets('with nothing typed and nothing in history it still opens '
        'the list, which says so, and a swipe up closes it', (tester) async {
      await pumpPage(tester);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);

      await tester.tap(historyButton);
      await settle(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
      expect(find.byKey(historyTitleKey), findsOneWidget);
      expect(find.text(l10n.calculationsEmptyTitle), findsOneWidget);
      expect(find.text(l10n.calculationsEmptyBody), findsOneWidget);

      await swipeUp(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(find.text(l10n.calculationsEmptyTitle), findsNothing);
    });

    for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
      testWidgets('a history that cannot be read says "Unable to load '
          'calculations" on a phone $width wide with text at $scale, also '
          'after C, until a list arrives (Section 1.6)', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // ignore: no_direct_instantiation
        final history = UnreadableHistory();
        addTearDown(history.dispose);
        await history.bankSession(
          (const Tape().typeDigit('5') as TapeChanged).tape,
        );
        await pumpPage(tester, size: Size(width, 844), history: history);
        final l10n = l10nOf(tester);
        final loadError = find.descendant(
          of: find.byKey(CalculatorPage.historyLoadErrorKey),
          matching: find.text(l10n.calculationsLoadError),
        );

        await tester.tap(historyButton);
        await settle(tester);
        expect(loadError, findsOneWidget);
        expect(find.text(l10n.calculationsEmptyTitle), findsNothing);
        expect(find.text(l10n.calculationsEmptyBody), findsNothing);

        blocOf(
          tester,
        ).add(const CalculatorControlActioned(ControlAction.clearAll));
        await settle(tester);
        await tester.tap(historyButton);
        await settle(tester);
        expect(loadError, findsOneWidget);
        expect(tester.takeException(), isNull);

        history.recover();
        await historyArrives(tester, blocOf(tester));
        await settle(tester);
        expect(loadError, findsNothing);
        expect(find.text(l10n.calculationsEmptyTitle), findsNothing);
      });
    }

    testWidgets('a long press shows its name', (tester) async {
      await pumpPage(tester);
      final name = l10nOf(tester).calculatorHistoryTitle;
      expect(find.text(name), findsNothing);

      await tester.longPress(historyButton);

      expect(find.text(name), findsOneWidget);
    });

    for (final hasHistory in [false, true]) {
      testWidgets(
        hasHistory
            ? 'with nothing typed and one session in history the three '
                  'screen-reader actions are on one stop at every stage: '
                  'the whole tape closes the display, for there is none, '
                  'and the other two open their stage (row 608)'
            : 'with nothing typed and nothing in history the actions for '
                  'the whole tape and for the history are on one stop at '
                  'every stage, and none offers an earlier session '
                  '(row 608)',
        (tester) async {
          final handle = tester.ensureSemantics();
          final history = FakeCalculationSessionRepository();
          addTearDown(history.dispose);
          if (hasHistory) {
            await history.bankSession(
              (const Tape().typeDigit('2') as TapeChanged).tape,
            );
          }
          await pumpPage(tester, history: history);
          final bloc = blocOf(tester);
          final l10n = l10nOf(tester);
          await settle(tester);
          expect(bloc.state.tape.isEmpty, isTrue);
          expect(bloc.state.history.isNotEmpty, hasHistory);
          final stops = {
            l10n.calculatorShowWholeTapeAction: DisplayAreaStage.collapsed,
            l10n.calculatorShowEarlierSessionAction: hasHistory
                ? DisplayAreaStage.expandedPrevious
                : null,
            l10n.calculatorOpenHistoryAction: DisplayAreaStage.fullScreen,
          };

          for (final from in DisplayAreaStage.values) {
            for (final MapEntry(key: name, value: to) in stops.entries) {
              bloc.add(CalculatorHistoryStageChanged(from));
              await settle(tester);
              final stop = stopOffering(name);
              if (to == null) {
                expect(stop, findsNothing, reason: '$name at ${from.name}');
                continue;
              }
              expect(stop, findsOne, reason: '$name at ${from.name}');

              tester.semantics.customAction(
                stop,
                CustomSemanticsAction(label: name),
              );
              await settle(tester);

              expect(
                bloc.state.historyStage,
                to,
                reason: '$name at ${from.name}',
              );
            }
          }
          handle.dispose();
        },
      );
    }

    testWidgets('after 2 + ( the display has no title and no value to read, '
        'so the stop with the actions is called Display (row 608)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpPage(tester);
      final l10n = l10nOf(tester);
      await type(tester, const [
        'calc_key_two',
        'calc_key_add',
        'calc_key_paren',
      ]);
      await settle(tester);

      final stop = stopOffering(l10n.calculatorOpenHistoryAction);

      expect(stop, findsOne);
      expect(
        stop.evaluate().single.getSemanticsData().label,
        l10n.calculatorDisplayLabel,
      );
      handle.dispose();
    });

    testWidgets('the three screen-reader actions move the display, say the '
        'new stage politely and leave the focus on the value', (tester) async {
      final handle = tester.ensureSemantics();
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, history: history);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);
      await bankFiveAndType(tester, bloc, 6);

      for (final (action, stage, announcement) in [
        (
          l10n.calculatorShowWholeTapeAction,
          DisplayAreaStage.expandedCurrent,
          l10n.calculatorWholeTapeAnnouncement,
        ),
        (
          l10n.calculatorShowEarlierSessionAction,
          DisplayAreaStage.expandedPrevious,
          l10n.calculatorEarlierSessionAnnouncement,
        ),
        (
          l10n.calculatorOpenHistoryAction,
          DisplayAreaStage.fullScreen,
          l10n.calculatorHistoryTitle,
        ),
      ]) {
        tester.takeAnnouncements();
        tester.semantics.customAction(
          stopOffering(action),
          CustomSemanticsAction(label: action),
        );
        await settle(tester);

        expect(bloc.state.historyStage, stage, reason: action);
        final spoken = tester.takeAnnouncements().single;
        expect(spoken.message, announcement);
        expect(spoken.assertiveness, Assertiveness.polite);
        expect(
          find.semantics.byPredicate(
            (node) =>
                node.getSemanticsData().flagsCollection.isFocused ==
                Tristate.isTrue,
          ),
          findsNothing,
          reason: 'neither the title nor the button takes the focus',
        );
      }
      handle.dispose();
    });
  });
}
