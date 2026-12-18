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

import '../../../utils/screenshot/font_loader.dart';

void main() {
  late FakeCheckFinishedState checkState;
  late FakeBlockedRecovery recovery;
  late int taps;

  setUp(() {
    checkState = FakeCheckFinishedState();
    recovery = FakeBlockedRecovery();
    taps = 0;
  });
  tearDown(() => checkState.dispose());

  CheckGateBloc buildBloc() =>
      // ignore: no_direct_instantiation, reason: the bloc is built from its fake
      CheckGateBloc(checkFinishedState: checkState, blockedRecovery: recovery);

  Widget buildGate({ThemeData? theme}) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme ?? createTestTheme(),
    home: BlocProvider<CheckGateBloc>(
      create: (_) => buildBloc()..add(const CheckGateStarted()),
      child: CheckGate(
        child: TextButton(
          key: const Key('app_screen'),
          onPressed: () => taps++,
          child: const Text('app screen'),
        ),
      ),
    ),
  );

  group('CheckGate', () {
    testWidgets('covers the screens with the loading screen while the check '
        'runs, and keeps them built underneath', (tester) async {
      await tester.pumpWidget(buildGate());

      expect(
        find.byKey(const Key('check_gate_loading_screen')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('app_screen')), findsOneWidget);
    });

    testWidgets('the loading screen takes the taps meant for the covered '
        'screen', (tester) async {
      await tester.pumpWidget(buildGate());

      await tester.tap(
        find.byKey(const Key('app_screen')),
        warnIfMissed: false,
      );
      expect(taps, 0);

      checkState.emit(const FinishedFor('user-a'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('app_screen')));

      expect(taps, 1);
    });

    testWidgets('leaves the covered screen out of the semantics tree', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(buildGate());

      expect(find.bySemanticsLabel('app screen'), findsNothing);

      checkState.emit(const FinishedFor('user-a'));
      await tester.pump();

      expect(find.bySemanticsLabel('app screen'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('closes the keyboard of a covered field when the check starts '
        'again', (tester) async {
      checkState.emit(const FinishedFor('user-a'));
      await tester.pumpWidget(
        MaterialApp(
          theme: createTestTheme(),
          home: BlocProvider<CheckGateBloc>(
            create: (_) => buildBloc()..add(const CheckGateStarted()),
            child: const CheckGate(
              child: Scaffold(body: TextField(key: Key('covered_field'))),
            ),
          ),
        ),
      );
      await tester.showKeyboard(find.byKey(const Key('covered_field')));
      expect(tester.testTextInput.isVisible, isTrue);

      checkState.emit(const Checking());
      await tester.pump();

      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('removes the loading screen once the check finished', (
      tester,
    ) async {
      await tester.pumpWidget(buildGate());

      checkState.emit(const FinishedFor('user-a'));
      await tester.pump();

      expect(find.byKey(const Key('check_gate_loading_screen')), findsNothing);
      expect(find.byKey(const Key('app_screen')), findsOneWidget);
    });

    testWidgets('covers the screens again when a different user arrives', (
      tester,
    ) async {
      checkState.emit(const FinishedNobodySignedIn());
      await tester.pumpWidget(buildGate());
      expect(find.byKey(const Key('check_gate_loading_screen')), findsNothing);

      checkState.emit(const Checking());
      await tester.pump();

      expect(
        find.byKey(const Key('check_gate_loading_screen')),
        findsOneWidget,
      );
    });

    group('when a restart is required', () {
      setUp(() => checkState.emit(const RestartRequired()));

      testWidgets('shows the restart screen and no loading screen', (
        tester,
      ) async {
        await tester.pumpWidget(buildGate());

        expect(
          find.byKey(const Key('check_gate_restart_screen')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('check_gate_loading_screen')),
          findsNothing,
        );
      });

      testWidgets('tells the user to close and reopen the app', (tester) async {
        await tester.pumpWidget(buildGate());
        final l10n = AppLocalizations.of(
          tester.element(find.byKey(const Key('check_gate_restart_screen'))),
        )!;

        expect(find.text(l10n.restartRequiredTitle), findsOneWidget);
        expect(find.text(l10n.restartRequiredBody), findsOneWidget);
      });

      testWidgets('takes the taps meant for the covered screen', (
        tester,
      ) async {
        await tester.pumpWidget(buildGate());

        await tester.tap(
          find.byKey(const Key('app_screen')),
          warnIfMissed: false,
        );

        expect(taps, 0);
      });
    });

    group('when the check is blocked', () {
      setUp(() => checkState.emit(const Blocked('user-a')));

      AppLocalizations l10n(WidgetTester tester) => AppLocalizations.of(
        tester.element(find.byKey(const Key('check_gate_retry_screen'))),
      )!;

      testWidgets('shows the retry screen with Retry and Sign out', (
        tester,
      ) async {
        await tester.pumpWidget(buildGate());
        await tester.pump();

        expect(
          find.byKey(const Key('check_gate_retry_screen')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('retry_button')), findsOneWidget);
        expect(find.byKey(const Key('sign_out_button')), findsOneWidget);
        expect(
          find.byKey(const Key('check_gate_loading_screen')),
          findsNothing,
        );
      });

      testWidgets('offers no Erase before recovery says so', (tester) async {
        await tester.pumpWidget(buildGate());
        await tester.pump();

        expect(find.byKey(const Key('erase_button')), findsNothing);
      });

      testWidgets('offers Erase once recovery says so', (tester) async {
        recovery.offersErase = true;
        await tester.pumpWidget(buildGate());
        await tester.pump();

        expect(find.byKey(const Key('erase_button')), findsOneWidget);
      });

      testWidgets('Retry asks recovery to retry', (tester) async {
        await tester.pumpWidget(buildGate());
        await tester.pump();

        await tester.tap(find.byKey(const Key('retry_button')));
        await tester.pump();

        expect(recovery.retryCallCount, 1);
      });

      testWidgets('Sign out asks recovery to sign out', (tester) async {
        await tester.pumpWidget(buildGate());
        await tester.pump();

        await tester.tap(find.byKey(const Key('sign_out_button')));
        await tester.pump();

        expect(recovery.signOutCallCount, 1);
      });

      testWidgets('shows a busy screen with no buttons while Retry runs', (
        tester,
      ) async {
        recovery.retryGate = Completer<void>();
        await tester.pumpWidget(buildGate());
        await tester.pump();

        await tester.tap(find.byKey(const Key('retry_button')));
        await tester.pump();

        expect(find.text(l10n(tester).retryScreenBusyTitle), findsOneWidget);
        expect(find.byKey(const Key('retry_button')), findsNothing);
        expect(find.byKey(const Key('sign_out_button')), findsNothing);
        recovery.retryGate!.complete();
        await tester.pump();
      });

      testWidgets('shows the buttons again when a retry failed', (
        tester,
      ) async {
        await tester.pumpWidget(buildGate());
        await tester.pump();

        await tester.tap(find.byKey(const Key('retry_button')));
        await tester.pump();
        await tester.pump();

        expect(find.byKey(const Key('retry_button')), findsOneWidget);
      });

      testWidgets('shows an error when Sign out failed', (tester) async {
        recovery.signOutSucceeds = false;
        await tester.pumpWidget(buildGate());
        await tester.pump();

        await tester.tap(find.byKey(const Key('sign_out_button')));
        await tester.pump();
        await tester.pump();

        expect(find.text(l10n(tester).retryScreenSignOutError), findsOneWidget);
        expect(find.byKey(const Key('retry_button')), findsOneWidget);
      });

      testWidgets('Erase asks for a confirmation that names the unsent edits', (
        tester,
      ) async {
        recovery.offersErase = true;
        await tester.pumpWidget(buildGate());
        await tester.pump();

        await tester.tap(find.byKey(const Key('erase_button')));
        await tester.pump();

        expect(find.text(l10n(tester).eraseConfirmTitle), findsOneWidget);
        expect(find.text(l10n(tester).eraseConfirmBody), findsOneWidget);
        expect(recovery.eraseCallCount, 0);
      });

      testWidgets('confirming the erase asks recovery to erase and shows the '
          'busy screen', (tester) async {
        recovery.offersErase = true;
        recovery.eraseGate = Completer<void>();
        await tester.pumpWidget(buildGate());
        await tester.pump();
        await tester.tap(find.byKey(const Key('erase_button')));
        await tester.pump();

        await tester.tap(find.byKey(const Key('erase_confirm_button')));
        await tester.pump();

        expect(recovery.eraseCallCount, 1);
        expect(find.text(l10n(tester).retryScreenBusyTitle), findsOneWidget);
        expect(find.byKey(const Key('retry_button')), findsNothing);
        recovery.eraseGate!.complete();
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('erase_confirm_button')), findsNothing);
        expect(find.byKey(const Key('retry_button')), findsOneWidget);
      });

      testWidgets(
        'closes the erase confirmation when Erase is no longer offered',
        (tester) async {
          recovery.offersErase = true;
          await tester.pumpWidget(buildGate());
          await tester.pump();
          await tester.tap(find.byKey(const Key('erase_button')));
          await tester.pump();
          expect(find.byKey(const Key('erase_confirm_button')), findsOneWidget);

          recovery.offersErase = false;
          checkState.emit(const Blocked('user-b'));
          await tester.pump();
          await tester.pump();

          expect(find.byKey(const Key('erase_confirm_button')), findsNothing);
          expect(find.byKey(const Key('retry_button')), findsOneWidget);
        },
      );

      testWidgets('cancelling the confirmation erases nothing and goes back', (
        tester,
      ) async {
        recovery.offersErase = true;
        await tester.pumpWidget(buildGate());
        await tester.pump();
        await tester.tap(find.byKey(const Key('erase_button')));
        await tester.pump();

        await tester.tap(find.byKey(const Key('erase_cancel_button')));
        await tester.pump();

        expect(recovery.eraseCallCount, 0);
        expect(find.byKey(const Key('retry_button')), findsOneWidget);
      });

      testWidgets('takes the taps meant for the covered screen', (
        tester,
      ) async {
        await tester.pumpWidget(buildGate());
        await tester.pump();

        await tester.tap(
          find.byKey(const Key('app_screen')),
          warnIfMissed: false,
        );

        expect(taps, 0);
      });

      testWidgets('hides the retry screen once the check finished', (
        tester,
      ) async {
        await tester.pumpWidget(buildGate());
        await tester.pump();

        checkState.emit(const FinishedFor('user-a'));
        await tester.pump();
        await tester.pump();

        expect(find.byKey(const Key('check_gate_retry_screen')), findsNothing);
      });
    });
  });
}
