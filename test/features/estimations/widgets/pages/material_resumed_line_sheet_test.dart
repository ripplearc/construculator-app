import 'dart:convert';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/start_test_session.dart';
import '../../helpers/cost_line_test_items.dart';

void main() {
  late FakeClockImpl clock;
  late FakeStorageService storage;
  late UnfinishedCostLineRepository unfinishedLines;
  final l10n = lookupAppLocalizations(const Locale('en'));

  setUp(() {
    clock = FakeClockImpl(DateTime(2026, 11, 10));
    final auth = FakeAuthRepository(clock: clock)
      ..setCurrentCredentials(
        UserCredential(
          id: 'account-1',
          email: 'a@example.com',
          metadata: const {},
          createdAt: DateTime(2026),
        ),
      );
    Modular.init(
      EstimationModule(
        FakeAppBootstrapFactory.create(
          supabaseWrapper: FakeSupabaseWrapper(clock: clock),
        ),
      ),
    );
    addTearDown(Modular.destroy);
    startTestSession();
    storage = FakeStorageService();
    Modular.replaceInstance<StorageService>(storage);
    Modular.replaceInstance<AuthRepository>(auth);
    Modular.replaceInstance<Clock>(clock);
  });

  Future<void> openOn(
    WidgetTester tester,
    UnfinishedCostLine line, {
    MaterialCostItem? savedItem,
  }) async {
    unfinishedLines = Modular.get<UnfinishedCostLineRepository>();
    await storage.saveData<String>(
      'unfinished_cost_line.account-1',
      jsonEncode(line.toJson()),
    );
    tester.view.physicalSize = const Size(412, 917);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final bloc = Modular.get<MaterialCostFormBloc>()
      ..add(const MaterialCostFormStarted(estimateId: 'e1'));
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const Key('open_sheet'),
              onPressed: () => GuardedQuickSheet.show<void>(
                context: context,
                backgroundColor: CoreTheme.light().coreColors.pageBackground,
                child: BlocProvider<MaterialCostFormBloc>.value(
                  value: bloc,
                  child: CostItemFormScreen(
                    type: CostItemType.material,
                    estimationId: 'e1',
                    router: FakeAppRouter(),
                    yourRatesBlocFactory: () => Modular.get<YourRatesBloc>(),
                    clock: clock,
                    presentAsSheet: true,
                    editedMaterialItem: savedItem,
                    unfinishedMaterialLine: line,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_sheet')));
    await tester.pumpAndSettle();
  }

  String fieldText(WidgetTester tester, String key) => tester
      .widget<EditableText>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(EditableText),
        ),
      )
      .controller
      .text;

  Future<void> tapBack(WidgetTester tester) async {
    await tester.tap(find.byKey(SheetHeader.backButtonKey));
    await tester.pumpAndSettle();
  }

  testWidgets('fills every field as it was left', (tester) async {
    await openOn(tester, unfinishedLine());

    expect(fieldText(tester, 'material_name_field'), 'Interior paint');
    expect(fieldText(tester, 'material_quantity_field'), '3');
    expect(fieldText(tester, 'material_rate_field'), '52');
    expect(
      find.descendant(
        of: find.byKey(const Key('material_waste_row')),
        matching: find.textContaining('10%', findRichText: true),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows Save as my default and its hint on a resumed sample '
      'rate, as it was left', (tester) async {
    await openOn(
      tester,
      UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: 'e1',
        itemName: 'Interior paint · ProClassic',
        quantity: 3,
        unit: Unit.gallons,
        rate: 52,
        rateStatus: RateStatus.sampleRateUnverified,
        isFromSampleFile: true,
        typedSearchName: 'Interior paint',
        updatedAt: DateTime(2026, 11, 9),
      ),
    );

    expect(
      find.descendant(
        of: find.byKey(const Key('save_as_default_link')),
        matching: find.text(l10n.materialSaveAsDefaultLink),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('save_as_default_helper_text')),
        matching: find.text(
          l10n.materialSaveAsDefaultHelperText(
            r'$52.00 /gal',
            l10n.yourRatesName,
            'interior paint',
          ),
          findRichText: true,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('fills the note and opens the waste row when a note was typed', (
    tester,
  ) async {
    await openOn(
      tester,
      UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: 'e1',
        itemName: 'Interior paint',
        note: 'Two coats',
        updatedAt: DateTime(2026, 11, 9),
      ),
    );

    expect(fieldText(tester, 'material_note_field'), 'Two coats');
    expect(
      find.byKey(const Key('material_note_field')).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('asks Discard this line? on the back arrow, with nothing typed '
      'since it opened', (tester) async {
    await openOn(tester, unfinishedLine());

    await tapBack(tester);

    expect(find.text(l10n.discardLineDialogTitle), findsOneWidget);
  });

  testWidgets('names the default saved before the app closed on the back '
      'arrow', (tester) async {
    await openOn(
      tester,
      UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: 'e1',
        itemName: 'Interior paint',
        rate: 52,
        rateStatus: RateStatus.ownRateConfirmed,
        savedDefaultRate: 52,
        updatedAt: DateTime(2026, 11, 9),
      ),
    );

    await tapBack(tester);

    expect(
      find.textContaining(
        l10n.discardLineKeptDefaultSentence(r'$52.00'),
        findRichText: true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('asks Discard this line? on a tap on the dimmed background, '
      'with nothing typed since it opened', (tester) async {
    await openOn(tester, unfinishedLine());

    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();

    expect(find.text(l10n.discardLineDialogTitle), findsOneWidget);
  });

  testWidgets('asks Discard this line? on a swipe down on the handle, with '
      'nothing typed since it opened', (tester) async {
    await openOn(tester, unfinishedLine());

    await tester.fling(
      find.byKey(GuardedQuickSheet.handleKey),
      const Offset(0, 300),
      1500,
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.discardLineDialogTitle), findsOneWidget);
  });

  testWidgets('removes the unfinished line on Discard', (tester) async {
    await openOn(tester, unfinishedLine());
    await tapBack(tester);

    await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
    await tester.pumpAndSettle();

    expect(find.text(l10n.newMaterialCostSheetTitle), findsNothing);
    expect(await unfinishedLines.read(), isNull);
  });

  testWidgets('keeps the unfinished line on Keep editing', (tester) async {
    await openOn(tester, unfinishedLine());
    await tapBack(tester);

    await tester.tap(find.byKey(ConfirmationDialog.primaryButtonKey));
    await tester.pumpAndSettle();

    expect(await unfinishedLines.read(), unfinishedLine());
  });

  testWidgets('does not count opening as a change, so the 7 days still run '
      'from the last change', (tester) async {
    await openOn(tester, unfinishedLine());

    expect(
      await unfinishedLines.read(),
      isA<UnfinishedCostLine>().having(
        (line) => line.updatedAt,
        'updatedAt',
        DateTime(2026, 11, 9),
      ),
    );
  });

  testWidgets('fills a change to a saved line with what was typed, not the '
      'saved values, and asks Discard changes?', (tester) async {
    await openOn(
      tester,
      unfinishedLine(costItemId: 'm1', quantity: 20),
      savedItem: materialLine(id: 'm1', name: 'Interior paint', quantity: 12),
    );

    expect(fieldText(tester, 'material_quantity_field'), '20');

    await tapBack(tester);

    expect(find.text(l10n.discardChangesDialogTitle), findsOneWidget);
  });
}
