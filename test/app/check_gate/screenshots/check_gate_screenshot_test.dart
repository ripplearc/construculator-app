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

CheckGateBloc buildBloc(
  FakeCheckFinishedState checkState, {
  FakeBlockedRecovery? recovery,
}) =>
    // ignore: no_direct_instantiation, reason: the bloc is built from its fake
    CheckGateBloc(
      checkFinishedState: checkState,
      blockedRecovery: recovery ?? FakeBlockedRecovery(),
    );

void main() {
  const size = Size(390, 844);
  const ratio = 1.0;
  const testName = 'check_gate_holding';
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await loadAppFontsAll();
  });

  screenshotThemeGroups('CheckGate Screenshot Tests', (theme, suffix) {
    testWidgets('covers the screens with the loading screen while the check '
        'runs', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      final checkState = FakeCheckFinishedState();
      addTearDown(checkState.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: theme,
          home: BlocProvider<CheckGateBloc>(
            create: (_) => buildBloc(checkState)..add(const CheckGateStarted()),
            child: const CheckGate(child: Text('app screen')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await expectLater(
        find.byType(CheckGate),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );
    });

    testWidgets('asks the user to restart the app', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      final checkState = FakeCheckFinishedState();
      addTearDown(checkState.dispose);
      checkState.emit(const RestartRequired());

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: theme,
          home: BlocProvider<CheckGateBloc>(
            create: (_) => buildBloc(checkState)..add(const CheckGateStarted()),
            child: const CheckGate(child: Text('app screen')),
          ),
        ),
      );
      await tester.pump();

      await expectLater(
        find.byType(CheckGate),
        matchesGoldenFile(
          'goldens/check_gate_restart_required/${size.width}x${size.height}/check_gate_restart_required$suffix.png',
        ),
      );
    });

    Future<void> pumpBlockedGate(
      WidgetTester tester, {
      required FakeBlockedRecovery recovery,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      final checkState = FakeCheckFinishedState();
      addTearDown(checkState.dispose);
      checkState.emit(const Blocked('user-a'));
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: theme,
          home: BlocProvider<CheckGateBloc>(
            create: (_) =>
                buildBloc(checkState, recovery: recovery)
                  ..add(const CheckGateStarted()),
            child: const CheckGate(child: Text('app screen')),
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> expectGolden(WidgetTester tester, String name) => expectLater(
      find.byType(CheckGate),
      matchesGoldenFile(
        'goldens/$name/${size.width}x${size.height}/$name$suffix.png',
      ),
    );

    testWidgets('offers Retry and Sign out', (tester) async {
      await pumpBlockedGate(tester, recovery: FakeBlockedRecovery());

      await expectGolden(tester, 'check_gate_retry_screen');
    });

    testWidgets('offers Erase after two failed retries', (tester) async {
      await pumpBlockedGate(
        tester,
        recovery: FakeBlockedRecovery()..offersErase = true,
      );

      await expectGolden(tester, 'check_gate_retry_screen_with_erase');
    });

    testWidgets('shows a busy screen while Retry runs', (tester) async {
      final recovery = FakeBlockedRecovery()..retryGate = Completer<void>();
      await pumpBlockedGate(tester, recovery: recovery);
      await tester.tap(find.byKey(const Key('retry_button')));
      await tester.pump();

      await expectGolden(tester, 'check_gate_retry_screen_busy');
      recovery.retryGate!.complete();
      await tester.pump();
    });

    testWidgets('shows the error when Sign out failed', (tester) async {
      await pumpBlockedGate(
        tester,
        recovery: FakeBlockedRecovery()..signOutSucceeds = false,
      );
      await tester.tap(find.byKey(const Key('sign_out_button')));
      await tester.pump();
      await tester.pump();

      await expectGolden(tester, 'check_gate_retry_screen_sign_out_error');
    });

    testWidgets('asks to confirm the erase', (tester) async {
      await pumpBlockedGate(
        tester,
        recovery: FakeBlockedRecovery()..offersErase = true,
      );
      await tester.tap(find.byKey(const Key('erase_button')));
      await tester.pump();

      await expectGolden(tester, 'check_gate_erase_confirmation');
    });
  });
}
