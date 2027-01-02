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
import '../helpers/material_rate_lookup_steps.dart';
import '../helpers/start_material_form_module.dart';

void main() {
  late FakeYourRatesDatabase database;
  late MaterialCostFormBloc bloc;

  final nameField = find.byKey(const Key('material_name_field'));
  final rateField = find.byKey(const Key('material_rate_field'));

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
    (
      'a saved sample-rate line',
      'Interior paint',
      materialLine(
        name: 'Interior paint · ProClassic',
        typedSearchName: 'Interior paint',
        unit: Unit.liters,
        unitPrice: 52,
        rateStatus: RateStatus.sampleRateUnverified,
      ),
      null,
    ),
    (
      'a resumed sample-rate line',
      'Interior paint',
      null,
      UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: 'estimate-1',
        itemName: 'Interior paint · ProClassic',
        typedSearchName: 'Interior paint',
        unit: Unit.liters,
        rate: 52,
        rateStatus: RateStatus.sampleRateUnverified,
        isFromSampleFile: true,
        updatedAt: DateTime(2026, 11, 9),
      ),
    ),
    (
      'a saved line with an own rate',
      'Interior paint · ProClassic',
      materialLine(
        name: 'Interior paint · ProClassic',
        typedSearchName: 'Interior paint',
        unit: Unit.liters,
        unitPrice: 52,
        rateStatus: RateStatus.ownRateConfirmed,
      ),
      null,
    ),
  ]) {
    testWidgets('a sample picked on $opened replaces its product and keeps '
        'the typed name', (tester) async {
      await pumpFields(
        tester,
        editedItem: editedItem,
        unfinishedLine: unfinishedLine,
        sampleRows: const [
          SampleRateRow(
            id: 'premium',
            productName: 'Premium Plus',
            rate: Money(amount: 38),
            unit: Unit.liters,
          ),
        ],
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
  }
}
