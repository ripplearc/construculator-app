import 'package:construculator/features/calculator/calculator_module.dart';
import 'package:construculator/features/calculator/data/models/trade_store_seeds.dart';
import 'package:construculator/features/calculator/data/repositories/trade_stores_repository_impl.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_material_counts_usecase.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../helpers/fake_trade_stores_database.dart';
import '../../../helpers/trade_stores_repository_factory.dart';

void main() {
  late FakeTradeStoresDatabase database;
  late TradeStoresRepositoryImpl repository;
  late WatchMaterialCountsUseCase useCase;
  const formatter = QuantityFormatter();
  const squareTicksPerSquareFoot =
      Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;
  const area180 = Area(180.0 * squareTicksPerSquareFoot);

  StoredSize inches(SizeStore store, int width, int height) => StoredSize(
    store: store,
    width: Length(width * Length.ticksPerInch, unit: Unit.inch),
    height: Length(height * Length.ticksPerInch, unit: Unit.inch),
    position: 0,
  );

  List<String> texts(List<TradeCount> counts) => [
    for (final count in counts)
      '${count.trade.offerKey}: ${formatter.format(count.value)} '
          '(${formatter.formatStoredLength(count.size.width)} x '
          '${formatter.formatStoredLength(count.size.height)})',
  ];

  const appendixBSheets = [
    'Drywall: 5.63 (48in x 96in)',
    'Drywall: 5.00 (48in x 108in)',
    'Drywall: 4.50 (48in x 120in)',
  ];

  setUp(() {
    database = FakeTradeStoresDatabase();
    repository = TradeStoresRepositoryFactory.create(
      database,
      now: DateTime.utc(2026, 11, 2, 10),
    );
    // ignore: no_direct_instantiation
    useCase = WatchMaterialCountsUseCase(repository: repository);
  });

  tearDown(() async {
    repository.dispose();
    await database.closeChanges();
  });

  group('WatchMaterialCountsUseCase', () {
    test('S02: 180ft² of drywall over the Appendix B sheet sizes', () async {
      final counts = await useCase(
        trade: Trade.drywall,
        area: area180,
        system: MeasurementSystem.imperial,
      ).first;
      expect(texts(counts), appendixBSheets);
    });

    test('S43: 143ft² of masonry over the Appendix B piece sizes', () async {
      final counts = await useCase(
        trade: Trade.masonry,
        area: const Area(143.0 * squareTicksPerSquareFoot),
        system: MeasurementSystem.imperial,
      ).first;
      expect(texts(counts), [
        'Masonry: 160.88 (8in x 16in)',
        'Masonry: 643.50 (4in x 8in)',
      ]);
    });

    test('172.8 m² of the metric sheet seeds counts 60.00, 53.33 and 48.00 '
        'sheets, since a seed is exact (CA-1466)', () async {
      final squareTicksPerSquareMetre =
          Unit.metre.ticksPerUnit * Unit.metre.ticksPerUnit;
      final counts = await useCase(
        trade: Trade.drywall,
        area: Area(172.8 * squareTicksPerSquareMetre, unit: Unit.metre),
        system: MeasurementSystem.metric,
      ).first;
      const metric = QuantityFormatter(
        preferences: CalculatorPreferences(system: MeasurementSystem.metric),
      );
      expect(
        [
          for (final count in counts)
            '${metric.format(count.value)} '
                '(${metric.formatStoredLength(count.size.width)} x '
                '${metric.formatStoredLength(count.size.height)})',
        ],
        [
          '60.00 (1200mm x 2400mm)',
          '53.33 (1200mm x 2700mm)',
          '48.00 (1200mm x 3000mm)',
        ],
      );
      expect(counts.first.value.value, closeTo(60, 1e-9));
    });

    test('reads the sheet sizes of the unit system asked for', () async {
      final counts = await useCase(
        trade: Trade.drywall,
        area: area180,
        system: MeasurementSystem.metric,
      ).first;
      const metric = QuantityFormatter(
        preferences: CalculatorPreferences(system: MeasurementSystem.metric),
      );
      expect(
        [
          for (final count in counts)
            '${metric.format(count.value)} '
                '(${metric.formatStoredLength(count.size.width)} x '
                '${metric.formatStoredLength(count.size.height)})',
        ],
        [
          '5.81 (1200mm x 2400mm)',
          '5.16 (1200mm x 2700mm)',
          // 16.7225 m² ÷ 3.6 m² is 4.645, which the rounded ticks of the
          // seed read as 4.64 before CA-1466
          '4.65 (1200mm x 3000mm)',
        ],
      );
    });

    test('re-emits when a size is added or edited in the store', () async {
      final stream = useCase(
        trade: Trade.drywall,
        area: area180,
        system: MeasurementSystem.imperial,
      );
      final expectation = expectLater(
        stream.map(texts),
        emitsInOrder([
          appendixBSheets,
          [...appendixBSheets, 'Drywall: 5.63 (48in x 96in)'],
          [...appendixBSheets, 'Drywall: 5.81 (47.23in x 94.48in)'],
        ]),
      );
      final added = await repository.addSize(inches(SizeStore.sheet, 48, 96));
      final stored = added.fold((failure) => throw failure, (size) => size);
      await repository.updateSize(
        stored.copyWith(
          width: const Length(3023, unit: Unit.inch),
          height: const Length(6047, unit: Unit.inch),
        ),
      );
      await expectation;
    });

    test('each count carries what the store calls its size: the default it '
        'stands in for, or the id of a size the user added, so two rows of '
        'one size are two counts', () async {
      await repository.addSize(inches(SizeStore.sheet, 48, 96));
      final counts = await useCase(
        trade: Trade.drywall,
        area: area180,
        system: MeasurementSystem.imperial,
      ).first;
      final stored = await repository
          .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
          .first;
      expect(counts.map((count) => count.size.id), [
        'sheet_48x96in',
        'sheet_48x108in',
        'sheet_48x120in',
        stored.last.id,
      ]);
      expect(stored.last.id, isNotNull);
      expect(counts.first, isNot(counts.last));
      expect(counts.first.value, counts.last.value);
    });

    test('a store whose defaults were all deleted counts nothing', () async {
      for (final seed in TradeStoreSeeds.sizes(
        SizeStore.masonry,
        MeasurementSystem.imperial,
      )) {
        await repository.deleteSize(seed);
      }
      final counts = await useCase(
        trade: Trade.masonry,
        area: area180,
        system: MeasurementSystem.imperial,
      ).first;
      expect(counts, isEmpty);
    });

    test('is bound in the calculator module as a fresh instance', () {
      Modular.init(CalculatorModule(FakeAppBootstrapFactory.create()));
      addTearDown(Modular.destroy);
      final first = Modular.get<WatchMaterialCountsUseCase>();
      expect(first, isA<WatchMaterialCountsUseCase>());
      expect(first, isNot(same(Modular.get<WatchMaterialCountsUseCase>())));
    });
  });
}
