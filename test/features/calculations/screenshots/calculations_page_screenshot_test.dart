import 'package:construculator/features/calculations/calculations_module.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_actions_sheet.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_rename_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../libraries/calculation/helpers/fake_calculation_sessions_database.dart';
import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/screenshot/font_loader.dart';
import '../helpers/calculation_sessions_test_module.dart';

void main() {
  const size = Size(390, 844);
  const ratio = 1.0;
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime(2026, 11, 25, 12);
  final yesterday = DateTime(2026, 11, 24, 12);
  final lastMonth = DateTime(2026, 10, 3, 12);
  final database = FakeCalculationSessionsDatabase();
  final supabase = FakeSupabaseWrapper(clock: FakeClockImpl(today));
  final clock = FakeClockImpl(today);
  final l10n = AppLocalizationsEn();
  late CalculationSessionRepository repository;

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

  setUp(() async {
    CoreToast.disableTimers();
    await loadAppFontsAll();
    database.tables.clear();
    database.releaseWriteLock();
    database.readError = null;
    database.writeError = null;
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

  Future<void> pumpPage(WidgetTester tester, ThemeData theme) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: CalculationsModule.page()),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  screenshotThemeGroups('CalculationsPage Screenshot Tests', (theme, suffix) {
    testWidgets('renders the sessions by day', (tester) async {
      await banked(tester, '3 × 4 =', at: lastMonth, title: 'Deck joists');
      await banked(tester, '1 2 ft', at: yesterday);
      await banked(tester, '2 + 2 =', at: yesterday);
      await banked(
        tester,
        '7 +',
        at: today.subtract(const Duration(hours: 3)),
        title: 'Kitchen and hallway drywall, both walls and the ceiling',
      );
      await banked(
        tester,
        '[Length] 2 2 ft [Width] 1 8 ft 8 in',
        at: today.subtract(const Duration(hours: 2)),
      );
      await banked(
        tester,
        '1 2 × 5 +',
        at: today.subtract(const Duration(hours: 1)),
      );
      await banked(tester, '5 × 5 =', at: today);
      await pumpPage(tester, theme);

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_by_day$suffix.png',
        ),
      );
    });

    testWidgets('renders a search nothing matches', (tester) async {
      await banked(tester, '3 × 4 =', at: today, title: 'Deck joists');
      await pumpPage(tester, theme);
      await tester.enterText(find.byKey(CoreSearchBox.textFieldKey), 'plywood');
      await tester.pump();

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_search_no_match$suffix.png',
        ),
      );
    });

    Future<void> openActions(WidgetTester tester) async {
      final id = await banked(
        tester,
        '3 × 4 =',
        at: today,
        title: 'Deck joists',
      );
      await pumpPage(tester, theme);
      await tester.longPress(find.byKey(Key('calculation_session_$id')));
      await tester.pumpAndSettle();
    }

    testWidgets('renders the actions of a row', (tester) async {
      await openActions(tester);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_row_actions$suffix.png',
        ),
      );
    });

    testWidgets('renders a row swiped halfway to delete', (tester) async {
      final id = await banked(
        tester,
        '3 × 4 =',
        at: today,
        title: 'Deck joists',
      );
      await pumpPage(tester, theme);
      final swipe = await tester.startGesture(
        tester.getCenter(find.byKey(Key('calculation_session_$id'))),
      );
      await swipe.moveBy(const Offset(-20, 0));
      await swipe.moveBy(const Offset(-120, 0));
      await tester.pump();

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_swipe_to_delete$suffix.png',
        ),
      );
      await swipe.cancel();
    });

    testWidgets('renders the delete question', (tester) async {
      await openActions(tester);
      await tester.tap(find.byKey(CalculationSessionActionsSheet.deleteKey));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_delete_question$suffix.png',
        ),
      );
    });

    testWidgets('renders the rename sheet with an empty name refused', (
      tester,
    ) async {
      await openActions(tester);
      await tester.tap(find.byKey(CalculationSessionActionsSheet.renameKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(CalculationSessionRenameSheet.fieldKey),
        ' ',
      );
      await tester.tap(find.byKey(CalculationSessionRenameSheet.saveKey));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_rename_refused$suffix.png',
        ),
      );
    });

    Future<void> tapUntilShown(
      WidgetTester tester,
      Finder button,
      Finder alert,
    ) async {
      await tester.tap(button);
      for (var round = 0; round < 20 && !tester.any(alert); round++) {
        await tester.pump();
        await tester.runAsync(() async {});
      }
      await tester.pumpAndSettle();
      expect(alert, findsOneWidget);
    }

    testWidgets('renders the Alert of a name the store refused', (
      tester,
    ) async {
      await openActions(tester);
      await tester.tap(find.byKey(CalculationSessionActionsSheet.renameKey));
      await tester.pumpAndSettle();
      database.writeError = StateError('disk full');
      await tester.enterText(
        find.byKey(CalculationSessionRenameSheet.fieldKey),
        'Deck',
      );
      await tapUntilShown(
        tester,
        find.byKey(CalculationSessionRenameSheet.saveKey),
        find.text(l10n.calculationsRenameFailedTitle),
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_rename_failed$suffix.png',
        ),
      );
    });

    testWidgets('renders the Alert of a delete the store refused', (
      tester,
    ) async {
      await openActions(tester);
      await tester.tap(find.byKey(CalculationSessionActionsSheet.deleteKey));
      await tester.pumpAndSettle();
      database.writeError = StateError('disk full');
      await tapUntilShown(
        tester,
        find.byKey(ConfirmationDialog.secondaryButtonKey),
        find.text(l10n.calculationsDeleteFailed('Deck joists')),
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_delete_failed$suffix.png',
        ),
      );
    });

    testWidgets('renders the empty state', (tester) async {
      await pumpPage(tester, theme);

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_empty$suffix.png',
        ),
      );
    });

    testWidgets('renders the load-failed message with no list', (tester) async {
      database.readError = StateError('disk gone');
      await pumpPage(tester, theme);

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_error$suffix.png',
        ),
      );
    });

    testWidgets('renders the load-failed message over the last list', (
      tester,
    ) async {
      await banked(tester, '2 + 2 =', at: yesterday);
      await banked(tester, '5 × 5 =', at: today);
      await pumpPage(tester, theme);
      database.readError = StateError('disk gone');
      database.notifyChanged('calculator_sessions');
      await tester.pump();
      await tester.pump();

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/calculations_page/${size.width}x${size.height}/calculations_page_stale_error$suffix.png',
        ),
      );
    });
  });
}
