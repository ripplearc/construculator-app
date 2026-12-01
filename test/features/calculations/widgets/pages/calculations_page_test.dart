import 'dart:async';

import 'package:construculator/features/calculations/calculations_module.dart';
import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/features/calculations/presentation/pages/calculations_page.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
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

void main() {
  final today = DateTime(2026, 11, 25, 12);
  final yesterday = DateTime(2026, 11, 24, 12);
  final lastMonth = DateTime(2026, 10, 3, 12);
  final database = FakeCalculationSessionsDatabase();
  final supabase = FakeSupabaseWrapper(clock: FakeClockImpl(today));
  final clock = FakeClockImpl(today);
  final l10n = AppLocalizationsEn();
  late CalculationSessionRepository repository;
  late FakeAppRouter router;

  // Banking runs the fake store's write chain, which a widget test's fake
  // clock would never drive to its end.
  Future<String> banked(
    WidgetTester tester,
    String keys, {
    required DateTime at,
    String? title,
  }) async {
    clock.set(at);
    final result = await tester.runAsync(
      () => repository.bankSession(typedTape(keys), title: title),
    );
    return switch (result) {
      final banked? => banked.fold(
        (failure) => throw StateError('$failure'),
        (session) => session.id,
      ),
      null => throw StateError('the bank did not finish'),
    };
  }

  Finder rowReading(String id, String text) => find.descendant(
    of: find.byKey(Key('calculation_session_$id')),
    matching: find.text(text),
  );

  setUp(() {
    database.tables.clear();
    database.readError = null;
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
    repository = Modular.get<CalculationSessionRepository>();
    router = Modular.get<AppRouter>() as FakeAppRouter..reset();
  });

  tearDown(() {
    Modular.destroy();
  });

  tearDownAll(() async {
    await database.closeChanges();
    supabase.dispose();
  });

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
  });
}
