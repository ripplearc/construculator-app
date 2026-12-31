import 'dart:async';

import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/pages/preview_page.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_quantity_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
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

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/screenshot/font_loader.dart';
import '../../../utils/start_test_session.dart';
import '../preview_test_module.dart';

void main() {
  const size = Size(390, 844);
  const tallSize = Size(390, 1100);
  const ratio = 1.0;
  const estimateId = 'test-id';
  const fifteenPercent = MarkupConfiguration(
    overallType: MarkupType.overall,
    overallValue: MarkupValue(type: MarkupValueType.percentage, value: 15),
  );
  const lines = [
    MarkupLine(
      id: 'material',
      category: MarkupCategory.material,
      quantity: 410.67,
      unitPriceCents: 250,
    ),
    MarkupLine(
      id: 'labor',
      category: MarkupCategory.labor,
      quantity: 16,
      unitPriceCents: 5200,
    ),
    MarkupLine(
      id: 'equipment',
      category: MarkupCategory.equipment,
      quantity: 4,
      unitPriceCents: 14500,
    ),
  ];
  const quantityLines = [
    QuantityLine(
      id: 'flooring',
      category: MarkupCategory.material,
      name: 'Flooring — floor area',
      quantity: 410.67,
      unit: QuantityUnit.squareFeet,
    ),
    QuantityLine(
      id: 'paint',
      category: MarkupCategory.material,
      name: 'Interior paint · ProClassic',
      quantity: 3,
      unit: QuantityUnit.gallons,
      wastePercent: 10,
    ),
    QuantityLine(
      id: 'drywall',
      category: MarkupCategory.material,
      name: 'Drywall sheets ½"',
      quantity: 13.25,
      unit: QuantityUnit.sheets,
      wastePercent: 10,
    ),
    QuantityLine(
      id: 'tape',
      category: MarkupCategory.material,
      name: '3" Seam Tape',
      quantity: 3,
      unit: QuantityUnit.rolls,
    ),
    QuantityLine(
      id: 'crew',
      category: MarkupCategory.labor,
      name: 'Install crew',
      quantity: 16,
      unit: QuantityUnit.hours,
    ),
    QuantityLine(
      id: 'sander',
      category: MarkupCategory.equipment,
      name: 'Floor sander',
      quantity: 4,
      unit: QuantityUnit.days,
    ),
  ];
  TestWidgetsFlutterBinding.ensureInitialized();

  late StreamController<Either<Failure, CostEstimate>> estimateStream;
  late FakeSentEstimateRepository fakeSent;

  setUpAll(loadAppFontsAll);

  setUp(() {
    estimateStream = StreamController<Either<Failure, CostEstimate>>();
    fakeSent = FakeSentEstimateRepository();
    final fakeEstimates = FakeCostEstimationRepository()
      ..watchEstimationStream = estimateStream.stream;
    final fakeLines = FakeMarkupLinesRepository()..setLines(estimateId, lines);
    final fakeQuantityLines = FakeQuantityLinesRepository()
      ..setLines(estimateId, quantityLines);
    Modular.init(
      PreviewTestModule(
        FakeAppBootstrapFactory.create(),
        fakeLines,
        quantityLines: fakeQuantityLines,
      ),
    );
    startTestSession();
    Modular.replaceInstance<CostEstimationRepository>(fakeEstimates);
    Modular.replaceInstance<SentEstimateRepository>(fakeSent);
    Modular.replaceInstance<DeviceSpaceStorageService>(
      FakeDeviceSpaceStorageService(),
    );
    Modular.replaceInstance<Clock>(FakeClockImpl(DateTime(2026, 6, 1)));
  });

  tearDown(() {
    unawaited(estimateStream.close());
    Modular.destroy();
  });

  CostEstimate estimate({
    bool showMarkup = false,
    EstimateDetailLevel? level,
  }) => CostEstimate.defaultEstimate(
    id: estimateId,
    estimateName: 'Bedroom 2 — flooring & drywall',
    detailLevel: level,
    markupConfiguration: fifteenPercent,
    showMarkup: showMarkup,
  );

  Future<void> openPage(
    WidgetTester tester,
    ThemeData theme,
    CostEstimate shown, {
    Size viewSize = size,
  }) async {
    tester.view.physicalSize = viewSize;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PreviewPage(
          estimateId: estimateId,
          router: FakeAppRouter(),
          blocFactory: () => Modular.get<PreviewBloc>(),
        ),
      ),
    );
    estimateStream.add(Right(shown));
    await tester.pumpAndSettle();
  }

  screenshotThemeGroups('PreviewPage Screenshot Tests', (theme, suffix) {
    testWidgets('a draft with the markup in the prices', (tester) async {
      const testName = 'preview_draft_summary';
      await openPage(tester, theme, estimate());

      await expectLater(
        find.byType(PreviewPage),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );
    });

    testWidgets('a sent estimate changed since, with the markup as its own '
        'line', (tester) async {
      const testName = 'preview_sent_changed_markup_line';
      fakeSent.setSnapshot(
        estimateId,
        SentEstimateSnapshot(
          referenceNumber: 1042,
          sentAt: DateTime(2026, 4, 22, 9, 30),
          linkRecipientName: 'Judy Smith',
          content: PreviewContent(
            estimateName: 'Bedroom 2 — flooring & drywall',
            lines: lines,
            quantityLines: const [],
            markupConfiguration: fifteenPercent,
            showMarkup: false,
            detailLevel: EstimateDetailLevel.summary,
          ),
        ),
      );
      await openPage(tester, theme, estimate(showMarkup: true));

      await expectLater(
        find.byType(PreviewPage),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );
    });

    testWidgets('a draft at the Quantities level', (tester) async {
      const testName = 'preview_draft_quantities';
      await openPage(
        tester,
        theme,
        estimate(level: EstimateDetailLevel.quantities),
      );

      await expectLater(
        find.byType(PreviewPage),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );
    });

    testWidgets('a sent copy at the Quantities level', (tester) async {
      const testName = 'preview_sent_quantities';
      fakeSent.setSnapshot(
        estimateId,
        SentEstimateSnapshot(
          referenceNumber: 1042,
          sentAt: DateTime(2026, 4, 22, 9, 30),
          content: PreviewContent(
            estimateName: 'Bedroom 2 — flooring & drywall',
            lines: lines,
            quantityLines: quantityLines,
            markupConfiguration: fifteenPercent,
            showMarkup: false,
            detailLevel: EstimateDetailLevel.quantities,
          ),
        ),
      );
      await openPage(
        tester,
        theme,
        estimate(level: EstimateDetailLevel.quantities),
        viewSize: tallSize,
      );

      await expectLater(
        find.byType(PreviewPage),
        matchesGoldenFile(
          'goldens/$testName/${tallSize.width}x${tallSize.height}/$testName$suffix.png',
        ),
      );
    });
  });
}
