import 'dart:async';

import 'package:construculator/features/estimation/data/models/cost_item_dto.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/sample_rate_row.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/material_cost_form_fields.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/fake_your_rates_database.dart';
import '../../../utils/your_rates_bloc_without_debounce.dart';
import '../helpers/cost_line_test_items.dart';
import '../helpers/material_form_steps.dart';
import '../helpers/start_material_form_module.dart';

void main() {
  late FakeYourRatesDatabase database;
  late MaterialCostFormBloc bloc;

  final nameField = find.byKey(const Key('material_name_field'));
  final rateField = find.byKey(const Key('material_rate_field'));
  final saveAsDefaultLink = find.byKey(const Key('save_as_default_link'));
  final savedHint = find.byKey(const Key('saved_as_default_helper_text'));

  const premiumPlus = SampleRateRow(
    id: 'premium',
    productName: 'Premium Plus',
    rate: Money(amount: 38),
    unit: Unit.liters,
  );

  MaterialCostItem savedLine({
    String name = 'Interior paint · ProClassic',
    String typedName = 'Interior paint',
    RateStatus rateStatus = RateStatus.sampleRateUnverified,
  }) {
    final line = materialLine(
      name: name,
      typedSearchName: typedName,
      unit: Unit.gallons,
      unitPrice: 52,
      rateStatus: rateStatus,
    );
    final storedRow = CostItemDto.fromEntity(line).toJson();
    return CostItemDto.fromJson(storedRow).toEntity() as MaterialCostItem;
  }

  UnfinishedCostLine? resumedLine({
    String name = 'Interior paint · ProClassic',
    String typedName = 'Interior paint',
  }) {
    final line = UnfinishedCostLine(
      category: CostItemType.material,
      estimateId: 'estimate-1',
      itemName: name,
      typedSearchName: typedName,
      unit: Unit.gallons,
      rate: 52,
      rateStatus: RateStatus.sampleRateUnverified,
      isFromSampleFile: true,
      updatedAt: DateTime(2026, 11, 9),
    );
    return UnfinishedCostLine.fromJson(line.toJson());
  }

  setUp(() => database = startMaterialFormModule().phone);

  Future<void> pumpFields(
    WidgetTester tester, {
    required MaterialCostItem? editedItem,
    required UnfinishedCostLine? unfinishedLine,
    List<SampleRateRow> sampleRows = const [],
  }) async {
    bloc = Modular.get<MaterialCostFormBloc>();
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BlocProvider<MaterialCostFormBloc>.value(
            value: bloc,
            child: MaterialCostFormFields(
              editedItem: editedItem,
              unfinishedLine: unfinishedLine,
              yourRatesBlocFactory: yourRatesBlocWithoutDebounce,
              clock: FakeClockImpl(),
              sampleRatesFor: (_) => sampleRows,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder textIn(Finder field, String text) =>
      find.descendant(of: field, matching: find.text(text));

  for (final (opened, nameWithOwnRate, editedItem, unfinishedLine) in [
    ('a saved sample-rate line', 'Interior paint', savedLine(), null),
    ('a resumed sample-rate line', 'Interior paint', null, resumedLine()),
    (
      'a saved line with an own rate',
      'Interior paint · ProClassic',
      savedLine(rateStatus: RateStatus.ownRateConfirmed),
      null,
    ),
  ]) {
    testWidgets('a sample picked on $opened replaces its product and keeps '
        'the typed name', (tester) async {
      await pumpFields(
        tester,
        editedItem: editedItem,
        unfinishedLine: unfinishedLine,
        sampleRows: const [premiumPlus],
      );
      await tester.enterText(rateField, '');
      await tester.pumpAndSettle();

      await pickSample(tester, id: 'premium');

      expect(
        textIn(nameField, 'Interior paint · Premium Plus'),
        findsOneWidget,
      );
      expect(bloc.state.data.nameToFindRateBy, 'Interior paint');
    });

    testWidgets('one of Your rates picked on $opened leaves the name '
        '"$nameWithOwnRate"', (tester) async {
      database.seedRow(ownPaintRateRow);
      await pumpFields(
        tester,
        editedItem: editedItem,
        unfinishedLine: unfinishedLine,
      );

      await clearRateAndPickOwnPaintRate(tester);

      expect(textIn(nameField, nameWithOwnRate), findsOneWidget);
      expect(textIn(rateField, '40'), findsOneWidget);
      expect(bloc.state.data.itemName, nameWithOwnRate);
      expect(bloc.state.data.rateStatus, RateStatus.ownRateConfirmed);
    });

    testWidgets('a sample picked after one of Your rates on $opened follows '
        'the typed name', (tester) async {
      database.seedRow(ownPaintRateRow);
      await pumpFields(
        tester,
        editedItem: editedItem,
        unfinishedLine: unfinishedLine,
        sampleRows: const [premiumPlus],
      );
      await clearRateAndPickOwnPaintRate(tester);
      await tester.enterText(rateField, '');
      await tester.pumpAndSettle();

      await pickSample(tester, id: 'premium');

      expect(
        textIn(nameField, 'Interior paint · Premium Plus'),
        findsOneWidget,
      );
      expect(bloc.state.data.nameToFindRateBy, 'Interior paint');
    });
  }

  for (final (opened, editedItem, unfinishedLine) in [
    ('saved', savedLine(name: 'ProClassic', typedName: ''), null),
    ('resumed', null, resumedLine(name: 'ProClassic', typedName: '')),
  ]) {
    testWidgets('a sample picked on a $opened line replaces its whole name '
        'when nothing was typed before the first pick', (tester) async {
      await pumpFields(
        tester,
        editedItem: editedItem,
        unfinishedLine: unfinishedLine,
        sampleRows: const [premiumPlus],
      );
      await tester.enterText(rateField, '');
      await tester.pumpAndSettle();

      await pickSample(tester, id: 'premium');

      expect(textIn(nameField, 'Premium Plus'), findsOneWidget);
      expect(bloc.state.data.itemName, 'Premium Plus');
    });

    testWidgets('one of Your rates picked on a $opened line gives it the name '
        'of that rate when nothing was typed before the first pick', (
      tester,
    ) async {
      database.seedRow(ownPaintRateRow);
      await pumpFields(
        tester,
        editedItem: editedItem,
        unfinishedLine: unfinishedLine,
      );

      await clearRateAndPickOwnPaintRate(tester);

      expect(textIn(nameField, 'Interior paint'), findsOneWidget);
      expect(bloc.state.data.itemName, 'Interior paint');
    });
  }

  testWidgets('one of Your rates picked after Save as my default takes the '
      'product off the name of a saved sample-rate line', (tester) async {
    database.seedRow(ownPaintRateRow);
    await pumpFields(tester, editedItem: savedLine(), unfinishedLine: null);
    await tester.tap(saveAsDefaultLink);
    await tester.pumpAndSettle();

    await clearRateAndPickOwnPaintRate(tester);

    expect(textIn(nameField, 'Interior paint'), findsOneWidget);
    expect(textIn(rateField, '40'), findsOneWidget);
  });

  testWidgets('"Saved to Your rates" shows only with the name and the price '
      'that were saved', (tester) async {
    database.seedRow(ownPaintRateRow);
    await pumpFields(tester, editedItem: savedLine(), unfinishedLine: null);
    await tester.enterText(nameField, 'Interior paint');
    await tester.pumpAndSettle();
    await tester.tap(saveAsDefaultLink);
    await tester.pumpAndSettle();

    expect(savedHint, findsOneWidget);

    await tester.enterText(nameField, 'Primer');
    await tester.pumpAndSettle();

    expect(savedHint, findsNothing);

    await tester.enterText(nameField, 'Interior paint');
    await tester.pumpAndSettle();

    expect(savedHint, findsOneWidget);

    await clearRateAndPickOwnPaintRate(tester);

    expect(textIn(nameField, 'Interior paint'), findsOneWidget);
    expect(textIn(rateField, '40'), findsOneWidget);
    expect(savedHint, findsNothing);
  });

  testWidgets('a unit picked while Save as my default runs clears the price '
      'once it is saved, because Your rates holds it for the first unit', (
    tester,
  ) async {
    await pumpFields(tester, editedItem: savedLine(), unfinishedLine: null);
    await tester.enterText(rateField, '60');
    await tester.pumpAndSettle();
    final saveOnPhone = Completer<void>();
    database.insertGate = saveOnPhone;
    await tester.tap(saveAsDefaultLink);
    await tester.pumpAndSettle();

    await pickUnit(tester, Unit.pounds);

    expect(textIn(rateField, '60'), findsOneWidget);

    saveOnPhone.complete();
    await tester.pumpAndSettle();

    expect(textIn(rateField, '60'), findsNothing);
    expect(bloc.state.data.unit, Unit.pounds);
    expect(bloc.state.data.rateStatus, RateStatus.missing);
  });
}
