import 'package:construculator/app/check_gate/check_gate.dart';
import 'package:construculator/app/check_gate/check_gate_bloc.dart';
import 'package:construculator/libraries/auth/check/testing/fake_check_finished_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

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
          theme: theme,
          home: BlocProvider<CheckGateBloc>(
            // ignore: no_direct_instantiation, reason: the bloc is built from its fake
            create: (_) =>
                CheckGateBloc(checkFinishedState: checkState)
                  ..add(const CheckGateStarted()),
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
  });
}
