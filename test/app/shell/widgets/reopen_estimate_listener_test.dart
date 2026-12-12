import 'dart:async';
import 'dart:convert';

import 'package:construculator/app/shell/reopen_estimate_cubit/reopen_estimate_cubit.dart';
import 'package:construculator/app/shell/shell_module.dart';
import 'package:construculator/app/shell/widgets/reopen_estimate_listener.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:construculator/libraries/router/routes/estimation_routes.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../features/estimations/helpers/cost_line_test_items.dart';
import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_estimates.dart';

void main() {
  late FakeCostEstimationRepository estimations;
  late FakeStorageService storage;
  late FakeAppRouter router;

  setUp(() {
    final clock = FakeClockImpl(DateTime(2026, 11, 10));
    estimations = FakeCostEstimationRepository();
    storage = FakeStorageService();
    router = FakeAppRouter();
    Modular.init(ShellModule(FakeAppBootstrapFactory.create()));
    addTearDown(Modular.destroy);
    Modular.replaceInstance<StorageService>(storage);
    Modular.replaceInstance<AuthRepository>(
      FakeAuthRepository(clock: clock)..setCurrentCredentials(
        UserCredential(
          id: 'account-1',
          email: 'a@example.com',
          metadata: const {},
          createdAt: DateTime(2026),
        ),
      ),
    );
    Modular.replaceInstance<Clock>(clock);
    Modular.replaceInstance<CostEstimationRepository>(estimations);
    Modular.dispose<UnfinishedCostLineRepository>();
  });

  Future<void> keepLineFor(String estimateId) => storage.saveData<String>(
    'unfinished_cost_line.account-1',
    jsonEncode(unfinishedLine(estimateId: estimateId).toJson()),
  );

  Future<void> pumpShell(WidgetTester tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ReopenEstimateListener(
          cubit: Modular.get<ReopenEstimateCubit>(),
          router: router,
          child: const Text('Home'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<String> pushedRoutes() =>
      router.navigationHistory.map((call) => call.route).toList();

  testWidgets('opens the estimate that holds the unfinished line', (
    tester,
  ) async {
    await keepLineFor('e1');
    estimations.getEstimationResult = Right(fakeEstimate(id: 'e1'));

    await pumpShell(tester);

    expect(pushedRoutes(), ['$fullEstimationDetailsRoute/e1']);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('stays on Home with no unfinished line', (tester) async {
    await pumpShell(tester);

    expect(pushedRoutes(), isEmpty);
  });

  testWidgets('stays on Home when the estimate is gone', (tester) async {
    await keepLineFor('e1');
    estimations.getEstimationResult = Left(
      EstimationFailure(errorType: EstimationErrorType.notFoundError),
    );

    await pumpShell(tester);

    expect(pushedRoutes(), isEmpty);
  });

  group('when the estimate is found late', () {
    final navigator = GlobalKey<NavigatorState>();

    Future<void> pumpShellInApp(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: ReopenEstimateListener(
            cubit: Modular.get<ReopenEstimateCubit>(),
            router: router,
            child: const Text('Home'),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('opens the estimate while the shell is still on top', (
      tester,
    ) async {
      await keepLineFor('e1');
      final gate = Completer<void>();
      estimations
        ..getEstimationResult = Right(fakeEstimate(id: 'e1'))
        ..getEstimationGate = gate;
      await pumpShellInApp(tester);

      gate.complete();
      await tester.pumpAndSettle();

      expect(pushedRoutes(), ['$fullEstimationDetailsRoute/e1']);
    });

    testWidgets('opens nothing once another screen is over the shell, and '
        'keeps the line', (tester) async {
      await keepLineFor('e1');
      final gate = Completer<void>();
      estimations
        ..getEstimationResult = Right(fakeEstimate(id: 'e1'))
        ..getEstimationGate = gate;
      await pumpShellInApp(tester);
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const Text('Estimate B')),
        ),
      );
      await tester.pumpAndSettle();

      gate.complete();
      await tester.pumpAndSettle();

      expect(pushedRoutes(), isEmpty);
      expect(
        await storage.getData<String>('unfinished_cost_line.account-1'),
        isNotNull,
      );
    });
  });

  testWidgets('opens the estimate once, not again when the shell is built '
      'again', (tester) async {
    await keepLineFor('e1');
    estimations.getEstimationResult = Right(fakeEstimate(id: 'e1'));
    await pumpShell(tester);

    await tester.pumpWidget(const SizedBox());
    await pumpShell(tester);

    expect(pushedRoutes(), ['$fullEstimationDetailsRoute/e1']);
  });
}
