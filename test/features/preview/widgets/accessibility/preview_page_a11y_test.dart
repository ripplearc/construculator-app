import 'dart:async';

import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/pages/preview_page.dart';
import 'package:construculator/features/preview/presentation/widgets/detail_level_switch.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_bottom_bar.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_top_bar.dart';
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
    final estimate = CostEstimate.defaultEstimate(id: estimateId);
    final fakeEstimates = FakeCostEstimationRepository()
      ..watchEstimationStream = estimateStream.stream
      ..saveResult = Right(estimate);
    final fakeLines = FakeMarkupLinesRepository()
      ..setLines(estimateId, const [
        MarkupLine(
          id: 'line-1',
          category: MarkupCategory.material,
          quantity: 10,
          unitPriceCents: 10000,
        ),
      ]);
    Modular.init(
      PreviewTestModule(FakeAppBootstrapFactory.create(), fakeLines),
    );
    startTestSession();
    Modular.replaceInstance<CostEstimationRepository>(fakeEstimates);
    Modular.replaceInstance<CompanyLetterheadRepository>(
      FakeCompanyLetterheadRepository(),
    );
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
      companyNameBlocFactory: () => Modular.get<CompanyNameBloc>(),
      preparedForBlocFactory: () => Modular.get<PreparedForBloc>(),
    ),
  );

  group('PreviewPage – accessibility', () {
    testWidgets('the back arrow meets the guidelines in both themes', (
      tester,
    ) async {
      await setupA11yTest(tester, screenSize: const Size(400, 1400));
      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeTestableWidget(theme: theme),
        find.byKey(PreviewTopBar.backKey),
        checkTextContrast: false,
      );
    });

    testWidgets('each level button meets the guidelines in both themes', (
      tester,
    ) async {
      await setupA11yTest(tester, screenSize: const Size(400, 1400));
      for (final level in EstimateDetailLevel.values) {
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => makeTestableWidget(theme: theme),
          find.byKey(DetailLevelSwitch.segmentKey(level)),
          checkTextContrast: false,
        );
      }
    });

    testWidgets('Continue to send meets the guidelines in both themes', (
      tester,
    ) async {
      await setupA11yTest(tester, screenSize: const Size(400, 1400));
      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeTestableWidget(theme: theme),
        find.byKey(PreviewBottomBar.continueKey),
        checkTextContrast: false,
      );
    });

    testWidgets('the level switch is named for screen readers', (tester) async {
      await setupA11yTest(tester, screenSize: const Size(400, 1400));
      await tester.pumpWidget(makeTestableWidget(theme: createTestTheme()));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel(l10n.previewLevelSwitchLabel),
        findsOneWidget,
      );
    });
  });
}
