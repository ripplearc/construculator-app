import 'package:construculator/features/calculator/data/data_source/powersync_local_trade_stores_data_source.dart';
import 'package:construculator/features/calculator/data/repositories/trade_stores_repository_impl.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/usecases/find_material_size_usecase.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_trade_stores_database.dart';

void main() {
  late FakeTradeStoresDatabase database;
  late FakeSupabaseWrapper supabase;
  late TradeStoresRepositoryImpl repository;
  late FindMaterialSizeUseCase useCase;

  Length inch(int inches) =>
      Length(inches * Length.ticksPerInch, unit: Unit.inch);

  PieceSize inches(int width, int height, {String? id}) =>
      PieceSize(width: inch(width), height: inch(height), id: id);

  Future<List<StoredSize>> stored(
    SizeStore store, [
    MeasurementSystem system = MeasurementSystem.imperial,
  ]) => repository.watchSizes(store, system).first;

  setUp(() {
    database = FakeTradeStoresDatabase();
    final clock = FakeClockImpl(DateTime.utc(2026, 12, 15, 10));
    supabase = FakeSupabaseWrapper(clock: clock)..setInternalUserId('user-1');
    // The real chain under test; only the database, the JWT and the clock
    // are faked.
    // ignore: no_direct_instantiation
    repository = TradeStoresRepositoryImpl(
      // ignore: no_direct_instantiation
      dataSource: PowerSyncLocalTradeStoresDataSource(database: database),
      supabaseWrapper: supabase,
      clock: clock,
    );
    // ignore: no_direct_instantiation
    useCase = FindMaterialSizeUseCase(repository: repository);
  });

  tearDown(() async {
    repository.dispose();
    await database.closeChanges();
  });

  group('FindMaterialSizeUseCase (row 409: a deleted row is told apart from '
      'one edited elsewhere)', () {
    test('finds an Appendix B sheet size by its default name', () async {
      final found = await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: 'sheet_48x96in'),
      );

      expect(found, (await stored(SizeStore.sheet)).first);
    });

    test('finds a default edited on another phone by the default name the '
        'count still carries, at its new size', () async {
      final first = (await stored(SizeStore.sheet)).first;
      await repository.updateSize(first.copyWith(height: inch(144)));

      final found = await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: 'sheet_48x96in'),
      );

      expect((found!.width, found.height), (inch(48), inch(144)));
    });

    test('finds a Metric default whatever system the tape shows', () async {
      final metricFirst = (await stored(
        SizeStore.sheet,
        MeasurementSystem.metric,
      )).first;

      final found = await useCase(
        trade: Trade.drywall,
        size: PieceSize(
          width: metricFirst.width,
          height: metricFirst.height,
          id: metricFirst.seed,
        ),
      );

      expect(found, metricFirst);
    });

    test('finds a size the user added by its id', () async {
      final added = (await repository.addSize(
        StoredSize(
          store: SizeStore.sheet,
          width: inch(54),
          height: inch(144),
          position: 0,
        ),
      )).getRightOrNull()!;

      final found = await useCase(
        trade: Trade.drywall,
        size: inches(54, 144, id: added.id),
      );

      expect(found, added);
    });

    test('answers nothing for a deleted row', () async {
      final first = (await stored(SizeStore.sheet)).first;
      await repository.deleteSize(first);

      final found = await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: 'sheet_48x96in'),
      );

      expect(found, isNull);
    });

    test('looks in the trade\'s own store: a sheet name is not found among '
        'the masonry sizes', () async {
      final found = await useCase(
        trade: Trade.masonry,
        size: inches(48, 96, id: 'sheet_48x96in'),
      );

      expect(found, isNull);
    });
  });
}
