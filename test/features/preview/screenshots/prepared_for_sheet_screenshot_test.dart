import 'dart:async';

import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/pages/preview_page.dart';
import 'package:construculator/features/preview/presentation/widgets/document_letterhead.dart';
import 'package:construculator/features/preview/presentation/widgets/prepared_for_sheet.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/testing/fake_company_letterhead_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact_role.dart';
import 'package:construculator/libraries/project/domain/repositories/project_contact_repository.dart';
import 'package:construculator/libraries/project/testing/fake_project_contact_repository.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();

  late StreamController<Either<Failure, CostEstimate>> estimateStream;
  late FakeSentEstimateRepository fakeSent;
  late FakeCostEstimationRepository fakeEstimates;
  late FakeProjectContactRepository fakeContacts;

  setUpAll(loadAppFontsAll);

  setUp(() {
    estimateStream = StreamController<Either<Failure, CostEstimate>>();
    fakeSent = FakeSentEstimateRepository();
    fakeContacts = FakeProjectContactRepository();
    fakeEstimates = FakeCostEstimationRepository()
      ..watchEstimationStream = estimateStream.stream;
    final fakeLines = FakeMarkupLinesRepository()..setLines(estimateId, lines);
    Modular.init(
      PreviewTestModule(FakeAppBootstrapFactory.create(), fakeLines),
    );
    startTestSession();
    Modular.replaceInstance<CostEstimationRepository>(fakeEstimates);
    Modular.replaceInstance<CompanyLetterheadRepository>(
      FakeCompanyLetterheadRepository(),
    );
    Modular.replaceInstance<ProjectContactRepository>(
      fakeContacts
        ..contacts = const Right([
          ProjectContact(
            id: 'judy',
            projectId: 'project-1',
            name: 'Judy Smith',
            role: ProjectContactRole.homeowner,
            email: 'judy@example.com',
          ),
          ProjectContact(
            id: 'marco',
            projectId: 'project-1',
            name: 'Marco Reyes',
            role: ProjectContactRole.architect,
            email: 'marco@example.com',
          ),
        ]),
    );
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
    String? preparedFor = 'Judy Smith',
  }) => CostEstimate.defaultEstimate(
    id: estimateId,
    estimateName: 'Bedroom 2 — flooring & drywall',
    markupConfiguration: fifteenPercent,
    showMarkup: showMarkup,
  ).copyWith(preparedForName: preparedFor);

  Future<void> openPage(
    WidgetTester tester,
    ThemeData theme,
    CostEstimate shown,
  ) async {
    tester.view.physicalSize = size;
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
          companyNameBlocFactory: () => Modular.get<CompanyNameBloc>(),
          preparedForBlocFactory: () => Modular.get<PreparedForBloc>(),
        ),
      ),
    );
    estimateStream.add(Right(shown));
    await tester.pumpAndSettle();
  }

  screenshotThemeGroups('PreparedForSheet Screenshot Tests', (theme, suffix) {
    testWidgets('the sheet over a named document', (tester) async {
      const testName = 'prepared_for_sheet';
      await openPage(tester, theme, estimate());

      await tester.tap(find.byKey(DocumentLetterhead.editPreparedForKey));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );
    });

    testWidgets('a pick that did not save', (tester) async {
      const testName = 'prepared_for_sheet_failed';
      fakeEstimates.saveResult = Left(UnexpectedFailure());
      await openPage(tester, theme, estimate(preparedFor: null));
      await tester.tap(
        find.byKey(DocumentLetterhead.preparedForPlaceholderKey),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(PreparedForSheet.rowKey('judy')));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );
    });
  });
}
