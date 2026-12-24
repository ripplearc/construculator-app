import 'dart:async';

import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/pages/preview_page.dart';
import 'package:construculator/features/preview/presentation/widgets/detail_level_switch.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_bottom_bar.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_status_pill.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_top_bar.dart';
import 'package:construculator/features/preview/presentation/widgets/send_status_notice.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/testing/fake_company_letterhead_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/a11y/a11y_guidelines.dart';
import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/screenshot/font_loader.dart';
import '../../../utils/start_test_session.dart';
import '../preview_test_module.dart';

void main() {
  final l10n = AppLocalizationsEn();

  const estimateId = 'test-id';
  const line = MarkupLine(
    id: 'line-1',
    category: MarkupCategory.material,
    quantity: 10,
    unitPriceCents: 10000,
  );
  const tenPercent = MarkupConfiguration(
    overallType: MarkupType.overall,
    overallValue: MarkupValue(type: MarkupValueType.percentage, value: 10),
  );

  late FakeCostEstimationRepository fakeEstimates;
  late FakeMarkupLinesRepository fakeLines;
  late FakeSentEstimateRepository fakeSent;
  late FakeDeviceSpaceStorageService fakeDeviceSpace;
  late FakeAppRouter fakeRouter;
  late StreamController<Either<Failure, CostEstimate>> estimateStream;

  CostEstimate estimate({bool showMarkup = false}) =>
      CostEstimate.defaultEstimate(
        id: estimateId,
        estimateName: 'Bedroom 2',
        markupConfiguration: tenPercent,
        showMarkup: showMarkup,
      );

  setUpAll(() async {
    await loadAppFontsAll();
    CoreToast.disableTimers();
  });
  tearDownAll(CoreToast.enableTimers);

  setUp(() {
    fakeEstimates = FakeCostEstimationRepository();
    fakeLines = FakeMarkupLinesRepository()..setLines(estimateId, [line]);
    fakeSent = FakeSentEstimateRepository();
    fakeDeviceSpace = FakeDeviceSpaceStorageService();
    fakeRouter = FakeAppRouter();
    estimateStream = StreamController<Either<Failure, CostEstimate>>();
    fakeEstimates
      ..watchEstimationStream = estimateStream.stream
      ..saveResult = Right(estimate());
    Modular.init(
      PreviewTestModule(FakeAppBootstrapFactory.create(), fakeLines),
    );
    startTestSession();
    Modular.replaceInstance<CostEstimationRepository>(fakeEstimates);
    Modular.replaceInstance<CompanyLetterheadRepository>(
      FakeCompanyLetterheadRepository(),
    );
    Modular.replaceInstance<SentEstimateRepository>(fakeSent);
    Modular.replaceInstance<DeviceSpaceStorageService>(fakeDeviceSpace);
    Modular.replaceInstance<Clock>(FakeClockImpl(DateTime(2026, 6, 1)));
  });

  tearDown(() {
    unawaited(estimateStream.close());
    Modular.destroy();
    fakeDeviceSpace.reset();
  });

  Widget makeTestableWidget({ThemeData? theme}) => MaterialApp(
    theme: theme ?? createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: PreviewPage(
      estimateId: estimateId,
      router: fakeRouter,
      blocFactory: () => Modular.get<PreviewBloc>(),
      companyNameBlocFactory: () => Modular.get<CompanyNameBloc>(),
      preparedForBlocFactory: () => Modular.get<PreparedForBloc>(),
    ),
  );

  Future<void> openPage(WidgetTester tester) async {
    await setupA11yTest(tester);
    await tester.pumpWidget(makeTestableWidget());
    estimateStream.add(Right(estimate()));
    await tester.pumpAndSettle();
  }

  group('a draft', () {
    testWidgets('opens at the Summary level with the Draft pill', (
      tester,
    ) async {
      await openPage(tester);

      expect(find.text(l10n.previewTitleUnnamed), findsOneWidget);
      expect(find.byKey(PreviewStatusPill.draftKey), findsOneWidget);
      expect(find.text(l10n.previewStatusDraft), findsOneWidget);
      expect(find.text(l10n.previewLevelLineSummaryUnnamed), findsOneWidget);
      expect(find.byKey(SendStatusNotice.noticeKey), findsNothing);
    });

    testWidgets('shows Continue to send', (tester) async {
      await openPage(tester);

      expect(find.byKey(PreviewBottomBar.continueKey), findsOneWidget);
      expect(find.text(l10n.previewContinueToSend), findsOneWidget);
    });

    testWidgets('goes back from the back arrow', (tester) async {
      await openPage(tester);

      await tester.tap(find.byKey(PreviewTopBar.backKey));

      expect(fakeRouter.popCalls, 1);
    });

    testWidgets('a tap on a level changes the line and saves the level', (
      tester,
    ) async {
      await openPage(tester);

      await tester.tap(
        find.byKey(DetailLevelSwitch.segmentKey(EstimateDetailLevel.detailed)),
      );
      await tester.pumpAndSettle();

      expect(find.text(l10n.previewLevelLineDetailedUnnamed), findsOneWidget);
      expect(fakeEstimates.savedDetailLevels, [EstimateDetailLevel.detailed]);
    });

    testWidgets('says so when the level could not be saved', (tester) async {
      fakeEstimates.saveResult = Left(ServerFailure());
      await openPage(tester);

      await tester.tap(
        find.byKey(
          DetailLevelSwitch.segmentKey(EstimateDetailLevel.quantities),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(l10n.previewLevelSaveFailed), findsOneWidget);
      expect(find.text(l10n.previewLevelLineQuantitiesUnnamed), findsOneWidget);
    });
  });

  group('a sent estimate', () {
    final sentAt = DateTime(2026, 4, 22, 9, 30);

    SentEstimateSnapshot sentSnapshot({String? linkRecipientName}) =>
        SentEstimateSnapshot(
          referenceNumber: 1042,
          sentAt: sentAt,
          linkRecipientName: linkRecipientName,
          content: PreviewContent(
            estimateName: 'Bedroom 2',
            lines: const [line],
            markupConfiguration: tenPercent,
            showMarkup: false,
            detailLevel: EstimateDetailLevel.summary,
          ),
        );

    testWidgets('shows the Sent pill and that nothing changed', (tester) async {
      fakeSent.setSnapshot(estimateId, sentSnapshot());

      await openPage(tester);

      expect(find.byKey(PreviewStatusPill.sentKey), findsOneWidget);
      expect(find.text(l10n.previewStatusSent('Apr 22')), findsOneWidget);
      expect(
        find.text(l10n.previewNoChangesSinceSend('Apr 22')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(l10n.previewStatusSentSemantics('April 22')),
        findsOneWidget,
      );
    });

    testWidgets('adds the year to the pill and the line for an earlier year', (
      tester,
    ) async {
      fakeSent.setSnapshot(
        estimateId,
        SentEstimateSnapshot(
          referenceNumber: 1042,
          sentAt: DateTime(2025, 12, 31, 12),
          content: sentSnapshot().content,
        ),
      );

      await openPage(tester);

      expect(find.text(l10n.previewStatusSent('Dec 31, 2025')), findsOneWidget);
      expect(
        find.text(l10n.previewNoChangesSinceSend('Dec 31, 2025')),
        findsOneWidget,
      );
    });

    testWidgets('says the changes wait for the next send', (tester) async {
      fakeSent.setSnapshot(estimateId, sentSnapshot());
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget());
      estimateStream.add(Right(estimate(showMarkup: true)));
      await tester.pumpAndSettle();

      expect(find.text(l10n.previewChangedAfterSendNoOne), findsOneWidget);
    });

    testWidgets('names the person a link went to', (tester) async {
      fakeSent.setSnapshot(
        estimateId,
        sentSnapshot(linkRecipientName: 'Judy Smith'),
      );
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget());
      estimateStream.add(Right(estimate(showMarkup: true)));
      await tester.pumpAndSettle();

      expect(
        find.text(l10n.previewChangedAfterSendNamed('Judy')),
        findsOneWidget,
      );
    });
  });

  group('loading and failing', () {
    testWidgets('shows a loading indicator until the estimate arrives', (
      tester,
    ) async {
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget());
      await tester.pump();

      expect(find.byKey(PreviewPage.loadingKey), findsOneWidget);
    });

    testWidgets('goes back from the failed load', (tester) async {
      fakeLines.failure = ServerFailure();
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(PreviewTopBar.backKey));

      expect(fakeRouter.popCalls, 1);
    });

    testWidgets('offers a retry when the document cannot be built', (
      tester,
    ) async {
      fakeLines.failure = ServerFailure();
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(PreviewPage.failureKey), findsOneWidget);

      fakeLines.failure = null;
      await tester.tap(find.byKey(PreviewPage.retryKey));
      estimateStream.add(Right(estimate()));
      await tester.pumpAndSettle();

      expect(find.byKey(PreviewPage.failureKey), findsNothing);
      expect(find.text(l10n.previewTitleUnnamed), findsOneWidget);
    });
  });
}
