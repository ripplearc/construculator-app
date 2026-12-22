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
  });
}
