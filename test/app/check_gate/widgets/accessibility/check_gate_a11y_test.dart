import 'dart:async';

import 'package:construculator/app/check_gate/check_gate.dart';
import 'package:construculator/app/check_gate/check_gate_bloc.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_blocked_recovery.dart';
import 'package:construculator/libraries/auth/check/testing/fake_check_finished_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/screenshot/font_loader.dart';

void main() {
  late FakeCheckFinishedState checkState;
  late FakeBlockedRecovery recovery;

  setUp(() {
    checkState = FakeCheckFinishedState();
    recovery = FakeBlockedRecovery();
  });
  tearDown(() => checkState.dispose());

  CheckGateBloc buildBloc() =>
      // ignore: no_direct_instantiation, reason: the bloc is built from its fake
      CheckGateBloc(checkFinishedState: checkState, blockedRecovery: recovery);

  Widget buildGate(ThemeData theme) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme,
    home: BlocProvider<CheckGateBloc>(
      create: (_) => buildBloc()..add(const CheckGateStarted()),
      child: const CheckGate(child: Text('app screen')),
    ),
  );

  group('CheckGate accessibility', () {
    final themes = {'light': createTestTheme, 'dark': createTestThemeDark};
    for (final entry in themes.entries) {
      testWidgets(
        'the loading screen is the only thing a screen reader finds while the '
        'check runs, in the ${entry.key} theme',
        (tester) async {
          final handle = tester.ensureSemantics();
          await tester.pumpWidget(buildGate(entry.value()));

          expect(find.bySemanticsLabel('Loading'), findsOneWidget);
          expect(find.bySemanticsLabel('app screen'), findsNothing);
          handle.dispose();
        },
      );
    }

    testWidgets('the screen is read again once the check finished', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(buildGate(createTestTheme()));

      checkState.emit(const FinishedNobodySignedIn());
      await tester.pump();

      expect(find.bySemanticsLabel('Loading'), findsNothing);
      expect(find.bySemanticsLabel('app screen'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a gate with no screen under it still shows the loading '
        'screen', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: createTestTheme(),
          home: BlocProvider<CheckGateBloc>(
            create: (_) => buildBloc()..add(const CheckGateStarted()),
            child: const CheckGate(),
          ),
        ),
      );

      expect(
        find.byKey(const Key('check_gate_loading_screen')),
        findsOneWidget,
      );
    });

    testWidgets('the restart screen reads its title and body and meets the '
        'contrast guideline in both themes', (tester) async {
      await setupA11yTest(tester);
      checkState.emit(const RestartRequired());
      late AppLocalizations l10n;

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        buildGate,
        find.byKey(const Key('check_gate_restart_screen')),
        checkTapTargetSize: false,
        checkLabeledTapTarget: false,
        setupAfterPump: (tester) async {
          l10n = AppLocalizations.of(
            tester.element(find.byKey(const Key('check_gate_restart_screen'))),
          )!;
          expect(
            find.bySemanticsLabel(l10n.restartRequiredTitle),
            findsOneWidget,
          );
          expect(
            tester.getSemantics(
              find.bySemanticsLabel(l10n.restartRequiredTitle),
            ),
            isSemantics(isHeader: true),
          );
          expect(
            find.bySemanticsLabel(l10n.restartRequiredBody),
            findsOneWidget,
          );
          expect(find.bySemanticsLabel('app screen'), findsNothing);
        },
      );
    });

    testWidgets('the retry screen labels its buttons and meets the tap target '
        'and contrast guidelines in both themes', (tester) async {
      await setupA11yTest(tester);
      checkState.emit(const Blocked('user-a'));
      recovery.offersErase = true;

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        buildGate,
        find.byKey(const Key('check_gate_retry_screen')),
        setupAfterPump: (tester) async {
          await tester.pump();
          final l10n = AppLocalizations.of(
            tester.element(find.byKey(const Key('check_gate_retry_screen'))),
          )!;
          for (final label in [
            l10n.retryScreenRetryButton,
            l10n.retryScreenSignOutButton,
            l10n.retryScreenEraseButton,
          ]) {
            expect(find.bySemanticsLabel(label), findsOneWidget);
          }
          expect(find.bySemanticsLabel('app screen'), findsNothing);
        },
      );
    });

    group('on the retry screen, in each theme', () {
      Future<AppLocalizations> pumpBlockedGate(
        WidgetTester tester,
        ThemeData theme,
      ) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(buildGate(theme));
        await tester.pump();
        await tester.pump();
        return AppLocalizations.of(
          tester.element(find.byKey(const Key('check_gate_retry_screen'))),
        )!;
      }

      setUp(() {
        checkState.emit(const Blocked('user-a'));
        recovery.offersErase = true;
      });

      testWidgets('the erase confirmation labels its buttons and meets the '
          'tap target and contrast guidelines', (tester) async {
        await setupA11yTest(tester);
        for (final theme in kA11yTestThemes) {
          final l10n = await pumpBlockedGate(tester, theme);
          await tester.tap(find.byKey(const Key('erase_button')));
          await tester.pump();

          expect(
            find.bySemanticsLabel(l10n.eraseConfirmButton),
            findsOneWidget,
          );
          expect(find.bySemanticsLabel(l10n.eraseCancelButton), findsOneWidget);
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(const Key('check_gate_retry_screen')),
          );
        }
      });

      testWidgets('the busy view reads its title and meets the contrast '
          'guideline', (tester) async {
        await setupA11yTest(tester);
        recovery.retryGate = Completer<void>();
        for (final theme in kA11yTestThemes) {
          final l10n = await pumpBlockedGate(tester, theme);
          await tester.tap(find.byKey(const Key('retry_button')));
          await tester.pump();

          expect(
            find.bySemanticsLabel(l10n.retryScreenBusyTitle),
            findsOneWidget,
          );
          expect(
            tester
                .getSemantics(find.text(l10n.retryScreenBusyTitle))
                .getSemanticsData()
                .flagsCollection
                .isLiveRegion,
            isTrue,
          );
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(const Key('check_gate_retry_screen')),
            checkTapTargetSize: false,
            checkLabeledTapTarget: false,
          );
          recovery.retryGate!.complete();
          await tester.pump();
          recovery.retryGate = Completer<void>();
        }
        recovery.retryGate!.complete();
      });

      testWidgets('the sign-out error is announced as a live region and meets '
          'the contrast guideline', (tester) async {
        await setupA11yTest(tester);
        recovery.signOutSucceeds = false;
        for (final theme in kA11yTestThemes) {
          final l10n = await pumpBlockedGate(tester, theme);
          await tester.tap(find.byKey(const Key('sign_out_button')));
          await tester.pump();
          await tester.pump();

          final semantics = tester.getSemantics(
            find.text(l10n.retryScreenSignOutError),
          );
          expect(
            semantics.getSemanticsData().flagsCollection.isLiveRegion,
            isTrue,
          );
          await expectMeetsTapTargetAndLabelGuidelines(
            tester,
            find.byKey(const Key('check_gate_retry_screen')),
          );
        }
      });
    });
  });
}
