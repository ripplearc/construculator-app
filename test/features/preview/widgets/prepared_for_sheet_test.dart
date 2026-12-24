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
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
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

  Future<void> openPage(WidgetTester tester, {String? preparedFor}) async {
    await setupA11yTest(tester);
    await tester.pumpWidget(makeTestableWidget());
    estimateStream.add(Right(estimate(preparedFor: preparedFor)));
    await tester.pumpAndSettle();
  }

  final placeholder = find.byKey(DocumentLetterhead.preparedForPlaceholderKey);
  final pencil = find.byKey(DocumentLetterhead.editPreparedForKey);
  final judy = find.byKey(PreparedForSheet.rowKey('judy'));
  final remove = find.byKey(PreparedForSheet.removeKey);

  ProjectContact contact(
    String id,
    String name, {
    String? role,
    String? email,
  }) => ProjectContact(
    id: id,
    projectId: 'project-1',
    name: name,
    role: role,
    email: email ?? '$id@example.com',
  );

  Future<void> openSheet(WidgetTester tester, {String? preparedFor}) async {
    await openPage(tester, preparedFor: preparedFor);
    await tester.tap(preparedFor == null ? placeholder : pencil);
    await tester.pumpAndSettle();
  }

  Finder inRow(Finder row, String text) =>
      find.descendant(of: row, matching: find.text(text));

  Finder radioIn(Finder row, CoreIconData icon) => find.descendant(
    of: row,
    matching: find.byWidgetPredicate(
      (widget) => widget is CoreIconWidget && widget.icon == icon,
    ),
  );

  setUp(() {
    fakeContacts.contacts = Right([
      contact('judy', 'Judy Smith', role: 'Homeowner'),
      contact('marco', 'marco reyes'),
    ]);
  });

  group('the list', () {
    testWidgets('shows each contact with initials and role', (tester) async {
      await openSheet(tester);

      expect(inRow(judy, 'JS'), findsOneWidget);
      expect(inRow(judy, 'Homeowner'), findsOneWidget);
      expect(
        inRow(find.byKey(PreparedForSheet.rowKey('marco')), 'MR'),
        findsOneWidget,
      );
      expect(radioIn(judy, CoreIcons.radio), findsOneWidget);
      expect(remove, findsNothing);
    });

    testWidgets('tells two contacts of one name apart by email', (
      tester,
    ) async {
      fakeContacts.contacts = Right([
        contact('judy', 'Judy Smith', role: 'Homeowner', email: 'a@x.com'),
        contact('other', 'judy smith', email: 'b@x.com'),
      ]);

      await openSheet(tester);

      expect(inRow(judy, 'Homeowner · a@x.com'), findsOneWidget);
      expect(
        inRow(find.byKey(PreparedForSheet.rowKey('other')), 'b@x.com'),
        findsOneWidget,
      );
    });

    testWidgets('shows a person icon for a name with no letter or digit', (
      tester,
    ) async {
      fakeContacts.contacts = Right([contact('judy', '***')]);

      await openSheet(tester);

      expect(radioIn(judy, CoreIcons.person), findsOneWidget);
    });

    testWidgets('says when the project has no contacts', (tester) async {
      fakeContacts.contacts = const Right([]);

      await openSheet(tester);

      expect(find.byKey(PreparedForSheet.emptyKey), findsOneWidget);
    });

    testWidgets('says when the contacts cannot be read', (tester) async {
      fakeContacts.contacts = Left(UnexpectedFailure());

      await openSheet(tester);

      expect(find.text(l10n.previewRecipientLoadFailed), findsOneWidget);
    });
  });

  group('picking', () {
    testWidgets('saves the name and closes', (tester) async {
      await openSheet(tester);

      await tester.tap(judy);
      await tester.pumpAndSettle();

      expect(fakeEstimates.savedPreparedForNames, ['Judy Smith']);
      expect(judy, findsNothing);
    });

    testWidgets('the marked contact closes without a write', (tester) async {
      await openSheet(tester, preparedFor: 'Judy Smith');
      expect(radioIn(judy, CoreIcons.radioChecked), findsOneWidget);

      await tester.tap(judy);
      await tester.pumpAndSettle();

      expect(fakeEstimates.savedPreparedForNames, isEmpty);
      expect(judy, findsNothing);
    });

    testWidgets('Remove takes the name off the estimate', (tester) async {
      await openSheet(tester, preparedFor: 'Judy Smith');

      await tester.tap(remove);
      await tester.pumpAndSettle();

      expect(fakeEstimates.savedPreparedForNames, [null]);
      expect(judy, findsNothing);
    });

    testWidgets('keeps the sheet open with a message when the save fails', (
      tester,
    ) async {
      fakeEstimates.saveResult = Left(UnexpectedFailure());
      await openSheet(tester);

      await tester.tap(judy);
      await tester.pumpAndSettle();

      expect(find.text(l10n.previewRecipientSaveFailed), findsOneWidget);
      expect(judy, findsOneWidget);
    });
  });

  group('a slow or failed save', () {
    testWidgets('leaves the page open when the sheet was dismissed first', (
      tester,
    ) async {
      final hold = Completer<void>();
      fakeEstimates.preparedForHold = hold;
      await openSheet(tester);
      await tester.tap(judy);
      await tester.pump();

      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      hold.complete();
      await tester.pumpAndSettle();

      expect(find.byType(PreviewPage), findsOneWidget);
      expect(judy, findsNothing);
    });

    testWidgets('keeps the message on screen under a long list', (
      tester,
    ) async {
      fakeContacts.contacts = Right([
        for (var i = 0; i < 15; i++) contact('c$i', 'Contact $i'),
      ]);
      fakeEstimates.saveResult = Left(UnexpectedFailure());
      await openSheet(tester);
      final last = find.byKey(PreparedForSheet.rowKey('c14'));
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();

      await tester.tap(last);
      await tester.pumpAndSettle();

      expect(
        find.text(l10n.previewRecipientSaveFailed).hitTestable(),
        findsOneWidget,
      );
    });
  });

  group('the opener', () {
    testWidgets('a tap on the printed name opens the sheet', (tester) async {
      await openPage(tester, preparedFor: 'Judy Smith');

      await tester.tap(find.byKey(DocumentLetterhead.preparedForNameKey));
      await tester.pumpAndSettle();

      expect(judy, findsOneWidget);
    });

    testWidgets('gets focus back after a tap outside', (tester) async {
      await openSheet(tester, preparedFor: 'Judy Smith');

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      final opener = tester.widget<Focus>(
        find.ancestor(of: pencil, matching: find.byType(Focus)).first,
      );
      expect(opener.focusNode?.hasFocus, isTrue);
      expect(fakeEstimates.savedPreparedForNames, isEmpty);
    });

    testWidgets('reads Edit name under Prepared for', (tester) async {
      await openPage(tester, preparedFor: 'Judy Smith');

      expect(
        find.bySemanticsLabel(l10n.previewEditPreparedFor),
        findsOneWidget,
      );
    });
  });

  testWidgets('cuts a long name and role to one line each', (tester) async {
    fakeContacts.contacts = Right([
      contact('judy', 'Judy ' * 12, role: 'Owner ' * 7),
    ]);

    await openSheet(tester);

    final texts = tester.widgetList<Text>(
      find.descendant(of: judy, matching: find.byType(Text)),
    );
    expect(
      texts.skip(1).map((text) => (text.maxLines, text.overflow)),
      everyElement((1, TextOverflow.ellipsis)),
    );
    expect(tester.takeException(), isNull);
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
      await openSheet(tester, preparedFor: 'Judy Smith');
    }

    testWidgets('keeps the last control above a 48 dp navigation bar', (
      tester,
    ) async {
      final inset = 48 * tester.view.devicePixelRatio;

      await openWith(tester, padding: FakeViewPadding(bottom: inset));

      final screenBottom = tester.getSize(find.byType(MaterialApp)).height;
      expect(
        tester.getBottomLeft(find.byKey(PreparedForSheet.removeKey)).dy,
        lessThanOrEqualTo(screenBottom - 48),
      );
    });

    testWidgets('lays out at 130 percent text size', (tester) async {
      await openWith(tester, textScale: 1.3);

      expect(find.byKey(PreparedForSheet.removeKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
