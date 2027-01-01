import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../utils/calculator_page_history_driver.dart';

void main() {
  setUpAll(loadAppFontsAll);

  // An error toast's timer would outlive the test.
  setUp(CoreToast.disableTimers);

  tearDown(() {
    CoreToast.cleanup();
    CoreToast.enableTimers();
  });

  void expectEarlierSessionInView(WidgetTester tester) {
    final session = tester.getRect(find.byKey(previousSection));
    final viewport = viewportOf(tester);
    expect(session.top, greaterThanOrEqualTo(viewport.top));
    expect(session.bottom, lessThanOrEqualTo(viewport.bottom));
  }

  testWidgets('on a display scrolled down, with the "Saved to history" '
      'card up, the list opens from its top: its title and the button are '
      'in view and stay there', (tester) async {
    final history = FakeCalculationSessionRepository();
    addTearDown(history.dispose);
    await pumpPage(tester, size: const Size(375, 667), history: history);
    final bloc = blocOf(tester);
    await bankFiveAndType(tester, bloc, 1);
    expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
    final scroll = displayScrollOf(tester);
    expect(scroll.offset, greaterThan(0));

    final open = tester.widget<CoreStandardIconButton>(historyButton).onTap;
    if (open == null) fail('the History button is disabled');
    open();
    await settle(tester);

    expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
    expect(scroll.offset, 0);
    expect(find.byKey(historyTitleKey).hitTestable(), findsOneWidget);
    expect(historyButton.hitTestable(), findsOneWidget);
  });

  for (final size in const [
    Size(320, 640),
    Size(360, 640),
    Size(375, 667),
    Size(360, 700),
  ]) {
    testWidgets('on a ${size.width.toInt()} × ${size.height.toInt()} phone '
        'the "Saved to history" card that is back after View and Back '
        'does not cover the big number (row 41)', (tester) async {
      final theme = createTestTheme();
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, size: size, theme: theme, history: history);
      final bloc = blocOf(tester);
      final l10n = l10nOf(tester);
      await bankFiveAndType(tester, bloc, 1);
      final number = bigValueOf(bloc.state.valueText, theme);
      await tester.tap(
        find.text(l10n.calculatorViewHistoryButton, findRichText: true),
      );
      await settle(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);

      await tester.binding.handlePopRoute();
      await settle(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
      expect(
        tester.getRect(number).bottom,
        lessThanOrEqualTo(tester.getRect(pageAlert).top),
      );
      expect(number.hitTestable(), findsOneWidget);
    });
  }

  for (final size in const [
    Size(320, 640),
    Size(360, 640),
    Size(375, 667),
    Size(360, 700),
    Size(360, 780),
  ]) {
    for (final message in const ['card', 'red Alert']) {
      testWidgets('on a ${size.width.toInt()} × ${size.height.toInt()} '
          'phone turned to landscape and back, and with text at 2.0 and '
          'back, the big number is where it was over the $message (rows '
          '41 and 583)', (tester) async {
        final theme = createTestTheme();
        final history = FakeCalculationSessionRepository();
        addTearDown(history.dispose);
        await pumpPage(tester, size: size, theme: theme, history: history);
        final bloc = blocOf(tester);
        if (message == 'card') {
          await bankFiveAndType(tester, bloc, 1);
        } else {
          await type(tester, const [
            'calc_key_Length',
            'calc_key_one',
            'calc_key_Width',
          ]);
          await settle(tester);
        }
        final number = bigValueOf(bloc.state.valueText, theme);
        final placed = tester.getRect(number);
        expect(placed.bottom, lessThanOrEqualTo(tester.getRect(pageAlert).top));
        expect(number.hitTestable(), findsOneWidget);

        tester.view.physicalSize = size.flipped;
        await settle(tester);
        // the keys overflow the height of a phone in landscape, which is
        // older than this ticket and not what this test is about
        tester.takeException();
        tester.view.physicalSize = size;
        await settle(tester);
        expect(tester.getRect(number), placed, reason: 'turned back');

        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await settle(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 1;
        await settle(tester);
        expect(tester.getRect(number), placed, reason: 'text at 1.0');
      });

      for (final textScale in const [1.3, 2.0]) {
        testWidgets('on a ${size.width.toInt()} × ${size.height.toInt()} '
            'phone that is not turned, text at $textScale and back at 1.0 '
            'leaves the big number where it was over the $message (rows '
            '41 and 583)', (tester) async {
          final theme = createTestTheme();
          final history = FakeCalculationSessionRepository();
          addTearDown(history.dispose);
          await pumpPage(tester, size: size, theme: theme, history: history);
          final bloc = blocOf(tester);
          if (message == 'card') {
            await bankFiveAndType(tester, bloc, 1);
          } else {
            await type(tester, const [
              'calc_key_Length',
              'calc_key_one',
              'calc_key_Width',
            ]);
            await settle(tester);
          }
          final number = bigValueOf(bloc.state.valueText, theme);
          final placed = tester.getRect(number);
          expect(pageAlert, findsOneWidget);
          expect(number.hitTestable(), findsOneWidget);

          tester.platformDispatcher.textScaleFactorTestValue = textScale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await settle(tester);
          tester.platformDispatcher.textScaleFactorTestValue = 1;
          await settle(tester);

          expect(tester.getRect(number), placed);
          expect(number.hitTestable(), findsOneWidget);
        });
      }
    }

    testWidgets('on a ${size.width.toInt()} × ${size.height.toInt()} phone '
        'with an Alert over a long tape two swipes down show the earlier '
        'session, and two swipes up bring the big number back to its '
        'place over the Alert (rows 41 and 322)', (tester) async {
      final theme = createTestTheme();
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await history.bankSession(
        (const Tape().typeDigit('2') as TapeChanged).tape,
      );
      await pumpPage(tester, size: size, theme: theme, history: history);
      final bloc = blocOf(tester);
      await type(tester, [
        for (final digit in digitKeys) ...[digit, 'calc_key_add'],
        'calc_key_seven',
        'calc_key_add',
        'calc_key_eight',
        'calc_key_add',
        'calc_key_nine',
        'calc_key_add',
        'calc_key_Length',
        'calc_key_one',
        'calc_key_eight',
        'calc_key_Width',
      ]);
      await settle(tester);
      final number = bigValueOf(bloc.state.valueText, theme);
      final placed = tester.getRect(number);
      expect(placed.bottom, lessThanOrEqualTo(tester.getRect(pageAlert).top));

      await swipeDown(tester);
      expect(bloc.state.historyStage, DisplayAreaStage.expandedCurrent);
      await swipeDown(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      expect(pageAlert, findsOneWidget);
      expectEarlierSessionInView(tester);

      await swipeUp(tester);
      await swipeUp(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(tester.getRect(number), placed);
      expect(number.hitTestable(), findsOneWidget);
    });

    testWidgets('on a ${size.width.toInt()} × ${size.height.toInt()} phone '
        'with the card up a swipe down shows the earlier session, and a '
        'swipe up brings the big number back to its place over the card '
        '(rows 41 and 322)', (tester) async {
      final theme = createTestTheme();
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      await pumpPage(tester, size: size, theme: theme, history: history);
      final bloc = blocOf(tester);
      await bankFiveAndType(tester, bloc, 1);
      final number = bigValueOf(bloc.state.valueText, theme);
      final placed = tester.getRect(number);

      await swipeDown(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
      expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
      expectEarlierSessionInView(tester);

      await swipeUp(tester);

      expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      expect(tester.getRect(number), placed);
    });
  }

  Future<ScrollController> longTapeScrolledToItsEnd(
    WidgetTester tester,
    Size size,
    FakeCalculationSessionRepository history,
  ) async {
    await history.bankSession(
      (const Tape().typeDigit('2') as TapeChanged).tape,
    );
    await pumpPage(
      tester,
      size: size,
      theme: createTestTheme(),
      history: history,
    );
    await type(tester, [
      for (final digit in digitKeys) ...[digit, 'calc_key_add'],
      for (final digit in digitKeys) ...[digit, 'calc_key_add'],
      'calc_key_Length',
      'calc_key_one',
    ]);
    await settle(tester);
    final scroll = displayScrollOf(tester);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await settle(tester);
    return scroll;
  }

  Future<void> openTheEarlierSession(WidgetTester tester) async {
    await swipeDown(tester);
    await swipeDown(tester);
    expect(
      blocOf(tester).state.historyStage,
      DisplayAreaStage.expandedPrevious,
    );
  }

  Future<void> closeTheEarlierSession(WidgetTester tester) async {
    await swipeUp(tester);
    await swipeUp(tester);
    expect(blocOf(tester).state.historyStage, DisplayAreaStage.collapsed);
  }

  for (final size in const [
    Size(320, 640),
    Size(360, 640),
    Size(375, 667),
    Size(360, 700),
    Size(360, 780),
  ]) {
    testWidgets('on a ${size.width.toInt()} × ${size.height.toInt()} phone '
        'with a long tape scrolled to its end and no message two swipes '
        'down show the whole earlier session, also turned to landscape '
        'and back, and two swipes up put the display back where the user '
        'had it, once (row 322)', (tester) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      final scroll = await longTapeScrolledToItsEnd(tester, size, history);
      final place = scroll.offset;
      expect(place, greaterThan(0));

      await openTheEarlierSession(tester);
      expectEarlierSessionInView(tester);

      tester.view.physicalSize = size.flipped;
      await settle(tester);
      // the keys overflow the height of a phone in landscape, which is
      // older than this ticket and not what this test is about
      tester.takeException();
      expect(scroll.offset, 0);
      tester.view.physicalSize = size;
      await settle(tester);
      expectEarlierSessionInView(tester);

      await closeTheEarlierSession(tester);
      expect(scroll.offset, place);

      scroll.jumpTo(0);
      blocOf(tester).add(const CalculatorGroupSelected(1));
      await settle(tester);
      expect(scroll.offset, 0);
    });
  }

  testWidgets('an Alert that comes, or closes, while the earlier session '
      'is open leaves that session in view, and the display goes back to '
      'where the user had the long tape (rows 41 and 322)', (tester) async {
    final history = FakeCalculationSessionRepository();
    addTearDown(history.dispose);
    final scroll = await longTapeScrolledToItsEnd(
      tester,
      const Size(320, 640),
      history,
    );
    final place = scroll.offset - 40;
    scroll.jumpTo(place);
    await settle(tester);
    final bloc = blocOf(tester);

    await openTheEarlierSession(tester);
    bloc.add(const CalculatorKeySelected('Width'));
    await settle(tester);
    expect(pageAlert, findsOneWidget);
    expectEarlierSessionInView(tester);
    await closeTheEarlierSession(tester);
    expect(
      tester
          .getRect(bigValueOf(bloc.state.valueText, createTestTheme()))
          .bottom,
      lessThanOrEqualTo(tester.getRect(pageAlert).top),
    );
    expect(scroll.offset, greaterThan(place));

    await openTheEarlierSession(tester);
    expectEarlierSessionInView(tester);
    bloc.add(CalculatorToastClosed(raised: bloc.state.toastsRaised));
    await settle(tester);
    expect(pageAlert, findsNothing);
    expectEarlierSessionInView(tester);
    await closeTheEarlierSession(tester);
    expect(scroll.offset, place);
  });

  for (final hasAlert in [false, true]) {
    testWidgets('a key pressed while the earlier session is open'
        '${hasAlert ? ' over an Alert' : ''} leaves the display at its '
        'top once that session closes, not where the tape before the key '
        'was scrolled to (row 322)', (tester) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      final scroll = await longTapeScrolledToItsEnd(
        tester,
        const Size(320, 640),
        history,
      );
      final bloc = blocOf(tester);
      if (hasAlert) {
        scroll.jumpTo(scroll.offset - 40);
        bloc.add(const CalculatorKeySelected('Width'));
        await settle(tester);
      }
      expect(pageAlert, hasAlert ? findsOneWidget : findsNothing);
      await openTheEarlierSession(tester);

      bloc.add(const CalculatorDigitPressed('2'));
      await settle(tester);
      expect(pageAlert, findsNothing);
      expectEarlierSessionInView(tester);
      await closeTheEarlierSession(tester);

      expect(scroll.offset, 0);
    });
  }

  Future<void> tapTheHistoryButton(WidgetTester tester) async {
    final open = tester.widget<CoreStandardIconButton>(historyButton).onTap;
    if (open == null) fail('the History button is disabled');
    open();
    await settle(tester);
    expect(blocOf(tester).state.historyStage, DisplayAreaStage.fullScreen);
  }

  void expectTheListFromItsTop(WidgetTester tester, ScrollController scroll) {
    expect(scroll.offset, 0);
    expect(find.byKey(historyTitleKey).hitTestable(), findsOneWidget);
    expect(historyButton.hitTestable(), findsOneWidget);
  }

  Future<void> closeTheList(WidgetTester tester) async {
    blocOf(
      tester,
    ).add(const CalculatorHistoryStageChanged(DisplayAreaStage.collapsed));
    await settle(tester);
  }

  for (final fromTheEarlierSession in [false, true]) {
    testWidgets('the History button pressed '
        '${fromTheEarlierSession ? 'over the earlier session' : 'on the '
                  'closed display'} shows the list from its top, and '
        'closing the list puts a long tape back where the user had it '
        '(rows 322 and 608)', (tester) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      final scroll = await longTapeScrolledToItsEnd(
        tester,
        const Size(320, 640),
        history,
      );
      final place = scroll.offset;
      expect(place, greaterThan(0));
      if (fromTheEarlierSession) await openTheEarlierSession(tester);

      await tapTheHistoryButton(tester);
      expectTheListFromItsTop(tester, scroll);
      await closeTheList(tester);

      expect(scroll.offset, place);
    });
  }

  testWidgets('three swipes down to the history list and three up again '
      'put a long tape back where the user had it (row 322)', (tester) async {
    final history = FakeCalculationSessionRepository();
    addTearDown(history.dispose);
    final scroll = await longTapeScrolledToItsEnd(
      tester,
      const Size(320, 640),
      history,
    );
    final place = scroll.offset;
    final bloc = blocOf(tester);

    await openTheEarlierSession(tester);
    await swipeDown(tester);
    expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
    expectTheListFromItsTop(tester, scroll);

    await swipeUp(tester);
    expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
    expectEarlierSessionInView(tester);
    await closeTheEarlierSession(tester);

    expect(scroll.offset, place);
  });

  for (final message in const ['card', 'red Alert']) {
    testWidgets('with the $message over a long tape the list opens from '
        'its top; closed, the big number is over the $message again, and '
        'once the $message was closed under the list the tape is where '
        'the user had it (rows 41, 322 and 608)', (tester) async {
      final history = FakeCalculationSessionRepository();
      addTearDown(history.dispose);
      final scroll = await longTapeScrolledToItsEnd(
        tester,
        const Size(320, 640),
        history,
      );
      final place = scroll.offset - 40;
      scroll.jumpTo(place);
      await settle(tester);
      final bloc = blocOf(tester);
      bloc.add(
        message == 'card'
            ? CalculatorSessionBanked(
                (const Tape().typeDigit('2') as TapeChanged).tape,
                sessionId: history.sessions.first.id,
              )
            : const CalculatorKeySelected('Width'),
      );
      await settle(tester);
      expect(pageAlert, findsOneWidget);
      expect(scroll.offset, greaterThan(place));

      await tapTheHistoryButton(tester);
      expectTheListFromItsTop(tester, scroll);
      await closeTheList(tester);
      expect(pageAlert, findsOneWidget);
      expect(
        tester
            .getRect(bigValueOf(bloc.state.valueText, createTestTheme()))
            .bottom,
        lessThanOrEqualTo(tester.getRect(pageAlert).top),
      );

      await tapTheHistoryButton(tester);
      bloc.add(const CalculatorToastClosed());
      await settle(tester);
      expectTheListFromItsTop(tester, scroll);
      await closeTheList(tester);
      expect(pageAlert, findsNothing);
      expect(scroll.offset, place);
    });
  }

  testWidgets('a phone that gets taller while the earlier session is open '
      'does not scroll the whole tape past its end when that session '
      'closes (row 322)', (tester) async {
    final history = FakeCalculationSessionRepository();
    addTearDown(history.dispose);
    final scroll = await longTapeScrolledToItsEnd(
      tester,
      const Size(320, 640),
      history,
    );
    await openTheEarlierSession(tester);
    tester.view.physicalSize = const Size(320, 1000);
    await settle(tester);

    await swipeUp(tester);

    expect(blocOf(tester).state.historyStage, DisplayAreaStage.expandedCurrent);
    expect(scroll.offset, lessThanOrEqualTo(scroll.position.maxScrollExtent));
  });

  Future<ScrollController> lengthOneTyped(
    WidgetTester tester,
    Size size,
  ) async {
    await pumpPage(tester, size: size, theme: createTestTheme());
    await type(tester, const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_Length',
      'calc_key_one',
    ]);
    await settle(tester);
    final scroll = displayScrollOf(tester);
    return scroll;
  }

  testWidgets('a display that gets more room under an Alert goes back to '
      'the place the user had scrolled it to, no further (rows 41 and '
      '583)', (tester) async {
    final scroll = await lengthOneTyped(tester, const Size(320, 640));
    scroll.jumpTo(40);
    await press(tester, 'calc_key_Width');
    await settle(tester);
    expect(pageAlert, findsOneWidget);
    expect(scroll.offset, greaterThan(40));

    tester.view.physicalSize = const Size(320, 740);
    await settle(tester);

    expect(pageAlert, findsOneWidget);
    expect(scroll.offset, 40);
  });

  testWidgets('an Alert that never hid the big number leaves the display '
      'where the user scrolled it to while it was up', (tester) async {
    final scroll = await lengthOneTyped(tester, const Size(320, 780));
    scroll.jumpTo(scroll.position.maxScrollExtent);
    expect(scroll.offset, greaterThan(0));
    await press(tester, 'calc_key_Width');
    await settle(tester);
    expect(pageAlert, findsOneWidget);
    scroll.jumpTo(0);

    await press(tester, 'calc_key_feet');
    await settle(tester);

    expect(pageAlert, findsNothing);
    expect(scroll.offset, 0);
  });

  testWidgets('an Alert closed after the list was opened and closed under '
      'it leaves the display where the long tape was scrolled to before '
      '(row 322)', (tester) async {
    final history = FakeCalculationSessionRepository();
    addTearDown(history.dispose);
    await pumpPage(tester, size: const Size(320, 568), history: history);
    final bloc = blocOf(tester);
    await type(tester, [
      for (final digit in digitKeys) ...[digit, 'calc_key_add'],
      'calc_key_Length',
      'calc_key_one',
    ]);
    await settle(tester);
    final scroll = displayScrollOf(tester);
    scroll.jumpTo(110);
    await tester.pump();
    expect(scroll.offset, 110);
    await press(tester, 'calc_key_Width');
    await settle(tester);
    expect(pageAlert, findsOneWidget);

    bloc.add(const CalculatorHistoryStageChanged(DisplayAreaStage.fullScreen));
    await settle(tester);
    bloc.add(const CalculatorHistoryStageChanged(DisplayAreaStage.collapsed));
    await settle(tester);
    await press(tester, 'calc_key_feet');
    await settle(tester);

    expect(pageAlert, findsNothing);
    expect(scroll.offset, 110);
  });
}
