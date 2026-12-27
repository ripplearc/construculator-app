import 'dart:async';

import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_message_bloc/company_name_message_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/pages/preview_page.dart';
import 'package:construculator/features/preview/presentation/widgets/company_name_message_bar.dart';
import 'package:construculator/features/preview/presentation/widgets/company_name_sheet.dart';
import 'package:construculator/features/preview/presentation/widgets/document_letterhead.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_document_view.dart';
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
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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

  final bar = find.byKey(CompanyNameMessageBar.barKey);
  final errorIcon = find.descendant(
    of: bar,
    matching: find.byWidgetPredicate(
      (widget) => widget is CoreIconWidget && widget.icon == CoreIcons.error,
    ),
  );
  final placeholder = find.byKey(DocumentLetterhead.companyNamePlaceholderKey);
  final pencil = find.byKey(DocumentLetterhead.editCompanyNameKey);
  final field = find.descendant(
    of: find.byKey(CompanyNameSheet.fieldKey),
    matching: find.byType(EditableText),
  );
  final save = find.byKey(CompanyNameSheet.saveKey);

  Future<void> openSheet(
    WidgetTester tester,
    Finder opener, {
    String? companyName,
  }) async {
    await openPage(tester, companyName: companyName);
    await tester.tap(opener);
    await tester.pumpAndSettle();
  }

  Future<void> saveName(
    WidgetTester tester, {
    String name = 'Rivera Drywall',
    String? previous,
  }) async {
    phone.stubGetAll(
      'SELECT id, estimate_name, prepared_for_name, company_name, '
      'updated_at FROM cost_estimates WHERE creator_user_id = ? OR id = ?',
      [
        {
          'id': estimateId,
          'estimate_name': 'Bedroom 2',
          'company_name': previous,
          'updated_at': '2026-12-01 10:00:00.000Z',
        },
      ],
    );
    await openSheet(
      tester,
      previous == null ? placeholder : pencil,
      companyName: previous,
    );
    await tester.enterText(field, name);
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
  }

  testWidgets('a save says where the name went, with Undo', (tester) async {
    await saveName(tester);

    expect(find.text(l10n.previewNameAdded(0, 'no')), findsOneWidget);
    expect(find.text(l10n.previewNameUndo), findsOneWidget);
  });

  testWidgets('a first save, and its Undo, keep focus on the company line', (
    tester,
  ) async {
    bool companyLineHasFocus(Finder control) =>
        tester
            .widget<Focus>(
              find.ancestor(of: control, matching: find.byType(Focus)).first,
            )
            .focusNode
            ?.hasFocus ??
        false;
    await saveName(tester);
    estimateStream.add(Right(estimate(companyName: 'Rivera Drywall')));
    await tester.pumpAndSettle();

    expect(companyLineHasFocus(pencil), isTrue);

    estimateStream.add(Right(estimate()));
    await tester.pumpAndSettle();

    expect(
      companyLineHasFocus(
        find.byKey(DocumentLetterhead.companyNamePlaceholderKey),
      ),
      isTrue,
    );
  });

  testWidgets('a changed name says so', (tester) async {
    await saveName(tester, previous: 'Old name');

    expect(find.text(l10n.previewNameChanged(0, 'no')), findsOneWidget);
  });

  testWidgets('Undo then Redo turn the message around', (tester) async {
    await saveName(tester);

    await tester.tap(find.text(l10n.previewNameUndo));
    await tester.pumpAndSettle();
    expect(find.text(l10n.previewNameRemoved(0, 'no')), findsOneWidget);

    await tester.tap(find.text(l10n.previewNameRedo));
    await tester.pumpAndSettle();
    expect(find.text(l10n.previewNameAdded(0, 'no')), findsOneWidget);
  });

  testWidgets('a failed Undo says so and can be tried again', (tester) async {
    await saveName(tester, previous: 'Old name');
    phone.writeTransactionError = Exception('disk');

    await tester.tap(find.text(l10n.previewNameUndo));
    await tester.pumpAndSettle();
    expect(find.text(l10n.previewNameRestoreFailed), findsOneWidget);
    expect(errorIcon, findsOneWidget);

    phone.writeTransactionError = null;
    await tester.tap(find.text(l10n.previewNameUndo));
    await tester.pumpAndSettle();
    expect(find.text(l10n.previewNameRestored(0, 'no')), findsOneWidget);
    expect(errorIcon, findsNothing);
  });

  testWidgets('the close button ends the message', (tester) async {
    await saveName(tester);

    await tester.tap(find.bySemanticsLabel(l10n.closeLabel));
    await tester.pumpAndSettle();

    expect(bar, findsNothing);
  });

  testWidgets('a new name under Prepared for ends the message', (tester) async {
    await saveName(tester);

    estimateStream.add(
      Right(estimate(companyName: 'Rivera Drywall', preparedFor: 'Judy')),
    );
    await tester.pumpAndSettle();

    expect(bar, findsNothing);
  });

  testWidgets('a save scrolls the document back to the top', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openSheet(tester, placeholder);
    final scroll = tester
        .widget<SingleChildScrollView>(
          find.byKey(PreviewDocumentView.documentKey),
        )
        .controller;
    scroll?.jumpTo(40);
    await tester.enterText(field, 'Rivera Drywall');
    await tester.pump();

    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(scroll?.offset, 0);
  });

  testWidgets('a long message stays above a 48 dp navigation bar', (
    tester,
  ) async {
    final inset = 48 * tester.view.devicePixelRatio;
    tester.view.viewPadding = FakeViewPadding(bottom: inset);
    tester.view.padding = FakeViewPadding(bottom: inset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await saveName(tester, previous: 'Old name');

    final screenBottom = tester.getSize(find.byType(MaterialApp)).height;
    expect(tester.getBottomLeft(bar).dy, lessThanOrEqualTo(screenBottom - 48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a sheet closed with no change keeps the message', (
    tester,
  ) async {
    await saveName(tester);

    await tester.tap(find.byKey(DocumentLetterhead.estimateNameKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(CompanyNameSheet.closeKey));
    await tester.pumpAndSettle();

    expect(find.text(l10n.previewNameAdded(0, 'no')), findsOneWidget);
  });

  testWidgets('the message is announced', (tester) async {
    await saveName(tester);

    final announced = find.descendant(
      of: bar,
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.liveRegion == true,
      ),
    );
    expect(announced, findsOneWidget);
  });

  testWidgets('the live region holds the words of the message', (tester) async {
    await saveName(tester);
    final live = find.semantics
        .byPredicate((node) => node.flagsCollection.isLiveRegion)
        .evaluate()
        .single;
    expect(live.label, l10n.previewNameAdded(0, 'no'));
  });

  group('the end of the document', () {
    final page = find.byKey(PreviewDocumentView.sheetKey);

    ScrollController scrollOf(WidgetTester tester) => tester
        .widget<SingleChildScrollView>(
          find.byKey(PreviewDocumentView.documentKey),
        )
        .controller!;

    Future<void> scrollToEnd(WidgetTester tester) async {
      final scroll = scrollOf(tester);
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
    }

    testWidgets('scrolls to 12 dp above the message '
        'and the room goes with it', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openPage(tester);
      final extent = scrollOf(tester).position.maxScrollExtent;
      await tester.pumpWidget(const SizedBox.shrink());
      unawaited(estimateStream.close());
      estimateStream = StreamController<Either<Failure, CostEstimate>>();
      fakeEstimates.watchEstimationStream = estimateStream.stream;

      await saveName(tester);
      await scrollToEnd(tester);

      expect(
        tester.getBottomLeft(page).dy,
        moreOrLessEquals(tester.getTopLeft(bar).dy - CoreSpacing.space3),
      );

      await tester.tap(find.bySemanticsLabel(l10n.closeLabel));
      await tester.pumpAndSettle();
      expect(scrollOf(tester).position.maxScrollExtent, extent);
    });
  });

  group('with a keyboard', () {
    bool companyLineHasFocus(WidgetTester tester, Finder control) =>
        Focus.of(tester.element(control)).hasFocus;

    Future<void> press(WidgetTester tester, String label) async {
      final addName = find.byKey(DocumentLetterhead.preparedForPlaceholderKey);
      Focus.of(tester.element(addName)).requestFocus();
      await tester.pump();
      final link = find.text(label);
      Focus.of(tester.element(link)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Undo and Redo of a first name leave focus on the company line',
      (tester) async {
        await saveName(tester);
        estimateStream.add(Right(estimate(companyName: 'Rivera Drywall')));
        await tester.pumpAndSettle();

        await press(tester, l10n.previewNameUndo);
        expect(companyLineHasFocus(tester, pencil), isTrue);
        estimateStream.add(Right(estimate()));
        await tester.pumpAndSettle();
        expect(companyLineHasFocus(tester, placeholder), isTrue);

        await press(tester, l10n.previewNameRedo);
        expect(companyLineHasFocus(tester, placeholder), isTrue);
        estimateStream.add(Right(estimate(companyName: 'Rivera Drywall')));
        await tester.pumpAndSettle();
        expect(companyLineHasFocus(tester, pencil), isTrue);
      },
    );

    testWidgets('a failed Undo leaves focus on the company line', (
      tester,
    ) async {
      await saveName(tester, previous: 'Old name');
      phone.writeTransactionError = Exception('disk');

      await press(tester, l10n.previewNameUndo);

      expect(find.text(l10n.previewNameRestoreFailed), findsOneWidget);
      expect(companyLineHasFocus(tester, pencil), isTrue);
    });
  });

  group('a sheet closed while its save is running', () {
    late Completer<void> hold;

    Future<void> saveAndClose(WidgetTester tester) async {
      hold = Completer<void>();
      phone.stubGetAll(
        'SELECT id, estimate_name, prepared_for_name, company_name, '
        'updated_at FROM cost_estimates WHERE creator_user_id = ? OR id = ?',
        [
          {'id': 'draft-1', 'estimate_name': 'Garage'},
        ],
      );
      await openSheet(tester, placeholder);
      fakeSent.hold = hold;
      await tester.enterText(field, 'Rivera');
      await tester.pump();
      await tester.tap(save);
      await tester.pump();
      await tester.tap(find.byKey(CompanyNameSheet.closeKey));
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(bar, findsNothing);
    }

    testWidgets('still shows the message, once, when the save ends', (
      tester,
    ) async {
      await saveAndClose(tester);

      hold.complete();
      await tester.pumpAndSettle();

      expect(find.text(l10n.previewNameAdded(1, 'no')), findsOneWidget);
      expect(
        BlocProvider.of<CompanyNameMessageBloc>(
          tester.element(bar),
        ).state.revision,
        1,
      );
    });

    testWidgets('shows no error when Preview was left too', (tester) async {
      await saveAndClose(tester);
      await tester.pumpWidget(const SizedBox.shrink());

      hold.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(savedAccountNames(phone), ['Rivera']);
    });
  });

  testWidgets('a save with the sheet open shows the message once', (
    tester,
  ) async {
    await saveName(tester);

    expect(
      BlocProvider.of<CompanyNameMessageBloc>(
        tester.element(bar),
      ).state.revision,
      1,
    );
  });

  testWidgets('on a sent estimate the others are not called other', (
    tester,
  ) async {
    fakeSent.setSnapshot(
      estimateId,
      SentEstimateSnapshot(
        referenceNumber: 1042,
        sentAt: DateTime.utc(2026, 5, 1),
        content: const PreviewContent(
          estimateName: 'Bedroom 2',
          lines: [line],
          markupConfiguration: tenPercent,
          showMarkup: false,
          detailLevel: EstimateDetailLevel.summary,
        ),
      ),
    );
    phone.stubGetAll(
      'SELECT id, estimate_name, prepared_for_name, company_name, '
      'updated_at FROM cost_estimates WHERE creator_user_id = ? OR id = ?',
      [
        {'id': 'draft-1', 'estimate_name': 'Garage'},
      ],
    );
    await openSheet(tester, placeholder);
    await tester.enterText(field, 'Rivera Drywall');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text(l10n.previewNameAdded(1, 'yes')), findsOneWidget);
  });
}
