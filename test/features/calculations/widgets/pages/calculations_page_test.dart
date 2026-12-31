import 'dart:async';

import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/features/calculations/presentation/pages/calculations_page.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_actions_sheet.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_rename_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/calculator_routes.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../libraries/calculation/helpers/fake_calculation_sessions_database.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../helpers/calculation_sessions_test_module.dart';
import '../../helpers/calculations_page_actions.dart';

void main() {
  final today = DateTime(2026, 11, 25, 12);
  final yesterday = DateTime(2026, 11, 24, 12);
  final lastMonth = DateTime(2026, 10, 3, 12);
  final database = FakeCalculationSessionsDatabase();
  final supabase = FakeSupabaseWrapper(clock: FakeClockImpl(today));
  final clock = FakeClockImpl(today);
  final l10n = AppLocalizationsEn();
  late FakeAppRouter router;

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
    router = Modular.get<AppRouter>() as FakeAppRouter..reset();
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

  group('CalculationsPage', () {
    testWidgets('says the phone holds no session yet', (tester) async {
      await pumpPage(tester);

      expect(find.byKey(const Key('calculations_empty')), findsOneWidget);
      expect(find.text(l10n.calculationsEmptyTitle), findsOneWidget);
      expect(find.text(l10n.calculationsEmptyBody), findsOneWidget);
      expect(find.byKey(const Key('calculations_list')), findsNothing);
    });

    testWidgets(
      'lists the sessions under Today and the date of every earlier day, '
      'yesterday included, each row reading its result',
      (tester) async {
        final lastMonthId = await banked(tester, '3 × 4 =', at: lastMonth);
        final yesterdayId = await banked(tester, '2 + 2 =', at: yesterday);
        final todayId = await banked(tester, '5 × 5 =', at: today);
        await pumpPage(tester);

        expect(find.text(l10n.calculationsDayToday), findsOneWidget);
        expect(find.text('Nov 24, 2026'), findsOneWidget);
        expect(find.text('Oct 3, 2026'), findsOneWidget);
        expect(find.text('Yesterday'), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('calculations_day_2026-11-25')),
            matching: find.byKey(Key('calculation_session_$todayId')),
          ),
          findsOneWidget,
        );
        expect(rowReading(todayId, '25'), findsOneWidget);
        expect(rowReading(yesterdayId, '4'), findsOneWidget);
        expect(rowReading(lastMonthId, '12'), findsOneWidget);
      },
    );

    testWidgets('a session with a title reads the title alone', (tester) async {
      final id = await banked(tester, '3 × 4 =', at: today, title: 'Deck');
      await pumpPage(tester);

      expect(rowReading(id, 'Deck'), findsOneWidget);
      expect(rowReading(id, '12'), findsNothing);
      expect(rowReading(id, l10n.calculationsSessionNotFinished), findsNothing);
    });

    testWidgets(
      'a session banked without a result reads the tape as typed beside '
      'Not finished, and keeps Not finished once it has a title',
      (tester) async {
        final openId = await banked(
          tester,
          '1 2 × 5 +',
          at: today.subtract(const Duration(hours: 1)),
        );
        final namedId = await banked(tester, '7 +', at: today, title: 'Fence');
        await pumpPage(tester);

        expect(rowReading(openId, '12 × 5 +'), findsOneWidget);
        expect(
          rowReading(openId, l10n.calculationsSessionNotFinished),
          findsOneWidget,
        );
        expect(rowReading(namedId, 'Fence'), findsOneWidget);
        expect(
          rowReading(namedId, l10n.calculationsSessionNotFinished),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'an unfinished session with no title whose tape cannot be read reads '
      'Not finished alone',
      (tester) async {
        final id = await banked(tester, '7 +', at: today);
        database.tables.remove('calculator_tapes');
        await pumpPage(tester);

        expect(
          rowReading(id, l10n.calculationsSessionNotFinished),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a tape banked while the tab is open joins the list without a restart',
      (tester) async {
        await pumpPage(tester);
        expect(find.byKey(const Key('calculations_empty')), findsOneWidget);

        final id = await banked(tester, '3 × 4 =', at: today);
        await tester.pump();
        await tester.pump();

        expect(find.byKey(Key('calculation_session_$id')), findsOneWidget);
        expect(find.byKey(const Key('calculations_empty')), findsNothing);
      },
    );

    testWidgets('a tap on a row pushes the calculator route with the session '
        'id', (tester) async {
      final id = await banked(tester, '3 × 4 =', at: today);
      await pumpPage(tester);

      await tester.tap(find.byKey(Key('calculation_session_$id')));
      await tester.pump();

      expect(router.navigationHistory, [RouteCall(calculatorBaseRoute, id)]);
      final bloc = BlocProvider.of<CalculationSessionsBloc>(
        tester.element(find.byType(CalculationsPage)),
      );
      expect(bloc.state, isA<CalculationSessionsLoaded>());
    });

    testWidgets(
      'a second tap while the calculator route a row pushed is still open '
      'pushes nothing; once it is left a tap pushes it again',
      (tester) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);
        final open = router.pushNamedCompleter = Completer<void>();
        final row = find.byKey(Key('calculation_session_$id'));

        await tester.tap(row);
        await tester.pump();
        await tester.tap(row);
        await tester.pump();
        expect(router.navigationHistory, [RouteCall(calculatorBaseRoute, id)]);

        router.pushNamedCompleter = null;
        open.complete();
        await tester.pump();
        await tester.tap(row);
        await tester.pump();

        expect(router.navigationHistory, [
          RouteCall(calculatorBaseRoute, id),
          RouteCall(calculatorBaseRoute, id),
        ]);
      },
    );

    testWidgets('says when the sessions cannot be loaded', (tester) async {
      database.readError = StateError('disk gone');
      await pumpPage(tester);

      expect(find.byKey(const Key('calculations_error')), findsOneWidget);
      expect(find.text(l10n.calculationsLoadError), findsOneWidget);
    });

    testWidgets(
      'a load that fails after a list was shown keeps the list under the '
      'load-failed message',
      (tester) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);
        expect(find.text(l10n.calculationsLoadError), findsNothing);

        database.readError = StateError('disk gone');
        database.notifyChanged('calculator_sessions');
        await tester.pump();
        await tester.pump();

        expect(
          find.byKey(const Key('calculations_stale_error')),
          findsOneWidget,
        );
        expect(find.text(l10n.calculationsLoadError), findsOneWidget);
        expect(rowReading(id, '12'), findsOneWidget);
      },
    );

    testWidgets('shows the loading indicator before the first list', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: createTestTheme(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BlocProvider<CalculationSessionsBloc>(
            create: (_) => Modular.get<CalculationSessionsBloc>(),
            child: CalculationsPage(router: router),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('calculations_loading')), findsOneWidget);
    });

    group('search', () {
      testWidgets('the search field is not shown while the phone holds no '
          'session', (tester) async {
        await pumpPage(tester);

        expect(find.byKey(const Key('calculations_search')), findsNothing);
      });

      testWidgets(
        'typing lists only the matching sessions and says when nothing '
        'matches; clearing brings the whole list back',
        (tester) async {
          final deck = await banked(
            tester,
            '3 × 4 =',
            at: yesterday,
            title: 'Deck joists',
          );
          final room = await banked(tester, '5 × 5 =', at: today);
          await pumpPage(tester);
          expect(find.text(l10n.calculationsSearchHint), findsOneWidget);

          await tester.enterText(
            find.byKey(CoreSearchBox.textFieldKey),
            'joist',
          );
          await tester.pump();

          expect(find.byKey(Key('calculation_session_$deck')), findsOneWidget);
          expect(find.byKey(Key('calculation_session_$room')), findsNothing);
          expect(find.text(l10n.calculationsDayToday), findsNothing);

          await tester.enterText(
            find.byKey(CoreSearchBox.textFieldKey),
            'plywood',
          );
          await tester.pump();

          expect(
            find.byKey(const Key('calculations_no_match')),
            findsOneWidget,
          );
          expect(
            find.text(l10n.calculationsSearchNoMatch('plywood')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('calculations_list')), findsNothing);
          expect(find.byKey(const Key('calculations_search')), findsOneWidget);

          await tester.tap(find.byKey(CoreSearchBox.clearButtonKey));
          await tester.pump();

          expect(find.byKey(Key('calculation_session_$deck')), findsOneWidget);
          expect(find.byKey(Key('calculation_session_$room')), findsOneWidget);
          expect(find.byKey(const Key('calculations_no_match')), findsNothing);
        },
      );

      test('reads as decision tree row 612 says', () {
        expect(l10n.calculationsSearchHint, 'Search calculations');
        expect(
          l10n.calculationsSearchNoMatch('plywood'),
          'No calculations match "plywood"',
        );
      });

      testWidgets('typing "drywall" lists only the session whose title '
          'mentions it', (tester) async {
        final ceiling = await banked(
          tester,
          '3 × 4 =',
          at: yesterday,
          title: 'Drywall ceiling',
        );
        final room = await banked(tester, '5 × 5 =', at: today);
        await pumpPage(tester);

        await tester.enterText(
          find.byKey(CoreSearchBox.textFieldKey),
          'drywall',
        );
        await tester.pump();

        expect(rowReading(ceiling, 'Drywall ceiling'), findsOneWidget);
        expect(find.byKey(Key('calculation_session_$room')), findsNothing);
      });

      testWidgets(
        'a search typed after the load failed filters the last list, says '
        'when nothing matches and keeps the load-failed message',
        (tester) async {
          final deck = await banked(
            tester,
            '3 × 4 =',
            at: yesterday,
            title: 'Deck joists',
          );
          final room = await banked(tester, '5 × 5 =', at: today);
          await pumpPage(tester);
          database.readError = StateError('disk gone');
          database.notifyChanged('calculator_sessions');
          await tester.pump();
          await tester.pump();

          await tester.enterText(
            find.byKey(CoreSearchBox.textFieldKey),
            'joist',
          );
          await tester.pump();

          expect(find.byKey(Key('calculation_session_$deck')), findsOneWidget);
          expect(find.byKey(Key('calculation_session_$room')), findsNothing);
          expect(find.text(l10n.calculationsLoadError), findsOneWidget);

          await tester.enterText(
            find.byKey(CoreSearchBox.textFieldKey),
            'plywood',
          );
          await tester.pump();

          expect(
            find.byKey(const Key('calculations_no_match')),
            findsOneWidget,
          );
          expect(find.text(l10n.calculationsLoadError), findsOneWidget);
        },
      );

      testWidgets('a long search nothing matches does not overflow a small '
          'screen', (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 240));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);

        await tester.enterText(
          find.byKey(CoreSearchBox.textFieldKey),
          'plywood ' * 40,
        );
        await tester.pump();

        expect(find.byKey(const Key('calculations_no_match')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the field and the no-match line fit 320 px at text scale '
          '2.0', (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);

        await tester.enterText(
          find.byKey(CoreSearchBox.textFieldKey),
          'plywood',
        );
        await tester.pump();

        expect(
          find.text(l10n.calculationsSearchNoMatch('plywood')).hitTestable(),
          findsOneWidget,
        );
        expect(
          find.byKey(CoreSearchBox.textFieldKey).hitTestable(),
          findsOneWidget,
        );
        expect(
          find.byKey(CoreSearchBox.clearButtonKey).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    });

    group('rename', () {
      final field = find.byKey(CalculationSessionRenameSheet.fieldKey);
      final save = find.byKey(CalculationSessionRenameSheet.saveKey);
      Finder inField(String text) =>
          find.descendant(of: field, matching: find.text(text));

      testWidgets(
        'the rename sheet starts with the name on the row, and Save renames '
        'the row and closes the sheet',
        (tester) async {
          final id = await banked(tester, '3 × 4 =', at: today);
          await pumpPage(tester);
          await openRename(tester, id);

          expect(find.text(l10n.calculationsRenameTitle), findsOneWidget);
          expect(inField(l10n.calculationsRenameLabel), findsOneWidget);
          expect(find.text(l10n.calculationsRenameSave), findsOneWidget);
          expect(inField('12'), findsOneWidget);
          await tester.enterText(field, 'Deck joists');
          await tapUntil(tester, save, renameEnded);

          expect(field, findsNothing);
          expect(rowReading(id, 'Deck joists'), findsOneWidget);
          expect(rowReading(id, '12'), findsNothing);
        },
      );

      testWidgets(
        'the field starts empty for a row that reads Not finished alone',
        (tester) async {
          final id = await banked(tester, '7 +', at: today);
          database.tables.remove('calculator_tapes');
          await pumpPage(tester);
          await openRename(tester, id);

          expect(inField(''), findsOneWidget);
          expect(inField(l10n.calculationsSessionNotFinished), findsNothing);
        },
      );

      testWidgets('Save with an empty name keeps the sheet open and says so '
          'under the field, until the next keystroke', (tester) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);
        await openRename(tester, id);

        await tester.enterText(field, '   ');
        await tester.tap(save);
        await tester.pump();

        expect(inField(l10n.calculationsRenameEmptyName), findsOneWidget);

        await tester.enterText(field, 'D');
        await tester.pump();

        expect(find.text(l10n.calculationsRenameEmptyName), findsNothing);
      });

      test('reads as decision tree row 612 says', () {
        expect(
          [
            l10n.calculationsRenameTitle,
            l10n.calculationsRenameLabel,
            l10n.calculationsRenameSave,
            l10n.calculationsRenameEmptyName,
            l10n.calculationsRenameFailedTitle,
            l10n.calculationsRenameFailedBody,
            l10n.calculationsRenameFailedLateBody,
          ],
          [
            'Rename calculation',
            'Name',
            'Save',
            'Type a name.',
            'Name not saved',
            'The new name was not saved. Tap Save to try again.',
            'The name was not saved. Try again.',
          ],
        );
      });

      testWidgets('Save with the name left as it was closes the sheet', (
        tester,
      ) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);
        await openRename(tester, id);

        await tapUntil(tester, save, renameEnded);

        expect(field, findsNothing);
        expect(rowReading(id, '12'), findsOneWidget);
      });

      testWidgets('a very long name typed is saved whole and its row does not '
          'overflow', (tester) async {
        final longName = 'Kitchen and hallway drywall ' * 9;
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);
        await openRename(tester, id);

        await tester.enterText(field, longName);
        await tapUntil(tester, save, renameEnded);

        expect(field, findsNothing);
        expect(rowReading(id, longName.trim()), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the refused empty name and Save fit 320 px at text scale '
          '2.0', (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);
        await openRename(tester, id);

        await tester.enterText(field, '');
        await tester.tap(save);
        await tester.pump();

        expect(
          inField(l10n.calculationsRenameEmptyName).hitTestable(),
          findsOneWidget,
        );
        expect(save.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      for (final (reopened, sameRow) in [
        ('another row', false),
        ('the same row', true),
      ]) {
        testWidgets(
          'a name saved late leaves the sheet of $reopened open, with '
          'what was typed in it',
          (tester) async {
            final id = await banked(tester, '3 × 4 =', at: today);
            final other = await banked(tester, '5 × 5 =', at: today);
            final written = Completer<void>();
            await pumpPage(tester);
            await openRename(tester, id);
            await tester.enterText(field, 'Deck');
            database.writeGate = written.future;
            await tester.tap(save);
            await tester.pump();
            Navigator.of(tester.element(field)).pop();
            await tester.pumpAndSettle();
            expect(field, findsNothing);

            await openRename(tester, sameRow ? id : other);
            await tester.enterText(field, 'Fence');
            written.complete();
            await waitFor(tester, renameEnded);

            expect(rowReading(id, 'Deck'), findsOneWidget);
            expect(inField('Fence'), findsOneWidget);
          },
        );
      }

      // Saves 'Deck' for the first row, closes its sheet while the store
      // writes, opens the sheet of [secondRow] and saves [secondName] there.
      Future<void> saveOverASlowSave(
        WidgetTester tester, {
        required String firstRow,
        required String secondRow,
        required String secondName,
        required Completer<void> firstWrite,
        required Completer<void> secondWrite,
      }) async {
        await pumpPage(tester);
        await openRename(tester, firstRow);
        await tester.enterText(field, 'Deck');
        database.writeGate = firstWrite.future;
        await tester.tap(save);
        await tester.pump();
        Navigator.of(tester.element(field)).pop();
        await tester.pumpAndSettle();
        await openRename(tester, secondRow);
        await tester.enterText(field, secondName);
        database.writeGate = secondWrite.future;
        await tester.tap(save);
        await tester.pump();
      }

      for (final (reopened, sameRow, secondName) in [
        ('another row', false, 'Fence'),
        ('the same row', true, 'Fence'),
        ('the same row and the same name', true, 'Deck'),
      ]) {
        testWidgets('a second save, of $reopened, closes its sheet when it '
            'ends itself, not when the first one ends', (tester) async {
          final id = await banked(tester, '3 × 4 =', at: today);
          final other = await banked(tester, '5 × 5 =', at: today);
          final secondRow = sameRow ? id : other;
          final firstWrite = Completer<void>();
          final secondWrite = Completer<void>();
          await saveOverASlowSave(
            tester,
            firstRow: id,
            secondRow: secondRow,
            secondName: secondName,
            firstWrite: firstWrite,
            secondWrite: secondWrite,
          );

          firstWrite.complete();
          await waitFor(tester, renameEnded);
          expect(inField(secondName), findsOneWidget);

          secondWrite.complete();
          await waitFor(tester, renameEnded);
          expect(field, findsNothing);
          expect(rowReading(secondRow, secondName), findsOneWidget);
        });
      }

      testWidgets('a second save of the same row that the store refuses keeps '
          'its sheet open and says so in a red Alert', (tester) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        final firstWrite = Completer<void>();
        final secondWrite = Completer<void>();
        await saveOverASlowSave(
          tester,
          firstRow: id,
          secondRow: id,
          secondName: 'Fence',
          firstWrite: firstWrite,
          secondWrite: secondWrite,
        );
        firstWrite.complete();
        await waitFor(tester, renameEnded);

        database.writeError = StateError('disk full');
        secondWrite.complete();
        await waitFor(tester, renameEnded);

        expect(find.text(l10n.calculationsRenameFailedTitle), findsOneWidget);
        expect(inField('Fence'), findsOneWidget);
        expect(rowReading(id, 'Deck'), findsOneWidget);
      });

      testWidgets('Save tapped twice closes the sheet when the store refuses '
          'the first save and takes the second', (tester) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        final firstWrite = Completer<void>();
        final secondWrite = Completer<void>();
        await pumpPage(tester);
        await openRename(tester, id);
        await tester.enterText(field, 'Deck');
        database.writeGate = firstWrite.future;
        await tester.tap(save);
        await tester.pump();
        database.writeGate = secondWrite.future;
        await tester.tap(save);
        await tester.pump();

        database.writeError = StateError('disk full');
        firstWrite.complete();
        await waitFor(tester, renameEnded);
        expect(inField('Deck'), findsOneWidget);
        expect(find.text(l10n.calculationsRenameFailedTitle), findsNothing);

        database.writeError = null;
        secondWrite.complete();
        await waitFor(tester, renameEnded);
        expect(field, findsNothing);
        expect(rowReading(id, 'Deck'), findsOneWidget);
      });

      testWidgets('a save that ends while its sheet is closing leaves the page '
          'open', (tester) async {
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
        written.complete();
        await waitFor(tester, renameEnded);

        expect(field, findsNothing);
        expect(rowReading(id, 'Deck'), findsOneWidget);
      });

      testWidgets('Save tapped twice closes the sheet and leaves the page '
          'open', (tester) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);
        await openRename(tester, id);
        await tester.enterText(field, 'Deck');

        var ended = 0;
        await tester.tap(save);
        await tapUntil(
          tester,
          save,
          (state) => renameEnded(state) && ++ended == 2,
        );

        expect(field, findsNothing);
        expect(rowReading(id, 'Deck'), findsOneWidget);
      });
    });

    group('delete', () {
      final delete = find.byKey(ConfirmationDialog.secondaryButtonKey);
      final cancel = find.byKey(ConfirmationDialog.primaryButtonKey);

      Finder onButton(Finder button, String label) =>
          find.descendant(of: button, matching: find.text(label));

      Future<void> askByLongPress(WidgetTester tester, String id) async {
        await openActions(tester, id);
        await tester.tap(find.byKey(CalculationSessionActionsSheet.deleteKey));
        await tester.pumpAndSettle();
      }

      Future<void> askBySwipe(WidgetTester tester, String id) async {
        await tester.fling(
          find.byKey(Key('calculation_session_$id')),
          const Offset(-400, 0),
          1000,
        );
        await tester.pumpAndSettle();
      }

      // Gives a write asked by mistake the rounds it needs to reach the
      // store, so that a kept row proves nothing was deleted.
      Future<void> letTheStoreWrite(WidgetTester tester) async {
        for (var round = 0; round < 20; round++) {
          await tester.pump();
          await tester.runAsync(() async {});
        }
        await tester.pumpAndSettle();
      }

      void expectTheQuestion(String name) {
        expect(find.text(l10n.calculationsDeleteTitle(name)), findsOneWidget);
        expect(find.text(l10n.calculationsDeleteBody), findsOneWidget);
        expect(onButton(delete, l10n.calculationsDeleteAction), findsOneWidget);
        expect(onButton(cancel, l10n.calculationsDeleteCancel), findsOneWidget);
      }

      test('reads as decision tree row 612 says', () {
        expect(
          [
            l10n.calculationsRenameAction,
            l10n.calculationsDeleteAction,
            l10n.calculationsDeleteCancel,
            l10n.calculationsDeleteTitle('Deck'),
            l10n.calculationsDeleteBody,
            l10n.calculationsDeleteFailed('Deck'),
            l10n.calculationsDeleteSemanticLabel('Deck'),
          ],
          [
            'Rename',
            'Delete',
            'Cancel',
            'Delete "Deck"?',
            'It is deleted from this phone.',
            '"Deck" was not deleted. Try again.',
            'Delete Deck',
          ],
        );
      });

      testWidgets('a long press on a row opens Rename and Delete under what '
          'the row reads', (tester) async {
        final id = await banked(tester, '3 × 4 =', at: today, title: 'Deck');
        await pumpPage(tester);

        await openActions(tester, id);

        final sheet = find.byType(CalculationSessionActionsSheet);
        for (final text in [
          'Deck',
          l10n.calculationsRenameAction,
          l10n.calculationsDeleteAction,
        ]) {
          expect(
            find.descendant(of: sheet, matching: find.text(text)),
            findsOneWidget,
          );
        }
      });

      for (final (way, close) in [
        (
          'a tap outside',
          (WidgetTester tester) => tester.tapAt(const Offset(10, 10)),
        ),
        (
          'a swipe down',
          (WidgetTester tester) => tester.fling(
            find.byType(CalculationSessionActionsSheet),
            const Offset(0, 400),
            2000,
          ),
        ),
      ]) {
        testWidgets('the actions closed by $way ask nothing and change '
            'nothing', (tester) async {
          final id = await banked(tester, '3 × 4 =', at: today, title: 'Deck');
          await pumpPage(tester);
          await openActions(tester, id);
          expect(find.byType(CalculationSessionActionsSheet), findsOneWidget);

          await close(tester);
          await letTheStoreWrite(tester);

          expect(find.byType(CalculationSessionActionsSheet), findsNothing);
          expect(find.byType(CalculationSessionRenameSheet), findsNothing);
          expect(find.byType(ConfirmationDialog), findsNothing);
          expect(rowReading(id, 'Deck').hitTestable(), findsOneWidget);
          expect(database.tables['calculator_sessions'], [
            containsPair('title', 'Deck'),
          ]);
        });
      }

      for (final (action, key) in [
        ('Rename', CalculationSessionActionsSheet.renameKey),
        ('Delete', CalculationSessionActionsSheet.deleteKey),
      ]) {
        testWidgets('$action on a session that left the list while its actions '
            'were open closes them and opens nothing', (tester) async {
          final below = await banked(tester, '5 × 5 =', at: today);
          final id = await banked(tester, '3 × 4 =', at: today, title: 'Deck');
          final above = await banked(tester, '1 + 2 =', at: today);
          await pumpPage(tester);
          await openActions(tester, id);

          await tester.runAsync(() async {
            final deleted = await Modular.get<CalculationSessionRepository>()
                .deleteSession(id);
            expect(deleted.isRight(), isTrue);
          });
          await letTheStoreWrite(tester);
          expect(find.byKey(Key('calculation_session_$id')), findsNothing);
          await tester.tap(find.byKey(key));
          await letTheStoreWrite(tester);

          expect(tester.takeException(), isNull);
          expect(find.byType(CalculationSessionActionsSheet), findsNothing);
          expect(find.byType(CalculationSessionRenameSheet), findsNothing);
          expect(find.byType(ConfirmationDialog), findsNothing);
          expect(rowReading(above, '3').hitTestable(), findsOneWidget);
          expect(rowReading(below, '25').hitTestable(), findsOneWidget);
        });
      }

      for (final (place, day) in [
        ('in its section', yesterday),
        ('in a section of its own', today),
      ]) {
        testWidgets('Rename still renames the row whose actions are open when '
            'the row above it, $place, leaves the list', (tester) async {
          final id = await banked(tester, '3 × 4 =', at: yesterday);
          final above = await banked(tester, '1 + 2 =', at: day);
          await pumpPage(tester);
          await openActions(tester, id);

          await tester.runAsync(() async {
            final deleted = await Modular.get<CalculationSessionRepository>()
                .deleteSession(above);
            expect(deleted.isRight(), isTrue);
          });
          await letTheStoreWrite(tester);
          expect(find.byKey(Key('calculation_session_$above')), findsNothing);
          await tester.tap(
            find.byKey(CalculationSessionActionsSheet.renameKey),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(CalculationSessionRenameSheet.fieldKey),
            'Deck',
          );
          await tapUntil(
            tester,
            find.byKey(CalculationSessionRenameSheet.saveKey),
            (state) => state is CalculationSessionsRenameEnded,
          );

          expect(rowReading(id, 'Deck').hitTestable(), findsOneWidget);
        });
      }

      testWidgets('a renamed session is asked about, and deleted, by its new '
          'name', (tester) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);
        await openActions(tester, id);
        await tester.tap(find.byKey(CalculationSessionActionsSheet.renameKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(CalculationSessionRenameSheet.fieldKey),
          'Deck',
        );
        await tapUntil(
          tester,
          find.byKey(CalculationSessionRenameSheet.saveKey),
          (state) => state is CalculationSessionsRenameEnded,
        );

        await askByLongPress(tester, id);
        expectTheQuestion('Deck');
        await tapUntil(
          tester,
          delete,
          (state) => state == const CalculationSessionsLoaded([]),
        );

        expect(find.byKey(const Key('calculations_empty')), findsOneWidget);
        expect(database.tables['calculator_sessions'], isEmpty);
      });

      testWidgets('a delete under a search takes the row off it, keeps the '
          'search and says nothing else matches', (tester) async {
        final deck = await banked(
          tester,
          '3 × 4 =',
          at: today,
          title: 'Deck joists',
        );
        final room = await banked(tester, '5 × 5 =', at: today);
        await pumpPage(tester);
        await tester.enterText(find.byKey(CoreSearchBox.textFieldKey), 'deck');
        await tester.pump();

        await askBySwipe(tester, deck);
        await tapUntil(
          tester,
          delete,
          (state) =>
              state == const CalculationSessionsLoaded([], query: 'deck'),
        );

        expect(
          find.text(l10n.calculationsSearchNoMatch('deck')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(CoreSearchBox.clearButtonKey));
        await tester.pump();
        expect(rowReading(room, '25').hitTestable(), findsOneWidget);
        expect(find.byKey(Key('calculation_session_$deck')), findsNothing);
      });

      testWidgets('a very long name fits the actions, the question, the '
          'rename sheet and the Alert on a 320 px phone at text size 2.0', (
        tester,
      ) async {
        final name = List.filled(20, 'Deck joists').join(' ');
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final id = await banked(tester, '3 × 4 =', at: today, title: name);
        await pumpPage(tester);
        // The name wraps over more lines than the phone shows, so the row is
        // pressed near its top.
        final onTheRow =
            tester.getTopLeft(find.byKey(Key('calculation_session_$id'))) +
            const Offset(40, 40);

        await tester.longPressAt(onTheRow);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(CalculationSessionActionsSheet.deleteKey));
        await tester.pumpAndSettle();
        expect(find.text(l10n.calculationsDeleteTitle(name)), findsOneWidget);
        await tester.ensureVisible(cancel);
        await tester.pumpAndSettle();
        await tester.tap(cancel);
        await tester.pumpAndSettle();
        expect(find.byType(ConfirmationDialog), findsNothing);

        await tester.longPressAt(onTheRow);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(CalculationSessionActionsSheet.renameKey));
        await tester.pumpAndSettle();
        final save = find.byKey(CalculationSessionRenameSheet.saveKey);
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();

        expect(save.hitTestable(), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        database.writeError = StateError('disk full');
        await tester.longPressAt(onTheRow);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(CalculationSessionActionsSheet.deleteKey));
        await tester.pumpAndSettle();
        await tester.ensureVisible(delete);
        await tester.pumpAndSettle();
        await tapUntil(
          tester,
          delete,
          (state) => state is CalculationSessionsDeleteFailed,
        );

        expect(find.text(l10n.calculationsDeleteFailed(name)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      for (final (way, ask) in [
        ('a long press and Delete', askByLongPress),
        ('a swipe', askBySwipe),
      ]) {
        testWidgets('$way asks first; Cancel, or a tap outside, keeps the '
            'row', (tester) async {
          final id = await banked(tester, '3 × 4 =', at: today, title: 'Deck');
          await pumpPage(tester);

          await ask(tester, id);
          expectTheQuestion('Deck');
          await tester.tap(cancel);
          await letTheStoreWrite(tester);

          expect(find.text(l10n.calculationsDeleteTitle('Deck')), findsNothing);
          expect(rowReading(id, 'Deck').hitTestable(), findsOneWidget);

          await ask(tester, id);
          expectTheQuestion('Deck');
          await tester.tapAt(const Offset(10, 10));
          await letTheStoreWrite(tester);

          expect(find.text(l10n.calculationsDeleteTitle('Deck')), findsNothing);
          expect(rowReading(id, 'Deck').hitTestable(), findsOneWidget);
          expect(database.tables['calculator_sessions'], hasLength(1));
        });

        testWidgets('$way, then Delete, takes that session alone off the '
            'phone', (tester) async {
          final id = await banked(tester, '3 × 4 =', at: today);
          final twin = await banked(tester, '3 × 4 =', at: today);
          await pumpPage(tester);

          await ask(tester, id);
          expectTheQuestion('12');
          await tapUntil(
            tester,
            delete,
            (state) =>
                state is CalculationSessionsLoaded &&
                state.days.single.rows.length == 1,
          );

          expect(find.byKey(Key('calculation_session_$id')), findsNothing);
          expect(rowReading(twin, '12').hitTestable(), findsOneWidget);
          expect(database.tables['calculator_tapes'], [
            containsPair('session_id', twin),
          ]);
        });

        testWidgets('$way, then a delete the store refuses, keeps the row '
            'and says so in a red Alert', (tester) async {
          final id = await banked(tester, '1 2 × 5 +', at: today);
          await pumpPage(tester);
          database.writeError = StateError('disk full');

          await ask(tester, id);
          expectTheQuestion('12 × 5 +');
          await tapUntil(
            tester,
            delete,
            (state) => state is CalculationSessionsDeleteFailed,
          );

          expect(
            find.text(l10n.calculationsDeleteFailed('12 × 5 +')),
            findsOneWidget,
          );
          expect(rowReading(id, '12 × 5 +').hitTestable(), findsOneWidget);
        });
      }

      testWidgets('a swipe the other way asks nothing', (tester) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);

        await tester.fling(
          find.byKey(Key('calculation_session_$id')),
          const Offset(400, 0),
          1000,
        );
        await tester.pumpAndSettle();

        expect(delete, findsNothing);
        expect(rowReading(id, '12').hitTestable(), findsOneWidget);
      });

      testWidgets('deleting the last session shows the empty state', (
        tester,
      ) async {
        final id = await banked(tester, '3 × 4 =', at: today);
        await pumpPage(tester);

        await askBySwipe(tester, id);
        await tapUntil(
          tester,
          delete,
          (state) => state == const CalculationSessionsLoaded([]),
        );

        expect(find.byKey(const Key('calculations_empty')), findsOneWidget);
      });
    });
  });
}
