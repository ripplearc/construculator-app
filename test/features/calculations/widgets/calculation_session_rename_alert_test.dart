import 'dart:async';

import 'package:construculator/features/calculations/presentation/widgets/alert_above_sheet.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_actions_sheet.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_rename_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../libraries/calculation/helpers/fake_calculation_sessions_database.dart';
import '../../../utils/fake_app_bootstrap_factory.dart';
import '../helpers/calculation_sessions_test_module.dart';
import '../helpers/calculations_page_actions.dart';

void main() {
  final today = DateTime(2026, 11, 25, 12);
  final database = FakeCalculationSessionsDatabase();
  final supabase = FakeSupabaseWrapper(clock: FakeClockImpl(today));
  final clock = FakeClockImpl(today);
  final l10n = AppLocalizationsEn();
  final field = find.byKey(CalculationSessionRenameSheet.fieldKey);
  final save = find.byKey(CalculationSessionRenameSheet.saveKey);
  final alert = find.byKey(CalculationSessionRenameSheet.alertKey);
  final alertSurface = find.descendant(
    of: alert,
    matching: find.byKey(const Key('toast_surface')),
  );
  Finder alertClose() => find.descendant(
    of: alert,
    matching: find.bySemanticsLabel(l10n.closeLabel),
  );
  final card = find.byKey(AlertAboveSheet.cardKey);
  final alertArea = find.byKey(AlertAboveSheet.alertAreaKey);

  Finder inField(String text) =>
      find.descendant(of: field, matching: find.text(text));

  Future<String> openRefused(WidgetTester tester) async {
    final id = await banked(tester, '3 × 4 =', at: today);
    await pumpPage(tester);
    await openRename(tester, id);
    database.writeError = StateError('disk full');
    await tester.enterText(field, 'Deck');
    await tapUntil(tester, save, renameEnded);
    expect(alert, findsOneWidget);
    return id;
  }

  setUp(() {
    CoreToast.disableTimers();
    database.tables.clear();
    database.releaseWriteLock();
    database.readError = null;
    database.writeError = null;
    database.writeGate = null;
    supabase.setInternalUserId('user-1');
    clock.set(today);
    Modular.init(
      CalculationSessionsTestModule(
        FakeAppBootstrapFactory.create(
          supabaseWrapper: supabase,
          powerSyncDatabase: database,
        ),
      ),
    );
    Modular.replaceInstance<Clock>(clock);
  });

  tearDown(() {
    CoreToast.cleanup();
    Modular.destroy();
  });

  tearDownAll(() async {
    CoreToast.enableTimers();
    await database.closeChanges();
    supabase.dispose();
  });

  testWidgets(
    'a rename the store refuses keeps the sheet open with what was typed '
    'and says so in a red Alert 4 px above the sheet',
    (tester) async {
      final id = await banked(tester, '3 × 4 =', at: today);
      await pumpPage(tester);
      await openRename(tester, id);

      database.writeError = StateError('disk full');
      await tester.enterText(field, 'Deck');
      await tapUntil(tester, save, renameEnded);

      expect(inField('Deck'), findsOneWidget);
      expect(find.text(l10n.calculationsRenameFailedTitle), findsOneWidget);
      expect(find.text(l10n.calculationsRenameFailedBody), findsOneWidget);
      expect(tester.getRect(card).top - tester.getRect(alertSurface).bottom, 4);

      database.writeError = null;
      await tapUntil(tester, save, renameEnded);

      expect(field, findsNothing);
      expect(rowReading(id, 'Deck'), findsOneWidget);
    },
  );

  testWidgets('the handle and the title of the rename sheet are as far from '
      'the top as in the menu it opens from', (tester) async {
    final id = await banked(tester, '3 × 4 =', at: today);
    await pumpPage(tester);
    (Rect, double) handleAndTitle() {
      final sheet = tester.getRect(find.byType(BottomSheet));
      final handle = tester.getRect(find.byKey(CoreDragHandle.barKey));
      final title = tester.getRect(find.byType(CoreSheetHeader));
      return (handle.shift(-sheet.topLeft), title.top - sheet.top);
    }

    await openActions(tester, id);
    final inTheMenu = handleAndTitle();
    await tester.tap(find.byKey(CalculationSessionActionsSheet.renameKey));
    await tester.pumpAndSettle();

    expect(field, findsOneWidget);
    expect(handleAndTitle(), inTheMenu);
  });

  testWidgets('the Alert has no timer', (tester) async {
    CoreToast.enableTimers();
    await openRefused(tester);

    await tester.pump(const Duration(minutes: 5));

    expect(alert, findsOneWidget);
    expect(inField('Deck'), findsOneWidget);
  });

  testWidgets('the close key of the Alert removes it and leaves the sheet '
      'open with what was typed', (tester) async {
    await openRefused(tester);

    await tester.tap(alertClose());
    await tester.pump();

    expect(alert, findsNothing);
    expect(inField('Deck'), findsOneWidget);
  });

  testWidgets('a key typed in the field removes the Alert', (tester) async {
    await openRefused(tester);

    await tester.enterText(field, 'Decks');
    await tester.pump();

    expect(alert, findsNothing);
    expect(inField('Decks'), findsOneWidget);
  });

  testWidgets('Save removes the Alert before the store answers, and a '
      'second refusal shows it again', (tester) async {
    final id = await openRefused(tester);
    final written = Completer<void>();
    database.writeGate = written.future;

    await tester.tap(save);
    await tester.pump();
    expect(alert, findsNothing);
    expect(inField('Deck'), findsOneWidget);

    written.complete();
    await waitFor(tester, renameEnded);
    expect(alert, findsOneWidget);
    expect(inField('Deck'), findsOneWidget);
    expect(rowReading(id, '12'), findsOneWidget);
  });

  for (final (way, close) in <(String, Future<void> Function(WidgetTester))>[
    (
      'a swipe down on the sheet',
      (tester) => tester.fling(
        find.text(l10n.calculationsRenameTitle),
        const Offset(0, 400),
        2000,
      ),
    ),
    ('a tap above the Alert', (tester) => tester.tapAt(const Offset(200, 9))),
    (
      'a tap beside the Alert',
      (tester) => tester.tapAt(
        tester.getRect(alertSurface).centerLeft - const Offset(8, 0),
      ),
    ),
  ]) {
    testWidgets('$way closes the sheet and the Alert with it, and the '
        'page shows none', (tester) async {
      final id = await openRefused(tester);

      await close(tester);
      await tester.pumpAndSettle();

      expect(field, findsNothing);
      expect(alert, findsNothing);
      expect(find.text(l10n.calculationsRenameFailedTitle), findsNothing);
      expect(rowReading(id, '12'), findsOneWidget);
    });
  }

  testWidgets('a tap on the Alert closes neither it nor the sheet', (
    tester,
  ) async {
    await openRefused(tester);

    await tester.tap(find.text(l10n.calculationsRenameFailedBody));
    await tester.pumpAndSettle();

    expect(alert, findsOneWidget);
    expect(inField('Deck'), findsOneWidget);
  });

  testWidgets('a refused Save shows no Alert while a later Save is on its '
      'way, and the later refusal shows it once', (tester) async {
    final id = await banked(tester, '3 × 4 =', at: today);
    final firstWritten = Completer<void>();
    final secondWritten = Completer<void>();
    await pumpPage(tester);
    await openRename(tester, id);
    database.writeError = StateError('disk full');
    await tester.enterText(field, 'Deck');
    database.writeGate = firstWritten.future;
    await tester.tap(save);
    await tester.pump();
    database.writeGate = secondWritten.future;
    await tester.tap(save);
    await tester.pump();

    firstWritten.complete();
    await waitFor(tester, renameEnded);
    expect(alert, findsNothing);
    expect(tester.takeAnnouncements(), isEmpty);

    secondWritten.complete();
    await waitFor(tester, renameEnded);
    expect(alert, findsOneWidget);
    expect(tester.takeAnnouncements().map((said) => said.message), [
      l10n.calculationsRenameFailedBody,
    ]);
  });

  testWidgets('a screen reader hears each refusal once', (tester) async {
    await openRefused(tester);
    expect(tester.takeAnnouncements().map((said) => said.message), [
      l10n.calculationsRenameFailedBody,
    ]);

    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeAnnouncements(), isEmpty);

    await tapUntil(tester, save, renameEnded);
    expect(tester.takeAnnouncements().map((said) => said.message), [
      l10n.calculationsRenameFailedBody,
    ]);
  });

  const statusBar = 24.0;
  for (final (size, keyboard, textScale, isUnderTheStatusBar) in [
    (const Size(320, 568), 0.0, 1.0, false),
    (const Size(320, 568), 253.0, 1.0, true),
    (const Size(320, 568), 0.0, 2.0, false),
    (const Size(320, 568), 253.0, 2.0, true),
    (const Size(360, 640), 260.0, 1.0, false),
    (const Size(360, 740), 260.0, 1.0, false),
    (const Size(360, 640), 260.0, 2.0, true),
  ]) {
    testWidgets(
      'on ${size.width}x${size.height} with a keyboard of $keyboard px '
      'and text scale $textScale the Alert stays under the status bar '
      'and covers neither the field nor Save',
      (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = size
          ..padding = const FakeViewPadding(top: statusBar)
          ..viewPadding = const FakeViewPadding(top: statusBar)
          ..viewInsets = FakeViewPadding(bottom: keyboard);
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await openRefused(tester);

        final box = tester.getRect(alertArea);
        expect(tester.getRect(card).top, box.bottom);
        expect(
          box.top,
          isUnderTheStatusBar ? statusBar : greaterThan(statusBar),
        );
        expect(save.hitTestable(), findsOneWidget);
        expect(
          tester.getRect(save).bottom,
          lessThanOrEqualTo(size.height - keyboard),
        );
        for (final part in [field, save]) {
          await tester.ensureVisible(part);
          await tester.pump();
          expect(part.hitTestable(), findsOneWidget);
          final shown = tester.getRect(part);
          expect(shown.top, greaterThanOrEqualTo(box.bottom));
          expect(shown.bottom, lessThanOrEqualTo(size.height - keyboard));
        }
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(alertClose());
        await tester.pump();
        await tester.tap(alertClose());
        await tester.pump();
        expect(alert, findsNothing);
        expect(inField('Deck'), findsOneWidget);
      },
    );
  }

  testWidgets('on a phone on its side with a keyboard the Alert and the '
      'sheet do not overflow, and Save is reached once the Alert is '
      'closed', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(568, 320)
      ..viewInsets = const FakeViewPadding(bottom: 160);
    addTearDown(tester.view.reset);
    final id = await openRefused(tester);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(alertClose());
    await tester.pump();
    await tester.tap(alertClose());
    await tester.pump();
    database.writeError = null;
    await tester.ensureVisible(save);
    await tester.pump();
    await tapUntil(tester, save, renameEnded);

    expect(field, findsNothing);
    expect(rowReading(id, 'Deck'), findsOneWidget);
  });

  for (final (reopened, sameRow) in [
    ('another row with the same name', false),
    ('the same row', true),
  ]) {
    testWidgets('a name refused late shows no Alert above the open sheet '
        'of $reopened; the page says it', (tester) async {
      final id = await banked(tester, '3 × 4 =', at: today, title: 'Roof');
      final other = await banked(tester, '5 × 5 =', at: today, title: 'Roof');
      final written = Completer<void>();
      await pumpPage(tester);
      await openRename(tester, id);
      await tester.enterText(field, 'Deck');
      database.writeGate = written.future;
      await tester.tap(save);
      await tester.pump();
      Navigator.of(tester.element(field)).pop();
      await tester.pumpAndSettle();
      await openRename(tester, sameRow ? id : other);
      await tester.enterText(field, 'Deck');

      database.writeError = StateError('disk full');
      written.complete();
      await waitFor(tester, renameEnded);

      expect(alert, findsNothing);
      expect(inField('Deck'), findsOneWidget);
      expect(find.text(l10n.calculationsRenameFailedLateBody), findsOneWidget);
    });
  }

  testWidgets('a name refused after its sheet was closed is said on the '
      'page, with no word of a Save key', (tester) async {
    final id = await banked(tester, '3 × 4 =', at: today);
    final written = Completer<void>();
    await pumpPage(tester);
    await openRename(tester, id);
    await tester.enterText(field, 'Deck');
    database.writeGate = written.future;
    await tester.tap(save);
    await tester.pump();
    Navigator.of(tester.element(field)).pop();
    await tester.pumpAndSettle();

    database.writeError = StateError('disk full');
    written.complete();
    await waitFor(tester, renameEnded);

    expect(find.text(l10n.calculationsRenameFailedTitle), findsOneWidget);
    expect(find.text(l10n.calculationsRenameFailedLateBody), findsOneWidget);
    expect(find.text(l10n.calculationsRenameFailedBody), findsNothing);
    expect(rowReading(id, '12'), findsOneWidget);
  });

  testWidgets('a name refused while its sheet is closing is said on the '
      'page', (tester) async {
    final id = await banked(tester, '3 × 4 =', at: today);
    final written = Completer<void>();
    await pumpPage(tester);
    await openRename(tester, id);
    await tester.enterText(field, 'Deck');
    database.writeGate = written.future;
    await tester.tap(save);
    await tester.pump();
    Navigator.of(tester.element(field)).pop();
    await tester.pump();
    expect(field, findsOneWidget);

    database.writeError = StateError('disk full');
    written.complete();
    await waitFor(tester, renameEnded);

    expect(alert, findsNothing);
    expect(find.text(l10n.calculationsRenameFailedLateBody), findsOneWidget);
    expect(
      tester.takeAnnouncements().map((said) => said.message),
      isNot(contains(l10n.calculationsRenameFailedBody)),
    );
  });

  testWidgets('a name refused after the next Save, of an empty name, '
      'still shows the Alert', (tester) async {
    final id = await banked(tester, '3 × 4 =', at: today);
    final written = Completer<void>();
    await pumpPage(tester);
    await openRename(tester, id);
    await tester.enterText(field, 'Deck');
    database.writeGate = written.future;
    await tester.tap(save);
    await tester.pump();
    await tester.enterText(field, '');
    await tapUntil(tester, save, renameEnded);
    expect(inField(l10n.calculationsRenameEmptyName), findsOneWidget);
    expect(alert, findsNothing);

    database.writeError = StateError('disk full');
    written.complete();
    await waitFor(tester, renameEnded);

    expect(alert, findsOneWidget);
    expect(rowReading(id, '12'), findsOneWidget);
  });
}
