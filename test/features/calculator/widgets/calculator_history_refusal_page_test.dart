import 'dart:async';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../utils/calculator_test_harness.dart';

class _SlowlyRefusingHistory extends FakeCalculationSessionRepository {
  final Completer<void> answer = Completer<void>();

  @override
  Future<Either<Failure, CalculationSession>> bankSession(
    Tape tape, {
    String? title,
  }) async {
    await answer.future;
    return const Left(
      CalculatorFailure(errorType: CalculatorErrorType.storageError),
    );
  }
}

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
    Size size = const Size(390, 844),
    FakeAppRouter? router,
    ThemeData? theme,
    FakeTradeStoresRepository? stores,
    FakeCalculationSessionRepository? history,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: router ?? FakeAppRouter(),
          calculatorBlocFactory: () =>
              calculatorBlocForTests(stores: stores, history: history),
        ),
      ),
    );
  }

  CalculatorBloc blocOf(WidgetTester tester) => BlocProvider.of<CalculatorBloc>(
    tester.element(find.byType(CoreKeyboard)),
  );

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(CoreKeyboard)))!;

  testWidgets('a tape history refuses raises the red Alert "Not saved to '
      'history" naming Calc 60ft², with no Undo and no card, and the next key '
      'closes it (CA-1555; decision tree row 600)', (tester) async {
    final history = FakeCalculationSessionRepository()
      ..writeFailure = const CalculatorFailure(
        errorType: CalculatorErrorType.storageError,
      );
    addTearDown(history.dispose);
    await pumpPage(tester, history: history);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_multiply',
      'calc_key_five',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();

    await press(tester, 'calc_key_nine');
    await settle(tester);

    expect(bloc.state.valueText, '9');
    expect(
      find.text(l10n.calculatorToastNotSavedToHistoryTitle, findRichText: true),
      findsOneWidget,
    );
    expect(
      find.text(
        l10n.calculatorToastNotSavedToHistoryBody(
          '${l10n.calculatorResultCalc} 60ft²',
        ),
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(
      find.text(l10n.calculatorToastSavedToHistory, findRichText: true),
      findsNothing,
    );
    expect(history.sessions, isEmpty);

    expect(
      find.text(l10n.calculatorUndoButton, findRichText: true),
      findsNothing,
    );

    await press(tester, 'calc_key_five');
    await settle(tester);

    expect(bloc.state.valueText, '95');
    expect(
      find.text(l10n.calculatorToastNotSavedToHistoryTitle, findRichText: true),
      findsNothing,
    );
  });

  testWidgets('✕ on a tape history refuses closes the calculator, and opening '
      'it again shows "Not saved to history" once and says it to a screen '
      'reader (CA-1555; decision tree row 600)', (tester) async {
    // ignore: no_direct_instantiation
    final harness = CalculatorTestHarness();
    addTearDown(harness.dispose);
    harness.history.writeFailure = const CalculatorFailure(
      errorType: CalculatorErrorType.storageError,
    );
    final router = FakeAppRouter();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    Future<void> open(int visit) => tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          key: ValueKey(visit),
          router: router,
          calculatorBlocFactory: harness.createBloc,
        ),
      ),
    );
    await open(1);
    final l10n = l10nOf(tester);
    final alert = find.text(
      l10n.calculatorToastNotSavedToHistoryBody(
        '${l10n.calculatorResultCalc} 10',
      ),
      findRichText: true,
    );
    for (final key in const [
      'calc_key_five',
      'calc_key_add',
      'calc_key_five',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel(l10n.closeButton));
    await settle(tester);
    expect(router.popCalls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    tester.takeAnnouncements();

    await open(2);
    await settle(tester);

    expect(alert, findsOneWidget);
    expect(
      [
        for (final announcement in tester.takeAnnouncements())
          announcement.message,
      ],
      [
        l10n.calculatorToastNotSavedToHistoryBody(
          '${l10n.calculatorResultCalc} 10',
        ),
      ],
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await open(3);
    await settle(tester);

    expect(alert, findsNothing);
  });

  group('a tape history refuses while the page is on its way out (CA-1555; '
      'decision tree row 600)', () {
    final l10n = AppLocalizationsEn();
    final alert = find.text(
      l10n.calculatorToastNotSavedToHistoryBody(
        '${l10n.calculatorResultCalc} 10',
      ),
      findRichText: true,
    );
    const screenBehind = Key('screen_behind');

    late CalculatorTestHarness harness;
    late _SlowlyRefusingHistory history;

    Future<void> open(WidgetTester tester) async {
      unawaited(
        Navigator.of(tester.element(find.byKey(screenBehind))).push(
          MaterialPageRoute<void>(
            builder: (_) => CalculatorPage(
              router: FakeAppRouter(),
              calculatorBlocFactory: harness.createBloc,
            ),
          ),
        ),
      );
      await settle(tester);
    }

    Future<void> typeOverAnUnansweredSave(WidgetTester tester) async {
      // ignore: no_direct_instantiation
      history = _SlowlyRefusingHistory();
      addTearDown(history.dispose);
      // ignore: no_direct_instantiation
      harness = CalculatorTestHarness.disposedAfterTest(history: history);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(key: screenBehind),
        ),
      );
      await open(tester);
      for (final key in const [
        'calc_key_five',
        'calc_key_add',
        'calc_key_five',
      ]) {
        await press(tester, key);
      }
      await tester.tap(find.byKey(CoreResultButton.testKey));
      await tester.pump();
      await press(tester, 'calc_key_seven');
      await settle(tester);
      expect(alert, findsNothing);
    }

    Future<void> refuseMidway(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(CalculatorPage), findsOneWidget);
      history.answer.complete();
      await tester.pump();
      await tester.pump();
    }

    testWidgets('by the system Back: the Alert waits for the next open, and '
        'the page that leaves does not show it', (tester) async {
      await typeOverAnUnansweredSave(tester);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await refuseMidway(tester);
      expect(alert, findsNothing);
      await settle(tester);
      expect(find.byType(CalculatorPage), findsNothing);

      await open(tester);
      expect(alert, findsOneWidget);
    });

    testWidgets('by the swipe from the edge: the Alert waits for the next '
        'open, and the page that leaves does not show it', (tester) async {
      await typeOverAnUnansweredSave(tester);

      final swipe = await tester.startGesture(const Offset(2, 100));
      await swipe.moveBy(const Offset(40, 0));
      await swipe.moveBy(const Offset(300, 0));
      await tester.pump();
      await swipe.up();
      await tester.pump();
      await refuseMidway(tester);
      expect(alert, findsNothing);
      await settle(tester);
      expect(find.byType(CalculatorPage), findsNothing);

      await open(tester);
      expect(alert, findsOneWidget);
      // ignore: no_direct_instantiation
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('but a swipe from the edge that is let go leaves nothing: the '
        'Alert shows on the page that stays', (tester) async {
      await typeOverAnUnansweredSave(tester);

      final swipe = await tester.startGesture(const Offset(2, 100));
      await swipe.moveBy(const Offset(40, 0));
      await swipe.moveBy(const Offset(40, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getTopLeft(find.byType(CalculatorPage)).dx, greaterThan(0));
      await swipe.up();
      await tester.pump();
      await refuseMidway(tester);
      await settle(tester);

      expect(tester.getTopLeft(find.byType(CalculatorPage)).dx, 0);
      expect(alert, findsOneWidget);
      // ignore: no_direct_instantiation
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  testWidgets('Undo on the card brings the tape back, and when history keeps '
      'the session the red Alert "Still in history" says so (CA-1555; row '
      '600)', (tester) async {
    final history = FakeCalculationSessionRepository();
    addTearDown(history.dispose);
    await pumpPage(tester, history: history);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    for (final key in const [
      'calc_key_one',
      'calc_key_two',
      'calc_key_feet',
      'calc_key_multiply',
      'calc_key_five',
      'calc_key_feet',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    final finished = bloc.state.tape;
    await press(tester, 'calc_key_nine');
    await settle(tester);
    expect(history.sessions, hasLength(1));

    history.writeFailure = const CalculatorFailure(
      errorType: CalculatorErrorType.storageError,
    );
    await tester.tap(find.text(l10n.calculatorUndoButton, findRichText: true));
    await settle(tester);

    expect(bloc.state.tape, finished);
    expect(history.sessions, hasLength(1));
    expect(
      find.text(l10n.calculatorToastStillInHistoryTitle, findRichText: true),
      findsOneWidget,
    );
    expect(
      find.text(
        l10n.calculatorToastStillInHistoryBody(
          '${l10n.calculatorResultCalc} 60ft²',
        ),
        findRichText: true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('a tap on the close of a red Alert that the next one replaced '
      'before the screen was drawn again leaves the next one up (CA-1555; row '
      '600)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    Tape typed(String digit) => switch (const Tape().typeDigit(digit)) {
      TapeChanged(:final tape) => tape,
      _ => const Tape(),
    };
    Finder alertOf(String name) => find.text(
      l10n.calculatorToastNotSavedToHistoryBody(name),
      findRichText: true,
    );
    bloc.add(CalculatorSessionNotBanked(typed('5')));
    await settle(tester);
    expect(alertOf('5'), findsOneWidget);

    bloc.add(CalculatorSessionNotBanked(typed('7')));
    await tester.idle();
    await tester.tap(
      find.descendant(
        of: find.byType(Toast),
        matching: find.bySemanticsLabel(l10n.closeButton),
      ),
    );
    await settle(tester);

    expect(alertOf('7'), findsOneWidget);
  });

  testWidgets('the close of a red Alert closes it and leaves the typed number '
      '(CA-1555; row 600)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final l10n = l10nOf(tester);
    await press(tester, 'calc_key_nine');
    bloc.add(const CalculatorSessionNotBanked(Tape()));
    await settle(tester);
    final alert = find.text(
      l10n.calculatorToastNotSavedToHistoryTitle,
      findRichText: true,
    );
    expect(alert, findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(Toast),
        matching: find.bySemanticsLabel(l10n.closeButton),
      ),
    );
    await settle(tester);

    expect(alert, findsNothing);
    expect(bloc.state.valueText, '9');
  });

  testWidgets('"Editing this group" has no timer, and its Close action closes '
      'it while the bracket stays open (Section 5.6)', (tester) async {
    await pumpPage(tester);
    final bloc = blocOf(tester);
    final message = find.text(l10nOf(tester).calculatorToastEditingGroup);
    for (final key in const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_paren',
      'calc_key_three',
      'calc_key_paren',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(const ValueKey('calc_chip_1')));
    await settle(tester);
    await tester.pump(const Duration(seconds: 6));
    expect(message, findsOneWidget);

    await tester.tap(find.byKey(const Key('toast_action_button')));
    await settle(tester);

    expect(message, findsNothing);
    expect(bloc.state.tape.openBracketIndex, 1);
  });

  testWidgets('the "Saved to history" card has no timer (Section 1.7)', (
    tester,
  ) async {
    final history = FakeCalculationSessionRepository();
    addTearDown(history.dispose);
    await pumpPage(tester, history: history);
    final undo = find.text(l10nOf(tester).calculatorUndoButton);
    for (final key in const [
      'calc_key_two',
      'calc_key_add',
      'calc_key_three',
    ]) {
      await press(tester, key);
    }
    await tester.tap(find.byKey(CoreResultButton.testKey));
    await tester.pump();
    await press(tester, 'calc_key_nine');
    await settle(tester);
    expect(undo, findsOneWidget);

    await tester.pump(const Duration(seconds: 6));

    expect(undo, findsOneWidget);
  });
}
