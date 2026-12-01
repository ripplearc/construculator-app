import 'package:construculator/features/calculations/calculations_module.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../libraries/calculation/helpers/fake_calculation_sessions_database.dart';
import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../helpers/calculation_sessions_test_module.dart';

void main() {
  final today = DateTime(2026, 11, 25, 12);
  final database = FakeCalculationSessionsDatabase();
  final supabase = FakeSupabaseWrapper(clock: FakeClockImpl(today));
  final clock = FakeClockImpl(today);
  final l10n = AppLocalizationsEn();
  late String sessionId;
  late String unfinishedId;

  setUpAll(() async {
    await loadAppFontsAll();
  });

  setUp(() async {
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
    final repository = Modular.get<CalculationSessionRepository>();
    sessionId = (await repository.bankSession(
      typedTape('3 × 4 ='),
      title: 'Deck',
    )).fold((failure) => throw StateError('$failure'), (session) => session.id);
    unfinishedId = (await repository.bankSession(
      typedTape('1 2 × 5 +'),
    )).fold((failure) => throw StateError('$failure'), (session) => session.id);
  });

  tearDown(() {
    Modular.destroy();
  });

  tearDownAll(() async {
    await database.closeChanges();
    supabase.dispose();
  });

  Widget makeTestableWidget(ThemeData theme) => MaterialApp(
    theme: theme,
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: CalculationsModule.page()),
  );

  group('CalculationsPage – accessibility', () {
    testWidgets(
      'a session row is one labelled tap target that meets the guidelines '
      'in both themes',
      (tester) async {
        await setupA11yTest(tester);
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          makeTestableWidget,
          find.byKey(Key('calculation_session_$sessionId')),
        );
      },
    );

    testWidgets(
      'an unfinished session\'s row, its tape beside Not finished, is one '
      'labelled tap target that meets the guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          makeTestableWidget,
          find.byKey(Key('calculation_session_$unfinishedId')),
        );
      },
    );

    testWidgets(
      'the search field and its clear button meet the guidelines in both '
      'themes',
      (tester) async {
        await setupA11yTest(tester);
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          makeTestableWidget,
          find.byKey(CoreSearchBox.textFieldKey),
        );
        await tester.enterText(find.byKey(CoreSearchBox.textFieldKey), 'D');
        await tester.pump();
        await expectMeetsTapTargetAndLabelGuidelines(
          tester,
          find.byKey(CoreSearchBox.clearButtonKey),
        );
      },
    );

    testWidgets('a day heading is read as a header', (tester) async {
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget(createTestTheme()));
      await tester.pump();
      await tester.pump();

      final heading = tester.getSemantics(find.text(l10n.calculationsDayToday));
      expect(heading.flagsCollection.isHeader, isTrue);
    });

    testWidgets('the load-failed message over the last list is a live '
        'region, so a screen reader says the list stopped updating', (
      tester,
    ) async {
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget(createTestTheme()));
      await tester.pump();
      await tester.pump();

      database.readError = StateError('disk gone');
      database.notifyChanged('calculator_sessions');
      await tester.pump();
      await tester.pump();

      final message = tester.getSemantics(
        find.text(l10n.calculationsLoadError),
      );
      expect(message.flagsCollection.isLiveRegion, isTrue);
    });
  });
}
