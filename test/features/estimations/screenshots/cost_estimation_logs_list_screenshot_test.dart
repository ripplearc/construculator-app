import 'dart:async';

import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/estimation/data/repositories/cost_estimation_log_repository_impl.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_estimation_log_bloc/cost_estimation_log_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_estimation_logs_list.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/screenshot/font_loader.dart';
import '../../../utils/start_test_session.dart';
import '../helpers/log_test_data_factory.dart';

void main() {
  const size = Size(390, 844);
  const ratio = 1.0;
  const estimateId = 'estimate-123';

  late FakeSupabaseWrapper fakeSupabase;
  late FakeClockImpl fakeClock;
  late AppBootstrap bootstrap;

  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    CoreToast.disableTimers();

    fakeClock = FakeClockImpl();
    fakeSupabase = FakeSupabaseWrapper(clock: fakeClock);
    bootstrap = FakeAppBootstrapFactory.create(supabaseWrapper: fakeSupabase);

    Modular.init(EstimationModule(bootstrap));

    startTestSession();
  });

  tearDownAll(() {
    Modular.destroy();
    CoreToast.enableTimers();
  });

  setUp(() async {
    await loadAppFontsAll();
    fakeSupabase.reset();
    fakeSupabase.shouldDelayOperations = false;
    fakeSupabase.completer = null;
  });

  void seedLogs(List<Map<String, dynamic>> rows) {
    fakeSupabase.addTableData(DatabaseConstants.costEstimationLogsTable, rows);
  }

  // Opens the list the way the app does, in a CoreQuickSheet over a page,
  // so each golden shows how tall the sheet grows for that state.
  Future<void> pumpLogsList(
    WidgetTester tester, {
    required ThemeData theme,
  }) async {
    final bloc = Modular.get<CostEstimationLogBloc>();
    addTearDown(bloc.close);
    late BuildContext hostContext;

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (ctx) {
            hostContext = ctx;
            return Scaffold(backgroundColor: ctx.colorTheme.pageBackground);
          },
        ),
      ),
    );

    unawaited(
      CoreQuickSheet.show<void>(
        context: hostContext,
        child: BlocProvider<CostEstimationLogBloc>.value(
          value: bloc,
          child: const CostEstimationLogsList(
            estimateId: estimateId,
            estimateName: 'Kitchen Remodel',
          ),
        ),
      ),
    );
  }

  screenshotThemeGroups('CostEstimationLogsList Screenshot Tests', (
    theme,
    suffix,
  ) {
    testWidgets('empty state', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_empty$suffix.png',
        ),
      );
    });

    testWidgets('loaded state', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      seedLogs([
        LogTestDataFactory.createLogData(
          id: 'log-1',
          estimateId: estimateId,
          activity: 'costEstimationCreated',
          firstName: 'Liam',
        ),
        LogTestDataFactory.createLogData(
          id: 'log-2',
          estimateId: estimateId,
          activity: 'costFileUploaded',
          activityDetails: {'fileName': 'materials.xlsx'},
          firstName: 'Ava',
          loggedAt: DateTime(2025, 3, 1, 10).toUtc().toIso8601String(),
        ),
      ]);

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_loaded$suffix.png',
        ),
      );
    });

    testWidgets('first-load error with try again', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      fakeSupabase.shouldThrowOnSelectPaginated = true;
      fakeSupabase.selectPaginatedExceptionType = SupabaseExceptionType.timeout;

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_first_load_error$suffix.png',
        ),
      );
    });

    testWidgets('load-more error with retry', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      final pageSize = CostEstimationLogRepositoryImpl.defaultPageSize;
      seedLogs(
        LogTestDataFactory.createLogDataList(
          count: pageSize + 1,
          estimateId: estimateId,
        ),
      );

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      fakeSupabase.shouldThrowOnSelectPaginated = true;
      fakeSupabase.selectPaginatedExceptionType = SupabaseExceptionType.timeout;

      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -1800),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(CostEstimationLogsList.loadMoreRetryButtonKey),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_load_more_error$suffix.png',
        ),
      );
    });

    // CUJ 11 screen 13: the list stays and the message sits above it.
    testWidgets('a reload that failed', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      seedLogs(
        LogTestDataFactory.createLogDataList(count: 6, estimateId: estimateId),
      );

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      fakeSupabase.shouldThrowOnSelectPaginated = true;
      fakeSupabase.selectPaginatedExceptionType = SupabaseExceptionType.timeout;

      await tester.drag(
        find.byKey(CostEstimationLogsList.logsScrollViewKey),
        const Offset(0, 320),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_refresh_failed$suffix.png',
        ),
      );
    });

    // CUJ 11 screen 2. The spinner animation does not draw in a golden; its
    // label and the sheet's height do.
    testWidgets('first page loading', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      fakeSupabase.completer = Completer();
      fakeSupabase.shouldDelayOperations = true;

      await pumpLogsList(tester, theme: theme);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_first_loading$suffix.png',
        ),
      );

      fakeSupabase.shouldDelayOperations = false;
      fakeSupabase.completer!.complete();
      await tester.pumpAndSettle();
    });

    // CUJ 11 screen 7.
    testWidgets('a brand-new estimate with one entry', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      seedLogs([
        LogTestDataFactory.createLogData(
          id: 'log-1',
          estimateId: estimateId,
          activity: 'costEstimationCreated',
          firstName: 'Sam',
        ),
      ]);

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_one_entry$suffix.png',
        ),
      );
    });

    // CUJ 11 screen 10b.
    testWidgets('a list whose early events were not recorded', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      seedLogs([
        LogTestDataFactory.createLogData(
          id: 'log-1',
          estimateId: estimateId,
          activity: 'costFileUploaded',
          activityDetails: {'fileName': 'materials.xlsx'},
          firstName: 'Sam',
        ),
        LogTestDataFactory.createLogData(
          id: 'log-2',
          estimateId: estimateId,
          activity: 'costFileUploaded',
          activityDetails: {'fileName': 'labor-rates.xlsx'},
          firstName: 'Sam',
          loggedAt: DateTime(2025, 3, 1, 10).toUtc().toIso8601String(),
        ),
      ]);

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_not_recorded_end$suffix.png',
        ),
      );
    });

    // CUJ 11 screen 8.
    testWidgets('older events loading', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      final pageSize = CostEstimationLogRepositoryImpl.defaultPageSize;
      seedLogs(
        LogTestDataFactory.createLogDataList(
          count: pageSize + 1,
          estimateId: estimateId,
        ),
      );

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      fakeSupabase.completer = Completer();
      fakeSupabase.shouldDelayOperations = true;

      final logsScrollView = find.byKey(
        CostEstimationLogsList.logsScrollViewKey,
      );
      await tester.drag(logsScrollView, const Offset(0, -1800));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.drag(logsScrollView, const Offset(0, -1800));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_older_loading$suffix.png',
        ),
      );

      fakeSupabase.shouldDelayOperations = false;
      fakeSupabase.completer!.complete();
      await tester.pumpAndSettle();
    });

    // CUJ 11 screen 4.
    testWidgets('first-load error again after try again', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      fakeSupabase.shouldThrowOnSelectPaginated = true;
      fakeSupabase.selectPaginatedExceptionType = SupabaseExceptionType.timeout;

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(CostEstimationLogsList.errorRetryButtonKey));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_first_load_error_repeat$suffix.png',
        ),
      );
    });

    // CUJ 11 screen 12.
    testWidgets('load-more error again after retry', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);

      final pageSize = CostEstimationLogRepositoryImpl.defaultPageSize;
      seedLogs(
        LogTestDataFactory.createLogDataList(
          count: pageSize + 1,
          estimateId: estimateId,
        ),
      );

      await pumpLogsList(tester, theme: theme);
      await tester.pumpAndSettle();

      fakeSupabase.shouldThrowOnSelectPaginated = true;
      fakeSupabase.selectPaginatedExceptionType = SupabaseExceptionType.timeout;

      final logsScrollView = find.byKey(
        CostEstimationLogsList.logsScrollViewKey,
      );
      final logsScrollable = find.descendant(
        of: logsScrollView,
        matching: find.byType(Scrollable),
      );
      await tester.drag(logsScrollView, const Offset(0, -1800));
      await tester.pumpAndSettle();

      final retry = find.byKey(CostEstimationLogsList.loadMoreRetryButtonKey);
      await tester.scrollUntilVisible(
        retry,
        300,
        scrollable: logsScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        retry,
        300,
        scrollable: logsScrollable,
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_estimation_logs_list/${size.width}x${size.height}/logs_list_load_more_error_repeat$suffix.png',
        ),
      );
    });
  });
}
