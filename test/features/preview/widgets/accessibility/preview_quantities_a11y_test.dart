import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/pages/preview_page.dart';
import 'package:construculator/features/preview/presentation/widgets/document_quantity_list.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_bottom_bar.dart';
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

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../../../utils/start_test_session.dart';
import '../../preview_test_module.dart';

void main() {
  final l10n = AppLocalizationsEn();

  const estimateId = 'test-id';
  late FakeDeviceSpaceStorageService fakeDeviceSpace;
  late StreamController<Either<Failure, CostEstimate>> estimateStream;

  setUpAll(loadAppFontsAll);

  setUp(() {
    fakeDeviceSpace = FakeDeviceSpaceStorageService();
    estimateStream = StreamController<Either<Failure, CostEstimate>>();
    final estimate = CostEstimate.defaultEstimate(
      id: estimateId,
      detailLevel: EstimateDetailLevel.quantities,
    );
    final fakeEstimates = FakeCostEstimationRepository()
      ..watchEstimationStream = estimateStream.stream
      ..saveResult = Right(estimate);
    final fakeQuantityLines = FakeQuantityLinesRepository()
      ..setLines(estimateId, const [
        QuantityLine(
          id: 'drywall',
          category: MarkupCategory.material,
          name: 'Drywall sheets',
          quantity: 13.25,
          unit: QuantityUnit.sheets,
          wastePercent: 10,
        ),
      ]);
    Modular.init(
      PreviewTestModule(
        FakeAppBootstrapFactory.create(),
        FakeMarkupLinesRepository()..setLines(estimateId, const []),
        quantityLines: fakeQuantityLines,
      ),
    );
    startTestSession();
    Modular.replaceInstance<CostEstimationRepository>(fakeEstimates);
    Modular.replaceInstance<SentEstimateRepository>(
      FakeSentEstimateRepository(),
    );
    Modular.replaceInstance<DeviceSpaceStorageService>(fakeDeviceSpace);
    Modular.replaceInstance<Clock>(FakeClockImpl(DateTime(2026, 6, 1)));
    estimateStream.add(Right(estimate));
  });

  tearDown(() {
    unawaited(estimateStream.close());
    Modular.destroy();
    fakeDeviceSpace.reset();
  });

  Widget makeTestableWidget({required ThemeData theme}) => MaterialApp(
    theme: theme,
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: PreviewPage(
      estimateId: estimateId,
      router: FakeAppRouter(),
      blocFactory: () => Modular.get<PreviewBloc>(),
    ),
  );

  group('PreviewPage at the Quantities level – accessibility', () {
    testWidgets(
      'Continue to send under the note meets the guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester, screenSize: const Size(400, 1400));
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => makeTestableWidget(theme: theme),
          find.byKey(PreviewBottomBar.continueKey),
          // The pixel contrast check misreads sparse text; the colour pairs are
          // measured in preview_colors_contrast_test.dart.
          checkTextContrast: false,
        );
      },
    );

    testWidgets('a quantity row reads as one item with its order line', (
      tester,
    ) async {
      await setupA11yTest(tester, screenSize: const Size(400, 1400));
      await tester.pumpWidget(makeTestableWidget(theme: createTestTheme()));
      await tester.pumpAndSettle();

      final semantics = tester.getSemantics(
        find.byKey(DocumentQuantityList.rowKey(MarkupCategory.material, 0)),
      );

      expect(semantics.label, contains('Drywall sheets'));
      expect(semantics.label, contains('13.25 sheets'));
      expect(
        semantics.label,
        contains(l10n.previewOrderLine('15 ${l10n.previewUnitWordSheets(15)}')),
      );
    });

    testWidgets('a category heading is announced as a heading', (tester) async {
      await setupA11yTest(tester, screenSize: const Size(400, 1400));
      await tester.pumpWidget(makeTestableWidget(theme: createTestTheme()));
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(
          find.byKey(DocumentQuantityList.headingKey(MarkupCategory.material)),
        ),
        matchesSemantics(isHeader: true, label: 'Materials'),
      );
    });

    testWidgets('the note is read aloud and is not a control', (tester) async {
      await setupA11yTest(tester, screenSize: const Size(400, 1400));
      await tester.pumpWidget(makeTestableWidget(theme: createTestTheme()));
      await tester.pumpAndSettle();

      final semantics = tester.getSemantics(
        find.byKey(QuantitiesNoteBanner.noteKey),
      );

      expect(semantics.label, l10n.previewQuantitiesNotePercentUnnamed('10'));
      expect(
        semantics.getSemanticsData().hasAction(SemanticsAction.tap),
        isFalse,
      );
    });
  });
}
