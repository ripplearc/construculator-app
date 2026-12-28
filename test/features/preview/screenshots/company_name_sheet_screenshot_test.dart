import 'dart:async';

import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_message_bloc/company_name_message_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/pages/preview_page.dart';
import 'package:construculator/features/preview/presentation/widgets/company_name_sheet.dart';
import 'package:construculator/features/preview/presentation/widgets/document_letterhead.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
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
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/screenshot/font_loader.dart';
import '../../../utils/start_test_session.dart';
import '../company_name_phone.dart';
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
  late FakePowerSyncDatabaseWrapper phone;
  late FakeSentEstimateRepository fakeSent;

  setUpAll(loadAppFontsAll);

  setUp(() {
    estimateStream = StreamController<Either<Failure, CostEstimate>>();
    fakeSent = FakeSentEstimateRepository();
    final fakeEstimates = FakeCostEstimationRepository()
      ..watchEstimationStream = estimateStream.stream;
    final fakeLines = FakeMarkupLinesRepository()..setLines(estimateId, lines);
    Modular.init(
      PreviewTestModule(
        FakeAppBootstrapFactory.create(
          supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl())
            ..setInternalUserId('user-1'),
        ),
        fakeLines,
      ),
    );
    startTestSession();
    phone = phoneWithCompany();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(phone);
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
    phone.dispose();
  });

  CostEstimate estimate({
    bool showMarkup = false,
    String? companyName = 'Rivera Drywall & Finish',
  }) => CostEstimate.defaultEstimate(
    id: estimateId,
    estimateName: 'Bedroom 2 — flooring & drywall',
    markupConfiguration: fifteenPercent,
    showMarkup: showMarkup,
  ).copyWith(preparedForName: 'Judy Smith', companyName: companyName);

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
          companyNameMessageBlocFactory: () =>
              Modular.get<CompanyNameMessageBloc>(),
          preparedForBlocFactory: () => Modular.get<PreparedForBloc>(),
        ),
      ),
    );
    estimateStream.add(Right(shown));
    await tester.pumpAndSettle();
  }

  Future<void> matchesGolden(String testName, String suffix) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile(
      'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
    ),
  );

  screenshotThemeGroups('CompanyNameSheet Screenshot Tests', (theme, suffix) {
    testWidgets('the sheet over a named document', (tester) async {
      await openPage(tester, theme, estimate());

      await tester.tap(find.byKey(DocumentLetterhead.editCompanyNameKey));
      await tester.pumpAndSettle();

      await matchesGolden('company_name_sheet', suffix);
    });

    testWidgets('the empty sheet', (tester) async {
      await openPage(tester, theme, estimate(companyName: null));

      await tester.tap(
        find.byKey(DocumentLetterhead.companyNamePlaceholderKey),
      );
      await tester.pumpAndSettle();

      await matchesGolden('company_name_sheet_empty', suffix);
    });

    testWidgets('the draft list and the hint at the limit', (tester) async {
      const testName = 'company_name_sheet_drafts';
      phone.stubGetAll(
        'SELECT id, estimate_name, prepared_for_name, company_name, '
        'updated_at FROM cost_estimates WHERE creator_user_id = ? OR id = ?',
        [
          for (final (id, name, client) in [
            ('draft-1', 'Kitchen refresh', 'Mark Lee'),
            ('draft-2', 'Garage floor', null),
          ])
            {
              'id': id,
              'estimate_name': name,
              'prepared_for_name': client,
              'updated_at': '2026-05-01 10:00:00.000Z',
            },
        ],
      );
      await openPage(tester, theme, estimate());
      await tester.tap(find.byKey(DocumentLetterhead.editCompanyNameKey));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byKey(CompanyNameSheet.fieldKey),
          matching: find.byType(EditableText),
        ),
        'Rivera Drywall, Flooring, Painting and Finishing of Anywhere',
      );
      await tester.pumpAndSettle();

      await matchesGolden(testName, suffix);
    });

    testWidgets('the message after a save, and after a failed Undo', (
      tester,
    ) async {
      const testName = 'company_name_message';
      phone.stubGetAll(
        'SELECT id, estimate_name, prepared_for_name, company_name, '
        'updated_at FROM cost_estimates WHERE creator_user_id = ? OR id = ?',
        [
          for (final (id, name, client) in [
            ('draft-1', 'Kitchen refresh', 'Mark Lee'),
            ('draft-2', 'Garage floor', null),
          ])
            {
              'id': id,
              'estimate_name': name,
              'prepared_for_name': client,
              'updated_at': '2026-05-01 10:00:00.000Z',
            },
        ],
      );
      await openPage(tester, theme, estimate());
      await tester.tap(find.byKey(DocumentLetterhead.editCompanyNameKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(CompanyNameSheet.fieldKey),
          matching: find.byType(EditableText),
        ),
        'Rivera Drywall',
      );
      await tester.pump();
      await tester.tap(find.byKey(CompanyNameSheet.saveKey));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );

      await tester.tap(find.text(AppLocalizationsEn().previewNameUndo));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/${testName}_undone$suffix.png',
        ),
      );

      phone.writeTransactionError = Exception('disk');
      await tester.tap(find.text(AppLocalizationsEn().previewNameRedo));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/${testName}_failed$suffix.png',
        ),
      );
    });

    testWidgets('the sheet when the save fails', (tester) async {
      const testName = 'company_name_sheet_failed';
      phone.writeTransactionError = Exception('disk');
      await openPage(tester, theme, estimate());
      await tester.tap(find.byKey(DocumentLetterhead.editCompanyNameKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(CompanyNameSheet.fieldKey),
          matching: find.byType(EditableText),
        ),
        'Rivera Drywall',
      );
      await tester.pump();
      await tester.tap(find.byKey(CompanyNameSheet.saveKey));
      await tester.pumpAndSettle();

      await matchesGolden(testName, suffix);
    });
  });
}
