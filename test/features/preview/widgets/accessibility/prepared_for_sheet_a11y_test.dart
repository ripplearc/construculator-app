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
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../../../utils/start_test_session.dart';
import '../../preview_test_module.dart';

void main() {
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
  late FakeProjectContactRepository fakeContacts;

  CostEstimate estimate({String? preparedFor}) => CostEstimate.defaultEstimate(
    id: estimateId,
    estimateName: 'Bedroom 2',
    markupConfiguration: tenPercent,
  ).copyWith(preparedForName: preparedFor);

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
    fakeContacts = FakeProjectContactRepository();
    Modular.replaceInstance<ProjectContactRepository>(fakeContacts);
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

  setUp(() {
    fakeContacts.contacts = const Right([
      ProjectContact(
        id: 'judy',
        projectId: 'project-1',
        name: 'Judy Smith',
        role: ProjectContactRole.homeowner,
        email: 'judy@example.com',
      ),
    ]);
  });

  for (final theme in kA11yTestThemes) {
    testWidgets('meets guidelines in the ${theme.brightness.name} theme', (
      tester,
    ) async {
      await setupA11yTest(tester);
      await tester.pumpWidget(makeTestableWidget(theme: theme));
      estimateStream.add(Right(estimate(preparedFor: 'Judy Smith')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(DocumentLetterhead.editPreparedForKey));
      await tester.pumpAndSettle();

      await expectMeetsTapTargetAndLabelGuidelines(
        tester,
        find.byKey(PreparedForSheet.rowKey('judy')),
      );
      await expectMeetsTapTargetAndLabelGuidelines(
        tester,
        find.byKey(PreparedForSheet.removeKey),
      );
    });
  }
}
