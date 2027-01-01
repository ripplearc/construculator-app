import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import 'calculator_test_harness.dart';

/// Drives the calculator page for the tests of the History button and of the
/// place the display keeps while the history is open.

/// The key of the earlier session above the tape.
const previousSection = Key('display_area_previous_section');

/// The key of the title over the full history list.
const historyTitleKey = Key('display_area_history_title');

/// Six digit keys, so a tape of six numbers is more than two rows tall.
const digitKeys = [
  'calc_key_one',
  'calc_key_two',
  'calc_key_three',
  'calc_key_four',
  'calc_key_five',
  'calc_key_six',
];

/// The History button at the end of the display's top row.
final Finder historyButton = find.byKey(CalculatorPage.historyButtonKey);

/// The message drawn over the page: the "Saved to history" card or a red
/// Alert.
final Finder pageAlert = find.byKey(const ValueKey('calculator_alert'));

/// Shows the calculator over [history] on a phone of [size].
Future<void> pumpPage(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  ThemeData? theme,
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
        router: FakeAppRouter(),
        calculatorBlocFactory: () => calculatorBlocForTests(history: history),
      ),
    ),
  );
}

/// The bloc of the page on screen.
CalculatorBloc blocOf(WidgetTester tester) =>
    BlocProvider.of<CalculatorBloc>(tester.element(find.byType(CoreKeyboard)));

/// The words of the page on screen.
AppLocalizations l10nOf(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(CoreKeyboard)))!;

/// Lets the animations of the display and of a message end.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Taps the calculator key [key].
Future<void> press(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pump();
}

/// Taps each of [keys] in turn.
Future<void> type(WidgetTester tester, List<String> keys) async {
  for (final key in keys) {
    await press(tester, key);
  }
}

/// The big number [text] of the display, told from a chip by its size.
Finder bigValueOf(String text, ThemeData theme) {
  final fontSize = theme
      .extension<AppTypographyExtension>()
      ?.headlineLargeSemiBold
      .fontSize;
  return find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        widget.data == text &&
        widget.style?.fontSize == fontSize,
  );
}

/// Waits for the first session of the history. It can be there already, and
/// then a wait for the next state would never end.
Future<void> historyArrives(WidgetTester tester, CalculatorBloc bloc) async {
  if (bloc.state.history.isNotEmpty) return;
  await tester.runAsync(
    () => bloc.stream.firstWhere((state) => state.history.isNotEmpty),
  );
}

/// Finishes `2 + 3 =`, then types [chips] numbers with a + between them, so
/// the first tape is in history and its card is up.
Future<void> bankFiveAndType(
  WidgetTester tester,
  CalculatorBloc bloc,
  int chips,
) async {
  await type(tester, const ['calc_key_two', 'calc_key_add', 'calc_key_three']);
  await tester.tap(find.byKey(CoreResultButton.testKey));
  await tester.pump();
  await type(
    tester,
    [
      for (final digit in digitKeys.take(chips)) ...[digit, 'calc_key_add'],
    ]..removeLast(),
  );
  await historyArrives(tester, bloc);
  await settle(tester);
}

final Finder _displayViewport = find.ancestor(
  of: find.byType(CoreDisplayArea),
  matching: find.byType(SingleChildScrollView),
);

/// The part of the page the display scrolls in.
Rect viewportOf(WidgetTester tester) => tester.getRect(_displayViewport);

/// The scroll controller of the display.
ScrollController displayScrollOf(WidgetTester tester) =>
    tester.widget<SingleChildScrollView>(_displayViewport).controller ??
    fail('the display has no scroll controller');

/// Swipes the display down by one stage.
Future<void> swipeDown(WidgetTester tester) => _swipe(tester, 300);

/// Swipes the display up by one stage.
Future<void> swipeUp(WidgetTester tester) => _swipe(tester, -300);

Future<void> _swipe(WidgetTester tester, double dy) async {
  await tester.flingFrom(_displayInView(tester).center, Offset(0, dy), 1000);
  await settle(tester);
}

Rect _displayInView(WidgetTester tester) {
  final inView = tester
      .getRect(find.byType(CoreDisplayArea))
      .intersect(viewportOf(tester));
  if (pageAlert.evaluate().isEmpty) return inView;
  final alertTop = tester.getRect(pageAlert).top;
  return alertTop < inView.bottom
      ? Rect.fromLTRB(inView.left, inView.top, inView.right, alertTop)
      : inView;
}
