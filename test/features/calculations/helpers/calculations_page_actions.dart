import 'package:construculator/features/calculations/calculations_module.dart';
import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/features/calculations/presentation/pages/calculations_page.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_actions_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';
import 'calculation_sessions_test_module.dart';

/// Banks a session typed from [keys] at the time [at], and gives its id.
/// Banking runs the fake store's write chain, which a widget test's fake
/// clock would never drive to its end.
Future<String> banked(
  WidgetTester tester,
  String keys, {
  required DateTime at,
  String? title,
}) async {
  (Modular.get<Clock>() as FakeClockImpl).set(at);
  final result = await tester.runAsync(
    () => Modular.get<CalculationSessionRepository>().bankSession(
      typedTape(keys),
      title: title,
    ),
  );
  return switch (result) {
    final banked? => banked.fold(
      (failure) => throw StateError('$failure'),
      (session) => session.id,
    ),
    null => throw StateError('the bank did not finish'),
  };
}

/// The text [text] on the row of the session [id].
Finder rowReading(String id, String text) => find.descendant(
  of: find.byKey(Key('calculation_session_$id')),
  matching: find.text(text),
);

/// Draws the Calculations tab on its own and waits for its first list.
Future<void> pumpPage(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: createTestTheme(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CalculationsModule.page(),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Waits until the bloc of the tab gives a state that [reached] accepts.
/// The fake database's write lock is a future of the real event loop, so each
/// round flushes that loop and the test's fake one.
Future<void> waitFor(
  WidgetTester tester,
  bool Function(CalculationSessionsState state) reached, {
  Finder? afterTapping,
}) async {
  final bloc = BlocProvider.of<CalculationSessionsBloc>(
    tester.element(find.byType(CalculationsPage)),
  );
  var isReached = false;
  final subscription = bloc.stream.listen(
    (state) => isReached = isReached || reached(state),
  );
  addTearDown(subscription.cancel);
  if (afterTapping case final button?) await tester.tap(button);
  for (var round = 0; round < 20 && !isReached; round++) {
    await tester.pump();
    await tester.runAsync(() async {});
  }
  expect(isReached, isTrue);
  await tester.pumpAndSettle();
}

/// Taps [button] and waits as [waitFor] does.
Future<void> tapUntil(
  WidgetTester tester,
  Finder button,
  bool Function(CalculationSessionsState state) reached,
) => waitFor(tester, reached, afterTapping: button);

/// Opens the menu of the session [id] with a long press on its row.
Future<void> openActions(WidgetTester tester, String id) async {
  await tester.longPress(find.byKey(Key('calculation_session_$id')));
  await tester.pumpAndSettle();
}

/// Opens the rename sheet of the session [id] from its menu.
Future<void> openRename(WidgetTester tester, String id) async {
  await openActions(tester, id);
  await tester.tap(find.byKey(CalculationSessionActionsSheet.renameKey));
  await tester.pumpAndSettle();
}

/// Whether [state] is the answer to a Save of the rename sheet.
bool renameEnded(CalculationSessionsState state) =>
    state is CalculationSessionsRenameEnded;
