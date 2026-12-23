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
import 'package:construculator/features/preview/presentation/widgets/preview_bottom_bar.dart';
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
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/a11y/a11y_guidelines.dart';
import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/screenshot/font_loader.dart';
import '../../../utils/start_test_session.dart';
import '../company_name_phone.dart';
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
  late FakePowerSyncDatabaseWrapper phone;

  CostEstimate estimate({String? companyName, String? preparedFor}) =>
      CostEstimate.defaultEstimate(
        id: estimateId,
        estimateName: 'Bedroom 2',
        markupConfiguration: tenPercent,
      ).copyWith(companyName: companyName, preparedForName: preparedFor);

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
    Modular.replaceInstance<DeviceSpaceStorageService>(fakeDeviceSpace);
    Modular.replaceInstance<Clock>(FakeClockImpl(DateTime(2026, 6, 1)));
  });

  tearDown(() {
    unawaited(estimateStream.close());
    Modular.destroy();
    fakeDeviceSpace.reset();
    phone.dispose();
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
      companyNameMessageBlocFactory: () =>
          Modular.get<CompanyNameMessageBloc>(),
      preparedForBlocFactory: () => Modular.get<PreparedForBloc>(),
    ),
  );

  Future<void> openPage(WidgetTester tester, {String? companyName}) async {
    await setupA11yTest(tester);
    await tester.pumpWidget(makeTestableWidget());
    estimateStream.add(Right(estimate(companyName: companyName)));
    await tester.pumpAndSettle();
  }

  final placeholder = find.byKey(DocumentLetterhead.companyNamePlaceholderKey);
  final pencil = find.byKey(DocumentLetterhead.editCompanyNameKey);
  final field = find.descendant(
    of: find.byKey(CompanyNameSheet.fieldKey),
    matching: find.byType(EditableText),
  );
  final save = find.byKey(CompanyNameSheet.saveKey);

  Future<void> showOn(
    WidgetTester tester,
    Size screen, {
    required double keyboard,
  }) async {
    final ratio = tester.view.devicePixelRatio;
    await tester.binding.setSurfaceSize(screen);
    tester.view.physicalSize = screen * ratio;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard * ratio);
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
  }

  Future<void> openSheet(
    WidgetTester tester,
    Finder opener, {
    String? companyName,
  }) async {
    await openPage(tester, companyName: companyName);
    await tester.tap(opener);
    await tester.pumpAndSettle();
  }

  bool saveIsOff(WidgetTester tester) =>
      tester.widget<CoreButton>(save).isDisabled;

  String fieldText(WidgetTester tester) =>
      tester.widget<EditableText>(field).controller.text;

  group('opening', () {
    testWidgets('the placeholder opens an empty focused field', (tester) async {
      await openSheet(tester, placeholder);

      expect(fieldText(tester), isEmpty);
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
      expect(find.byKey(CompanyNameSheet.clearKey), findsNothing);
      expect(saveIsOff(tester), isTrue);
    });

    testWidgets('a tap elsewhere on the letterhead opens the sheet', (
      tester,
    ) async {
      await openSheet(tester, find.byKey(DocumentLetterhead.estimateNameKey));

      expect(find.byKey(CompanyNameSheet.fieldKey), findsOneWidget);
    });

    testWidgets('the pencil opens the sheet with the saved name', (
      tester,
    ) async {
      await openSheet(tester, pencil, companyName: 'Rivera Drywall');

      expect(fieldText(tester), 'Rivera Drywall');
      expect(saveIsOff(tester), isTrue);
    });
  });

  group('Save', () {
    testWidgets('stays off for a name of spaces only', (tester) async {
      await openSheet(tester, placeholder);

      await tester.enterText(field, '   ');
      await tester.pump();

      expect(saveIsOff(tester), isTrue);
    });

    testWidgets('stays off when only spaces at the ends are added', (
      tester,
    ) async {
      await openSheet(tester, pencil, companyName: 'Rivera Drywall');

      await tester.enterText(field, ' Rivera Drywall ');
      await tester.pump();

      expect(saveIsOff(tester), isTrue);
    });

    testWidgets('turns on for a change of case', (tester) async {
      await openSheet(tester, pencil, companyName: 'Rivera Drywall');

      await tester.enterText(field, 'RIVERA Drywall');
      await tester.pump();

      expect(saveIsOff(tester), isFalse);
    });

    testWidgets('saves, closes and prints the name', (tester) async {
      await openSheet(tester, placeholder);

      await tester.enterText(field, 'Rivera Drywall');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(savedAccountNames(phone), ['Rivera Drywall']);
      expect(find.byKey(CompanyNameSheet.fieldKey), findsNothing);
    });

    testWidgets('keeps the sheet open with a message when the save fails', (
      tester,
    ) async {
      phone.writeTransactionError = Exception('disk');
      await openSheet(tester, placeholder);

      await tester.enterText(field, 'Rivera Drywall');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.text(l10n.previewCompanySaveFailed), findsOneWidget);
      expect(fieldText(tester), 'Rivera Drywall');
      expect(saveIsOff(tester), isFalse);
    });

    testWidgets('is not tapped by the Done key', (tester) async {
      await openSheet(tester, placeholder);

      await tester.enterText(field, 'Rivera Drywall');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(savedAccountNames(phone), isEmpty);
      expect(find.byKey(CompanyNameSheet.fieldKey), findsOneWidget);
    });
  });

  group('the field', () {
    testWidgets('stays in place when the first letter is typed', (
      tester,
    ) async {
      await openSheet(tester, placeholder);
      final before = tester.getTopLeft(field);

      await tester.enterText(field, 'R');
      await tester.pump();

      expect(tester.getTopLeft(field), before);
    });

    testWidgets('has a 48 dp clear button that ends with the field line', (
      tester,
    ) async {
      await openSheet(tester, pencil, companyName: 'Rivera Drywall');

      final clear = tester.getRect(find.byKey(CompanyNameSheet.clearKey));
      final line = tester.getRect(find.byKey(CompanyNameSheet.fieldKey));
      expect(clear.size, const Size.square(CoreSpacing.space12));
      expect(clear.right, line.right);
    });

    testWidgets('keeps the first 60 characters of a longer paste', (
      tester,
    ) async {
      await openSheet(tester, placeholder);

      await tester.enterText(field, 'a' * 61);

      expect(fieldText(tester), 'a' * 60);
    });

    testWidgets('is emptied by the clear button', (tester) async {
      await openSheet(tester, pencil, companyName: 'Rivera Drywall');

      await tester.tap(find.byKey(CompanyNameSheet.clearKey));
      await tester.pump();

      expect(fieldText(tester), isEmpty);
      expect(saveIsOff(tester), isTrue);
    });
  });

  group('the draft list', () {
    void seedDrafts(int count) => phone.stubGetAll(
      'SELECT id, estimate_name, prepared_for_name, company_name, '
      'updated_at FROM cost_estimates WHERE creator_user_id = ? OR id = ?',
      [
        for (var i = 1; i <= count; i++)
          {
            'id': 'draft-$i',
            'estimate_name': 'Kitchen $i',
            'prepared_for_name': i == 1 ? 'Mark Lee' : null,
            'updated_at': '2026-12-0$i 10:00:00.000Z',
          },
      ],
    );

    testWidgets('names every other draft before anything is typed', (
      tester,
    ) async {
      seedDrafts(2);

      await openSheet(tester, placeholder);

      expect(find.text(l10n.previewCompanyDraftsHeading(2)), findsOneWidget);
      expect(find.text('\u2022  Kitchen 1 \u00b7 Mark Lee'), findsOneWidget);
      expect(find.text('\u2022  Kitchen 2'), findsOneWidget);
    });

    testWidgets('is left out when there is no other draft', (tester) async {
      await openSheet(tester, placeholder);

      expect(find.byKey(CompanyNameSheet.draftsKey), findsNothing);
    });

    testWidgets('scrolls behind Save when it is longer than the screen', (
      tester,
    ) async {
      seedDrafts(40);
      await openPage(tester);
      await showOn(tester, const Size(390, 844), keyboard: 300);

      await tester.tap(placeholder);
      await tester.pumpAndSettle();

      expect(tester.getBottomLeft(save).dy, 844 - 300 - CoreSpacing.space4);
      await tester.ensureVisible(find.textContaining('Kitchen 40'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kitchen 40').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the limit hint', () {
    final hint = find.byKey(CompanyNameSheet.limitHintKey);

    testWidgets('shows at 60 characters and goes when one is deleted', (
      tester,
    ) async {
      await openSheet(tester, placeholder);

      await tester.enterText(field, 'a' * 60);
      await tester.pump();
      expect(hint, findsOneWidget);

      await tester.enterText(field, 'a' * 59);
      await tester.pump();
      expect(hint, findsNothing);
    });

    testWidgets('goes when the field is left', (tester) async {
      await openSheet(tester, placeholder);
      await tester.enterText(field, 'a' * 60);
      await tester.pump();

      tester.widget<EditableText>(field).focusNode.unfocus();
      await tester.pump();

      expect(hint, findsNothing);
    });
  });

  group('closing', () {
    testWidgets('the close button saves nothing and returns focus', (
      tester,
    ) async {
      await openSheet(tester, pencil, companyName: 'Rivera Drywall');
      await tester.enterText(field, 'Other');

      await tester.tap(find.byKey(CompanyNameSheet.closeKey));
      await tester.pumpAndSettle();

      expect(savedAccountNames(phone), isEmpty);
      expect(find.byKey(CompanyNameSheet.fieldKey), findsNothing);
      final opener = Focus.of(tester.element(pencil), createDependency: false);
      expect(opener.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.byKey(CompanyNameSheet.fieldKey), findsOneWidget);
    });
  });

  group('focus after closing from "Add your company name"', () {
    testWidgets('returns to it, and Enter opens the sheet again', (
      tester,
    ) async {
      await openSheet(tester, placeholder);

      await tester.tap(find.byKey(CompanyNameSheet.closeKey));
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(placeholder)).hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(CompanyNameSheet.fieldKey), findsOneWidget);
    });
  });

  group('a save that finishes after the sheet was dismissed', () {
    testWidgets('leaves the page open', (tester) async {
      final hold = Completer<void>();
      final company = FakeCompanyLetterheadRepository()..hold = hold;
      Modular.replaceInstance<CompanyLetterheadRepository>(company);
      await openSheet(tester, placeholder);
      await tester.enterText(field, 'Rivera');
      await tester.pump();
      await tester.tap(find.byKey(CompanyNameSheet.saveKey));
      await tester.pump();

      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      hold.complete();
      await tester.pumpAndSettle();

      expect(find.byType(PreviewPage), findsOneWidget);
      expect(find.byKey(CompanyNameSheet.fieldKey), findsNothing);
    });
  });

  group('closing without the button', () {
    testWidgets('a tap outside saves nothing', (tester) async {
      await openSheet(tester, placeholder);
      await tester.enterText(field, 'Other');

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byKey(CompanyNameSheet.fieldKey), findsNothing);
      expect(savedAccountNames(phone), isEmpty);
    });

    testWidgets('the system Back saves nothing', (tester) async {
      await openSheet(tester, placeholder);
      await tester.enterText(field, 'Other');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byKey(CompanyNameSheet.fieldKey), findsNothing);
      expect(savedAccountNames(phone), isEmpty);
    });
  });

  testWidgets('the pencil reads Edit company name', (tester) async {
    await openPage(tester, companyName: 'Rivera Drywall');

    expect(find.bySemanticsLabel(l10n.previewEditCompanyName), findsOneWidget);
  });

  group('on a small screen area', () {
    Future<void> openWith(
      WidgetTester tester, {
      FakeViewPadding padding = FakeViewPadding.zero,
      double textScale = 1,
    }) async {
      tester.view.viewPadding = padding;
      tester.view.padding = padding;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSheet(tester, placeholder);
    }

    testWidgets('keeps the last control above a 48 dp navigation bar', (
      tester,
    ) async {
      final inset = 48 * tester.view.devicePixelRatio;

      await openWith(tester, padding: FakeViewPadding(bottom: inset));

      final screenBottom = tester.getSize(find.byType(MaterialApp)).height;
      expect(
        tester.getBottomLeft(find.byKey(CompanyNameSheet.saveKey)).dy,
        lessThanOrEqualTo(screenBottom - 48),
      );
    });

    for (final failed in [false, true]) {
      testWidgets('keeps the field above the keyboard in landscape'
          '${failed ? ' with the failure line' : ''}', (tester) async {
        if (failed) phone.writeTransactionError = Exception('disk');
        await openPage(tester);
        await showOn(tester, const Size(844, 390), keyboard: 200);
        await tester.tap(placeholder);
        await tester.pumpAndSettle();
        await tester.enterText(field, 'Rivera Drywall');
        await tester.pumpAndSettle();
        if (failed) {
          await tester.ensureVisible(save);
          await tester.tap(save);
          await tester.pumpAndSettle();
          await tester.showKeyboard(field);
          await tester.enterText(field, 'Rivera');
          await tester.pumpAndSettle();
        }

        expect(tester.takeException(), isNull);
        final sheet = tester.getRect(find.byType(CompanyNameSheet));
        final typed = tester.getRect(field);
        expect(typed.top, greaterThanOrEqualTo(sheet.top));
        expect(typed.bottom, lessThanOrEqualTo(390 - 200));
      });
    }

    for (final textScale in [1.0, 1.3, 2.0]) {
      testWidgets('keeps Save above the keyboard in portrait at $textScale '
          'text size', (tester) async {
        await openWith(tester, textScale: textScale);
        await showOn(tester, const Size(390, 844), keyboard: 300);

        expect(tester.getBottomLeft(save).dy, 844 - 300 - CoreSpacing.space4);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('keeps the typed name and the focus when the keyboard leaves '
        'no room for the footer', (tester) async {
      await openSheet(tester, placeholder);
      await tester.enterText(field, 'Rivera');

      await showOn(tester, const Size(844, 390), keyboard: 200);

      expect(fieldText(tester), 'Rivera');
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
      expect(tester.getRect(field).bottom, lessThanOrEqualTo(390 - 200));
    });

    testWidgets('keeps the page behind at its size over the keyboard', (
      tester,
    ) async {
      await openPage(tester);
      final before = tester.getRect(find.byType(PreviewBottomBar));

      tester.view.viewInsets = FakeViewPadding(
        bottom: 300 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();

      expect(tester.getRect(find.byType(PreviewBottomBar)), before);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lays out at 130 percent text size', (tester) async {
      await openWith(tester, textScale: 1.3);

      expect(find.byKey(CompanyNameSheet.saveKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
