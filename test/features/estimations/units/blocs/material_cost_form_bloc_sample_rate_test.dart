import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_your_rates_database.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';
import '../../helpers/start_material_form_module.dart';

void main() {
  group('MaterialCostFormBloc on a sample rate', () {
    const estimateId = 'estimate-1';
    const itemId = 'item-1';

    late MaterialCostFormBloc bloc;
    late FakeSupabaseWrapper server;
    late FakeYourRatesDatabase phone;
    late CostItemRepository repository;
    late UnfinishedCostLineRepository unfinishedLines;

    setUp(() {
      (:server, :phone) = startMaterialFormModule();
      repository = Modular.get<CostItemRepository>();
      unfinishedLines = Modular.get<UnfinishedCostLineRepository>();
      bloc = Modular.get<MaterialCostFormBloc>();
    });

    MaterialSampleRatePicked samplePicked({
      double rate = 52,
      Unit? unit = Unit.gallons,
      Unit? measureUnit,
      String typedName = 'Interior paint',
    }) => MaterialSampleRatePicked(
      itemName: 'Interior paint · ProClassic',
      rate: rate,
      unit: unit,
      measureUnit: measureUnit,
      typedName: typedName,
    );

    MaterialRateSavedAsDefault savedAsDefault(
      double rate, {
      Unit? unit = Unit.gallons,
    }) =>
        MaterialRateSavedAsDefault(rate, savedRateId: 'saved-rate', unit: unit);

    MaterialRateLookedUp ownRatePicked(double amount) => MaterialRateLookedUp(
      YourRateEntry(
        id: 'own-paint',
        companyId: 'company-1',
        itemName: 'Interior paint',
        category: CostItemType.material,
        rate: Money(amount: amount),
        unit: Unit.gallons,
        savedAt: DateTime.utc(2026),
      ),
    );

    Future<MaterialCostItem> storedLine() async {
      final items = await repository.getCostItemsForEstimate(estimateId);
      return items.getRightOrNull()!.single as MaterialCostItem;
    }

    Future<void> open(MaterialCostFormBloc bloc) async =>
        bloc.add(MaterialCostEditOpened(await storedLine()));

    void seedPaintLine({
      String itemName = 'Interior paint · ProClassic',
      String rateStatus = 'sample_rate_unverified',
      String? typedSearchName = 'Interior paint',
    }) => server.addTableData(DatabaseConstants.costItemsTable, [
      CostItemTestDataMapFactory.createMaterialItemData(
        id: itemId,
        estimateId: estimateId,
        itemName: itemName,
        unitPrice: 52.0,
        quantity: 3.0,
        unit: 'gallons',
        wastePercent: 10.0,
        itemTotalCost: 171.6,
        rateStatus: rateStatus,
        typedSearchName: typedSearchName,
      ),
    ]);

    group('a new line', () {
      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves the name typed before the product, without the spaces at its '
        'ends',
        build: () => bloc,
        act: (b) => b
          ..add(samplePicked(typedName: '  Interior paint '))
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialCostFormSubmitted(estimateId: estimateId)),
        verify: (_) => expect(
          phone.costItems.rows.single['typed_search_name'],
          'Interior paint',
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves an empty typed name when nothing was typed before the pick',
        build: () => bloc,
        act: (b) => b
          ..add(samplePicked(typedName: ''))
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialCostFormSubmitted(estimateId: estimateId)),
        verify: (_) =>
            expect(phone.costItems.rows.single['typed_search_name'], ''),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves no typed name once the name is edited after the pick',
        build: () => bloc,
        act: (b) => b
          ..add(samplePicked())
          ..add(const MaterialCostItemTypeChanged('Primer'))
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialCostFormSubmitted(estimateId: estimateId)),
        verify: (_) {
          final row = phone.costItems.rows.single;
          expect(row['item_name'], 'Primer');
          expect(row['typed_search_name'], isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'clears a typed price saved as the default when the unit changes, '
        'because Your rates holds it for the first unit only',
        build: () => bloc,
        act: (b) => b
          ..add(samplePicked())
          ..add(const MaterialRateUpdated('60'))
          ..add(savedAsDefault(60))
          ..add(const MaterialUnitSelected(Unit.liters)),
        verify: (b) {
          expect(b.state.data.unit, Unit.liters);
          expect(b.state.data.rate, isNull);
          expect(b.state.data.rateStatus, RateStatus.missing);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps a sample price saved as the default when the unit changes to '
        'the one the sample is measured in',
        build: () => bloc,
        act: (b) => b
          ..add(samplePicked(measureUnit: Unit.squareFeet))
          ..add(savedAsDefault(52))
          ..add(const MaterialUnitSelected(Unit.squareFeet)),
        verify: (b) => expect(b.state.data.rate, 52),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'clears a typed price once it is saved as the default, when the unit '
        'changed while the save ran',
        build: () => bloc,
        act: (b) => b
          ..add(samplePicked())
          ..add(const MaterialRateUpdated('60'))
          ..add(const MaterialUnitSelected(Unit.pounds))
          ..add(savedAsDefault(60)),
        verify: (b) {
          expect(b.state.data.unit, Unit.pounds);
          expect(b.state.data.rate, isNull);
          expect(b.state.data.rateStatus, RateStatus.missing);
          expect(b.state.data.savedDefaultRate, 60);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps a price saved as the default without a unit whatever unit is '
        'picked',
        build: () => bloc,
        act: (b) => b
          ..add(samplePicked(unit: null))
          ..add(const MaterialRateUpdated('60'))
          ..add(savedAsDefault(60, unit: null))
          ..add(const MaterialUnitSelected(Unit.pounds)),
        verify: (b) {
          expect(b.state.data.unit, Unit.pounds);
          expect(b.state.data.rate, 60);
          expect(b.state.data.rateStatus, RateStatus.ownRateConfirmed);
          expect(b.state.data.savedDefaultRate, 60);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the rate saved as the default with the unfinished line',
        build: () => bloc,
        act: (b) async {
          b.add(const MaterialCostFormStarted(estimateId: estimateId));
          await b.startFinished;
          b
            ..add(samplePicked())
            ..add(savedAsDefault(52));
        },
        verify: (_) async => expect(
          await unfinishedLines.read(),
          isA<UnfinishedCostLine>().having(
            (l) => l.savedDefaultRate,
            'savedDefaultRate',
            52,
          ),
        ),
      );
    });

    group('a saved sample-rate line', () {
      Future<MaterialCostFormBloc> reopenAfterClose() async {
        final kept = await unfinishedLines.read();
        final reopened = Modular.get<MaterialCostFormBloc>();
        addTearDown(reopened.close);
        reopened.add(
          MaterialCostFormResumed(kept!, savedItem: await storedLine()),
        );
        await reopened.stream.first;
        return reopened;
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'opens with the Sample rate tag and Save as my default, found by the '
        'name typed before the product, with nothing changed',
        setUp: seedPaintLine,
        build: () => bloc,
        act: open,
        verify: (bloc) {
          expect(bloc.state.data.isSampleRate, isTrue);
          expect(bloc.state.data.offersSaveAsDefault, isTrue);
          expect(bloc.state.data.nameToFindRateBy, 'Interior paint');
          expect(bloc.state.data.hasUnsavedChanges, isFalse);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is found by its whole name and keeps it when it was saved without a '
        'typed name',
        setUp: () => seedPaintLine(typedSearchName: null),
        build: () => bloc,
        act: open,
        verify: (bloc) {
          expect(bloc.state.data.offersSaveAsDefault, isTrue);
          expect(
            bloc.state.data.nameToFindRateBy,
            'Interior paint · ProClassic',
          );
          expect(bloc.state.data.nameWithoutSampleProduct, isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is found by its whole name, all of it the product, when nothing was '
        'typed before the pick',
        setUp: () => seedPaintLine(itemName: 'ProClassic', typedSearchName: ''),
        build: () => bloc,
        act: open,
        verify: (bloc) {
          expect(bloc.state.data.offersSaveAsDefault, isTrue);
          expect(bloc.state.data.nameToFindRateBy, 'ProClassic');
          expect(bloc.state.data.nameWithoutSampleProduct, '');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'typing another price takes the tag off and offers to save that price',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc.add(const MaterialRateUpdated('60'));
        },
        verify: (bloc) {
          expect(bloc.state.data.isSampleRate, isFalse);
          expect(bloc.state.data.offersSaveAsDefault, isTrue);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'typing the sample price again puts back the tag and the link, with '
        'nothing changed',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(const MaterialRateUpdated('60'))
            ..add(const MaterialRateUpdated('52'));
        },
        verify: (bloc) {
          expect(bloc.state.data.isSampleRate, isTrue);
          expect(bloc.state.data.offersSaveAsDefault, isTrue);
          expect(bloc.state.data.hasUnsavedChanges, isFalse);
        },
      );

      for (final (how, typed) in [
        ('as it opened', const <String>[]),
        ('typed again', const ['60', '52']),
      ]) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'changing the unit clears the sample price $how',
          setUp: seedPaintLine,
          build: () => bloc,
          act: (bloc) async {
            await open(bloc);
            for (final price in typed) {
              bloc.add(MaterialRateUpdated(price));
            }
            bloc.add(const MaterialUnitSelected(Unit.liters));
          },
          verify: (bloc) {
            expect(bloc.state.data.unit, Unit.liters);
            expect(bloc.state.data.rate, isNull);
            expect(bloc.state.data.rateStatus, RateStatus.missing);
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'the same number typed for another unit is the user\'s own price',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(const MaterialUnitSelected(Unit.liters))
            ..add(const MaterialRateUpdated('52'));
        },
        verify: (bloc) {
          expect(bloc.state.data.rateStatus, RateStatus.ownRateUnconfirmed);
          expect(bloc.state.data.offersSaveAsDefault, isTrue);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saving the price as the default is a change to the line',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc.add(savedAsDefault(52));
        },
        verify: (bloc) => expect(bloc.state.data.hasUnsavedChanges, isTrue),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saving the line after its price was saved as the default takes the '
        'tag off',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(savedAsDefault(52))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) async {
          final line = await storedLine();
          expect(line.rateStatus, RateStatus.ownRateConfirmed);
          expect(line.unitPrice.amount, 52.0);
          expect(line.itemTotalCost, 171.6);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'the price saved as the default gets no tag when it is typed again',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(savedAsDefault(52))
            ..add(const MaterialRateUpdated('5'))
            ..add(const MaterialRateUpdated('52'));
        },
        verify: (bloc) {
          expect(bloc.state.data.isSampleRate, isFalse);
          expect(bloc.state.data.offersSaveAsDefault, isFalse);
          expect(bloc.state.data.hasUnsavedChanges, isTrue);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'the sample price typed after another price was saved as the default '
        'gets its tag and link back',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(const MaterialRateUpdated('60'))
            ..add(savedAsDefault(60))
            ..add(const MaterialRateUpdated('52'));
        },
        verify: (bloc) {
          expect(bloc.state.data.isSampleRate, isTrue);
          expect(bloc.state.data.offersSaveAsDefault, isTrue);
          expect(bloc.state.data.savedDefaultRate, 60);
        },
      );

      for (final (how, changes) in [
        (
          'another price was saved as the default',
          [const MaterialRateUpdated('60'), savedAsDefault(60)],
        ),
        ('one of Your rates was picked', [ownRatePicked(40)]),
      ]) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'offers to save a price typed over the sample price that came back '
          'after $how',
          setUp: seedPaintLine,
          build: () => bloc,
          act: (bloc) async {
            await open(bloc);
            changes.forEach(bloc.add);
            bloc
              ..add(const MaterialRateUpdated('52'))
              ..add(const MaterialRateUpdated('70'));
          },
          verify: (bloc) {
            expect(bloc.state.data.rate, 70);
            expect(bloc.state.data.isSampleRate, isFalse);
            expect(bloc.state.data.offersSaveAsDefault, isTrue);
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'one of Your rates picked at the sample price is a change to the line',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc.add(ownRatePicked(52));
        },
        verify: (bloc) {
          expect(bloc.state.data.rate, 52);
          expect(bloc.state.data.hasUnsavedChanges, isTrue);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps its typed name when another field is saved',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(const MaterialQuantityUpdated('7'))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) async {
          final line = await storedLine();
          expect(line.quantity.value, 7.0);
          expect(line.rateStatus, RateStatus.sampleRateUnverified);
          expect(line.typedSearchName, 'Interior paint');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'loses its typed name when a new name is saved',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(const MaterialCostItemTypeChanged('Primer'))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) async {
          final line = await storedLine();
          expect(line.itemName, 'Primer');
          expect(line.typedSearchName, isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'typing the stored name again puts its typed name back, with nothing '
        'changed',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(const MaterialCostItemTypeChanged('Primer'))
            ..add(
              const MaterialCostItemTypeChanged('Interior paint · ProClassic '),
            );
        },
        verify: (bloc) {
          expect(bloc.state.data.nameToFindRateBy, 'Interior paint');
          expect(bloc.state.data.hasUnsavedChanges, isFalse);
        },
      );

      for (final (how, changes) in [
        ('as it opened', const <MaterialCostFormEvent>[]),
        ('with another price typed over', const [MaterialRateUpdated('60')]),
        (
          'with the sample price typed again after another was saved as the '
              'default',
          [
            const MaterialRateUpdated('60'),
            savedAsDefault(60),
            const MaterialRateUpdated('52'),
          ],
        ),
        (
          'with its price cleared by a unit change',
          const [MaterialUnitSelected(Unit.liters)],
        ),
        ('with its price saved as the default', [savedAsDefault(52)]),
      ]) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'has the typed name as its name without the product, $how',
          setUp: seedPaintLine,
          build: () => bloc,
          act: (bloc) async {
            await open(bloc);
            changes.forEach(bloc.add);
          },
          verify: (bloc) => expect(
            bloc.state.data.nameWithoutSampleProduct,
            'Interior paint',
          ),
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'opens as changed when the app closed after the price was saved as '
        'the default',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc.add(savedAsDefault(52));
        },
        verify: (_) async {
          final data = (await reopenAfterClose()).state.data;

          expect(data.rateStatus, RateStatus.ownRateConfirmed);
          expect(data.savedDefaultRate, 52);
          expect(data.offersSaveAsDefault, isFalse);
          expect(data.hasUnsavedChanges, isTrue);
          expect(data.nameWithoutSampleProduct, 'Interior paint');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'the price saved as the default before the app closed gets no tag when '
        'it is typed again',
        setUp: seedPaintLine,
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc.add(savedAsDefault(52));
        },
        verify: (_) async {
          final reopened = await reopenAfterClose();
          final typedAgain = expectLater(
            reopened.stream.map((state) => state.data.rate),
            emitsInOrder([5.0, 52.0]),
          );
          reopened
            ..add(const MaterialRateUpdated('5'))
            ..add(const MaterialRateUpdated('52'));
          await typedAgain;

          expect(reopened.state.data.isSampleRate, isFalse);
          expect(reopened.state.data.offersSaveAsDefault, isFalse);
        },
      );
    });

    group('a saved line that is not on a sample rate', () {
      for (final rateStatus in [
        'own_rate_confirmed',
        'own_rate_unconfirmed',
        'missing',
      ]) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'offers no Save as my default and no name without the product when '
          'its rate is $rateStatus',
          setUp: () => seedPaintLine(rateStatus: rateStatus),
          build: () => bloc,
          act: open,
          verify: (bloc) {
            expect(bloc.state.data.typedSearchName, 'Interior paint');
            expect(bloc.state.data.offersSaveAsDefault, isFalse);
            expect(bloc.state.data.nameWithoutSampleProduct, isNull);
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps its whole name and its typed name when one of Your rates is '
        'picked',
        setUp: () => seedPaintLine(rateStatus: 'own_rate_confirmed'),
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(ownRatePicked(40))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) async {
          final line = await storedLine();
          expect(line.unitPrice.amount, 40.0);
          expect(line.itemName, 'Interior paint · ProClassic');
          expect(line.typedSearchName, 'Interior paint');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'offers no Save as my default when its own price is typed again',
        setUp: () => seedPaintLine(rateStatus: 'own_rate_unconfirmed'),
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(const MaterialRateUpdated('60'))
            ..add(const MaterialRateUpdated('52'));
        },
        verify: (bloc) {
          expect(bloc.state.data.rateStatus, RateStatus.ownRateUnconfirmed);
          expect(bloc.state.data.offersSaveAsDefault, isFalse);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the status of a confirmed price typed again in another unit',
        setUp: () => seedPaintLine(rateStatus: 'own_rate_confirmed'),
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(const MaterialUnitSelected(Unit.liters))
            ..add(const MaterialRateUpdated('60'))
            ..add(const MaterialRateUpdated('52'));
        },
        verify: (bloc) =>
            expect(bloc.state.data.rateStatus, RateStatus.ownRateConfirmed),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'offers to save its own price once it is typed over a sample price',
        setUp: () => seedPaintLine(rateStatus: 'own_rate_unconfirmed'),
        build: () => bloc,
        act: (bloc) async {
          await open(bloc);
          bloc
            ..add(samplePicked(rate: 38))
            ..add(const MaterialRateUpdated('52'));
        },
        verify: (bloc) {
          expect(bloc.state.data.rateStatus, RateStatus.ownRateUnconfirmed);
          expect(bloc.state.data.offersSaveAsDefault, isTrue);
        },
      );
    });
  });
}
