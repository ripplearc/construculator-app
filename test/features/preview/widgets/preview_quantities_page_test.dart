import 'dart:async';

import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/pages/preview_page.dart';
import 'package:construculator/features/preview/presentation/widgets/detail_level_switch.dart';
import 'package:construculator/features/preview/presentation/widgets/document_letterhead.dart';
import 'package:construculator/features/preview/presentation/widgets/document_price_list.dart';
import 'package:construculator/features/preview/presentation/widgets/document_quantity_list.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_document_view.dart';
import 'package:construculator/features/preview/presentation/widgets/quantities_note_banner.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_quantity_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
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
  const sheetKey = Key('fake_markup_sheet');
  const quantityLines = [
    QuantityLine(
      id: 'flooring',
      category: MarkupCategory.material,
      name: 'Flooring — floor area',
      quantity: 410.67,
      unit: QuantityUnit.squareFeet,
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
  ];
  const fifteenPercent = MarkupConfiguration(
    overallType: MarkupType.overall,
    overallValue: MarkupValue(type: MarkupValueType.percentage, value: 15),
  );

  late FakeCostEstimationRepository fakeEstimates;
  late FakeQuantityLinesRepository fakeQuantityLines;
  late FakeSentEstimateRepository fakeSent;
  late FakeDeviceSpaceStorageService fakeDeviceSpace;
  late StreamController<Either<Failure, CostEstimate>> estimateStream;

  CostEstimate estimate({EstimateDetailLevel? level}) =>
      CostEstimate.defaultEstimate(
        id: estimateId,
        estimateName: 'Bedroom 2',
        detailLevel: level,
        markupConfiguration: fifteenPercent,
      );

  setUpAll(() async {
    await loadAppFontsAll();
    CoreToast.disableTimers();
  });
  tearDownAll(CoreToast.enableTimers);

  setUp(() {
    fakeEstimates = FakeCostEstimationRepository();
    fakeQuantityLines = FakeQuantityLinesRepository()
      ..setLines(estimateId, quantityLines);
    fakeSent = FakeSentEstimateRepository();
    fakeDeviceSpace = FakeDeviceSpaceStorageService();
    estimateStream = StreamController<Either<Failure, CostEstimate>>();
    fakeEstimates
      ..watchEstimationStream = estimateStream.stream
      ..saveResult = Right(estimate());
    Modular.init(
      PreviewTestModule(
        FakeAppBootstrapFactory.create(),
        FakeMarkupLinesRepository()..setLines(estimateId, const []),
        quantityLines: fakeQuantityLines,
      ),
    );
    startTestSession();
    Modular.replaceInstance<CostEstimationRepository>(fakeEstimates);
    Modular.replaceInstance<SentEstimateRepository>(fakeSent);
    Modular.replaceInstance<DeviceSpaceStorageService>(fakeDeviceSpace);
    Modular.replaceInstance<Clock>(FakeClockImpl(DateTime(2026, 6, 1)));
  });

  tearDown(() {
    unawaited(estimateStream.close());
    Modular.destroy();
    fakeDeviceSpace.reset();
  });

  Widget makeTestableWidget() => MaterialApp(
    theme: createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: PreviewPage(
      estimateId: estimateId,
      router: FakeAppRouter(),
      blocFactory: () => Modular.get<PreviewBloc>(),
      markupSheet: const SizedBox(key: sheetKey, height: 40),
    ),
  );

  Future<void> openPage(
    WidgetTester tester, {
    EstimateDetailLevel level = EstimateDetailLevel.quantities,
  }) async {
    await setupA11yTest(tester);
    await tester.pumpWidget(makeTestableWidget());
    estimateStream.add(Right(estimate(level: level)));
    await tester.pumpAndSettle();
  }

  group('at the Quantities level', () {
    testWidgets('prints the quantities, the order lines and no price', (
      tester,
    ) async {
      await openPage(tester);

      expect(
        find.text('410.67 ${l10n.previewUnitSymbolSquareFeet}'),
        findsOneWidget,
      );
      expect(
        find.text('13.25 ${l10n.previewUnitWordSheets(13.25)}'),
        findsOneWidget,
      );
      expect(
        find.text(
          l10n.previewOrderLine('15 ${l10n.previewUnitWordSheets(15)}'),
        ),
        findsOneWidget,
      );
      expect(find.text('3 ${l10n.previewUnitWordRolls(3)}'), findsOneWidget);
      expect(
        find.byKey(
          DocumentQuantityList.orderLineKey(MarkupCategory.material, 2),
        ),
        findsNothing,
      );
      expect(find.byKey(DocumentPriceList.totalKey), findsNothing);
      expect(find.textContaining(r'$'), findsNothing);
    });

    testWidgets('shows the blue note in place of the Markup sheet', (
      tester,
    ) async {
      await openPage(tester);

      expect(find.byKey(QuantitiesNoteBanner.noteKey), findsOneWidget);
      expect(
        find.text(l10n.previewQuantitiesNotePercentUnnamed('15')),
        findsOneWidget,
      );
      expect(find.byKey(sheetKey), findsNothing);
    });

    testWidgets('leaves out Terms and Valid until', (tester) async {
      await openPage(tester);

      expect(find.byKey(PreviewDocumentView.termsKey), findsNothing);
      expect(find.byKey(DocumentLetterhead.validUntilKey), findsNothing);
    });

    testWidgets('keeps the markup sheet at the other levels', (tester) async {
      await openPage(tester, level: EstimateDetailLevel.summary);

      expect(find.byKey(sheetKey), findsOneWidget);
      expect(find.byKey(QuantitiesNoteBanner.noteKey), findsNothing);
    });

    testWidgets('a tap on Quantities swaps the sheet for the note', (
      tester,
    ) async {
      await openPage(tester, level: EstimateDetailLevel.summary);

      await tester.tap(
        find.byKey(
          DetailLevelSwitch.segmentKey(EstimateDetailLevel.quantities),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(sheetKey), findsNothing);
      expect(find.byKey(QuantitiesNoteBanner.noteKey), findsOneWidget);
      expect(
        find.text('13.25 ${l10n.previewUnitWordSheets(13.25)}'),
        findsOneWidget,
      );
    });

    testWidgets('a tap back on Summary brings the sheet back', (tester) async {
      await openPage(tester);

      await tester.tap(
        find.byKey(DetailLevelSwitch.segmentKey(EstimateDetailLevel.summary)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(sheetKey), findsOneWidget);
      expect(find.byKey(QuantitiesNoteBanner.noteKey), findsNothing);
    });

    testWidgets('names the scope on the copy that was sent', (tester) async {
      fakeSent.setSnapshot(
        estimateId,
        SentEstimateSnapshot(
          referenceNumber: 1042,
          sentAt: DateTime(2026, 4, 22, 9, 30),
          content: PreviewContent(
            estimateName: 'Bedroom 2',
            lines: const [],
            quantityLines: quantityLines,
            markupConfiguration: fifteenPercent,
            showMarkup: false,
            detailLevel: EstimateDetailLevel.quantities,
          ),
        ),
      );

      await openPage(tester);

      expect(
        find.text(l10n.previewScopeReferenceLine('1042', 'Apr 22, 2026')),
        findsOneWidget,
      );
      expect(
        find.text(l10n.previewReferenceLine('1042', 'Apr 22, 2026')),
        findsNothing,
      );
    });

    testWidgets('a draft has no reference line', (tester) async {
      await openPage(tester);

      expect(find.byKey(DocumentLetterhead.referenceKey), findsNothing);
    });
  });
}
