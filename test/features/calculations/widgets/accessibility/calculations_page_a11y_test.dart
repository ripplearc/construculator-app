import 'package:construculator/features/calculations/calculations_module.dart';
import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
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
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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
    database.releaseWriteLock();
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

    // Each sheet is checked on its own: over the page, the contrast guideline
    // would read the page's dimmed text too.
    Widget sheet(Widget child, {required ThemeData theme}) => MaterialApp(
      theme: theme,
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: BlocProvider<CalculationSessionsBloc>(
          create: (_) => Modular.get<CalculationSessionsBloc>(),
          child: child,
        ),
      ),
    );

    testWidgets(
      'the rename sheet, with an empty name refused, meets the guidelines '
      'in both themes',
      (tester) async {
        await setupA11yTest(tester);
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => sheet(
            CalculationSessionRenameSheet(
              sessionId: sessionId,
              currentName: 'Deck',
            ),
            theme: theme,
          ),
          find.byKey(CalculationSessionRenameSheet.saveKey),
          setupAfterPump: (tester) async {
            await tester.enterText(
              find.byKey(CalculationSessionRenameSheet.fieldKey),
              ' ',
            );
            await tester.tap(find.byKey(CalculationSessionRenameSheet.saveKey));
            await tester.pump();
            await tester.pump();
            expect(find.text(l10n.calculationsRenameEmptyName), findsOneWidget);
          },
        );
      },
    );

    testWidgets('the row actions meet the guidelines in both themes', (
      tester,
    ) async {
      await setupA11yTest(tester);
      Widget actions(ThemeData theme) => sheet(
        const CalculationSessionActionsSheet(name: 'Deck'),
        theme: theme,
      );
      for (final key in [
        CalculationSessionActionsSheet.renameKey,
        CalculationSessionActionsSheet.deleteKey,
      ]) {
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          actions,
          find.byKey(key),
        );
      }
    });

    testWidgets('the delete question meets the guidelines in both themes', (
      tester,
    ) async {
      await setupA11yTest(tester);
      Widget question(ThemeData theme) => sheet(
        ConfirmationDialog(
          title: l10n.calculationsDeleteTitle('Deck'),
          body: TextSpan(text: l10n.calculationsDeleteBody),
          primaryLabel: l10n.calculationsDeleteCancel,
          secondaryLabel: l10n.calculationsDeleteAction,
          isSecondaryDestructive: true,
        ),
        theme: theme,
      );
      for (final key in [
        ConfirmationDialog.primaryButtonKey,
        ConfirmationDialog.secondaryButtonKey,
      ]) {
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          question,
          find.byKey(key),
        );
      }
    });

    testWidgets('a screen reader deletes a row with its action "Delete Deck", '
        'which asks as the swipe does', (tester) async {
      await setupA11yTest(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(makeTestableWidget(createTestTheme()));
      await tester.pump();
      await tester.pump();

      final row = tester.getSemantics(
        find.descendant(
          of: find.byKey(Key('calculation_session_$sessionId')),
          matching: find.byType(CoreListRow),
        ),
      );
      tester.binding.performSemanticsAction(
        SemanticsActionEvent(
          type: SemanticsAction.customAction,
          nodeId: row.id,
          viewId: tester.view.viewId,
          arguments: CustomSemanticsAction.getIdentifier(
            CustomSemanticsAction(
              label: l10n.calculationsDeleteSemanticLabel('Deck'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(l10n.calculationsDeleteTitle('Deck')), findsOneWidget);
      semantics.dispose();
    });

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

    testWidgets('the no-match message of a search is a live region, so a '
        'screen reader says it while the focus stays in the field', (
      tester,
    ) async {
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget(createTestTheme()));
      await tester.pump();
      await tester.pump();

      await tester.enterText(find.byKey(CoreSearchBox.textFieldKey), 'plywood');
      await tester.pump();

      final message = tester.getSemantics(
        find.text(l10n.calculationsSearchNoMatch('plywood')),
      );
      expect(message.flagsCollection.isLiveRegion, isTrue);
    });

    testWidgets('the message of a tab with no calculation is not a live '
        'region', (tester) async {
      database.tables.clear();
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget(createTestTheme()));
      await tester.pump();
      await tester.pump();

      final message = tester.getSemantics(
        find.text(l10n.calculationsEmptyBody),
      );
      expect(message.flagsCollection.isLiveRegion, isFalse);
    });
  });
}
