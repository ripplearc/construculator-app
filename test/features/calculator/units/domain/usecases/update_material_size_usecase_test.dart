import 'package:construculator/features/calculator/data/data_source/powersync_local_trade_stores_data_source.dart';
import 'package:construculator/features/calculator/data/repositories/trade_stores_repository_impl.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/usecases/update_material_size_usecase.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_trade_stores_database.dart';

void main() {
  late FakeTradeStoresDatabase database;
  late FakeSupabaseWrapper supabase;
  late TradeStoresRepositoryImpl repository;
  late UpdateMaterialSizeUseCase useCase;
  const formatter = QuantityFormatter();
  const metric = QuantityFormatter(
    preferences: CalculatorPreferences(system: MeasurementSystem.metric),
  );

  Length inch(int inches) =>
      Length(inches * Length.ticksPerInch, unit: Unit.inch);

  Length feet(int feet) =>
      Length(feet * 12 * Length.ticksPerInch, unit: Unit.foot);

  Length mm(int millimetres) =>
      Length.exact(Rational(millimetres * 5, 127), unit: Unit.millimetre);

  Length decimalInches(int tenths) =>
      Length.exact(Rational(tenths, 10), unit: Unit.inch);

  PieceSize inches(int width, int height, {String? id}) =>
      PieceSize(width: inch(width), height: inch(height), id: id);

  StoredSize added(Length width, Length height) => StoredSize(
    store: SizeStore.sheet,
    width: width,
    height: height,
    position: 0,
  );

  Future<List<StoredSize>> stored(
    SizeStore store, [
    MeasurementSystem system = MeasurementSystem.imperial,
  ]) => repository.watchSizes(store, system).first;

  Future<List<String>> shown(
    SizeStore store, [
    MeasurementSystem system = MeasurementSystem.imperial,
    QuantityFormatter writer = formatter,
  ]) async => [
    for (final size in await stored(store, system))
      writer.formatPieceSize(PieceSize(width: size.width, height: size.height)),
  ];

  setUp(() {
    database = FakeTradeStoresDatabase();
    final clock = FakeClockImpl(DateTime.utc(2026, 11, 26, 10));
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
    useCase = UpdateMaterialSizeUseCase(repository: repository);
  });

  tearDown(() async {
    repository.dispose();
    await database.closeChanges();
  });

  group('UpdateMaterialSizeUseCase (rule 4.7: "Update rewrites the stored '
      'row the pill came from")', () {
    test('rewrites an Appendix B sheet size in its place, 48in x 96in to '
        '48in x 100in, and answers the size as stored (walkthrough 19.1; '
        'row 220)', () async {
      final updated = await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: 'sheet_48x96in'),
        width: inch(48),
        height: inch(100),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 100in',
        '48in x 108in',
        '48in x 120in',
      ]);
      final row = updated.getRightOrNull()!;
      expect((row.width, row.height), (inch(48), inch(100)));
      expect(row, (await stored(SizeStore.sheet)).first);
    });

    test('rewrites the width and the height each to its own measure', () async {
      await useCase(
        trade: Trade.drywall,
        size: inches(48, 108, id: 'sheet_48x108in'),
        width: inch(54),
        height: inch(144),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 96in',
        '54in x 144in',
        '48in x 120in',
      ]);
    });

    test('rewrites the row a size is named by, of two rows with one size: '
        'the added one changes and the default stays', () async {
      await repository.addSize(
        StoredSize(
          store: SizeStore.sheet,
          width: inch(48),
          height: inch(96),
          position: 0,
        ),
      );
      final added = (await stored(SizeStore.sheet)).last;

      await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: added.id),
        width: inch(48),
        height: inch(100),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 96in',
        '48in x 108in',
        '48in x 120in',
        '48in x 100in',
      ]);
      expect((await stored(SizeStore.sheet)).last.id, added.id);
    });

    test('a size with no name rewrites the row with its measure', () async {
      await useCase(
        trade: Trade.drywall,
        size: inches(48, 120),
        width: inch(48),
        height: inch(144),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 96in',
        '48in x 108in',
        '48in x 144in',
      ]);
    });

    test('a size the store no longer holds is added back as a new row, '
        'after the last one (row 409)', () async {
      final first = (await stored(SizeStore.sheet)).first;
      await repository.deleteSize(first);

      final updated = await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: first.seed),
        width: inch(48),
        height: inch(100),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 108in',
        '48in x 120in',
        '48in x 100in',
      ]);
      expect(updated.getRightOrNull()!.id, isNotNull);
    });

    test('a deleted row whose size is still stored once rewrites that equal '
        'row: no new row (row 527)', () async {
      await repository.addSize(
        StoredSize(
          store: SizeStore.sheet,
          width: inch(48),
          height: inch(96),
          position: 0,
        ),
      );
      final added = (await stored(SizeStore.sheet)).last;
      await repository.deleteSize(added);

      await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: added.id),
        width: inch(48),
        height: inch(100),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 100in',
        '48in x 108in',
        '48in x 120in',
      ]);
      expect((await stored(SizeStore.sheet)).first.seed, 'sheet_48x96in');
    });

    test(
      'a deleted row whose size is stored once in other units, 4ft x '
      '8ft for 48in x 96in, rewrites that row: no new row (row 527)',
      () async {
        await repository.addSize(
          StoredSize(
            store: SizeStore.sheet,
            width: feet(4),
            height: feet(8),
            position: 0,
          ),
        );
        final defaultRow = (await stored(SizeStore.sheet)).first;
        await repository.deleteSize(defaultRow);

        await useCase(
          trade: Trade.drywall,
          size: inches(48, 96, id: defaultRow.seed),
          width: inch(48),
          height: inch(100),
          system: MeasurementSystem.imperial,
        );

        expect(await shown(SizeStore.sheet), [
          '48in x 108in',
          '48in x 120in',
          '48in x 100in',
        ]);
      },
    );

    test('a deleted row is not stood in for by a stored row of the same '
        'height and another width: 54in x 96in stays and 48in x 100in is '
        'added back (rows 527, 409)', () async {
      await repository.addSize(
        StoredSize(
          store: SizeStore.sheet,
          width: inch(54),
          height: inch(96),
          position: 0,
        ),
      );
      final defaultRow = (await stored(SizeStore.sheet)).first;
      await repository.deleteSize(defaultRow);

      await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: defaultRow.seed),
        width: inch(48),
        height: inch(100),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 108in',
        '48in x 120in',
        '54in x 96in',
        '48in x 100in',
      ]);
    });

    test('a default rewritten once is rewritten again by its default name, '
        'in the same row', () async {
      final first = await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: 'sheet_48x96in'),
        width: inch(48),
        height: inch(100),
        system: MeasurementSystem.imperial,
      );
      final second = await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: 'sheet_48x96in'),
        width: inch(48),
        height: inch(110),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 110in',
        '48in x 108in',
        '48in x 120in',
      ]);
      expect(second.getRightOrNull()!.id, first.getRightOrNull()!.id);
    });

    test('a masonry piece is rewritten in the masonry store, and one added '
        'back goes there too', () async {
      await useCase(
        trade: Trade.masonry,
        size: inches(8, 16),
        width: inch(6),
        height: inch(6),
        system: MeasurementSystem.imperial,
      );
      await useCase(
        trade: Trade.masonry,
        size: inches(1, 2, id: 'a size no store holds'),
        width: inch(3),
        height: inch(5),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.masonry), [
        '6in x 6in',
        '4in x 8in',
        '3in x 5in',
      ]);
      expect(await shown(SizeStore.sheet), hasLength(3));
    });

    test('under Metric the metric default is the one rewritten, and the '
        'Imperial sizes stay', () async {
      final defaults = await stored(SizeStore.sheet, MeasurementSystem.metric);

      await useCase(
        trade: Trade.drywall,
        size: PieceSize(
          width: defaults.first.width,
          height: defaults.first.height,
          id: defaults.first.seed,
        ),
        width: defaults.first.width,
        height: defaults.last.height,
        system: MeasurementSystem.metric,
      );

      expect(
        (await shown(SizeStore.sheet, MeasurementSystem.metric, metric)).first,
        '1200mm x 3000mm',
      );
      expect((await shown(SizeStore.sheet)).first, '48in x 96in');
    });

    test('a deleted size typed in mm rewrites the equal row added again in '
        'mm: four rows, the added one now 50in x 100in (row 527)', () async {
      await repository.addSize(added(inch(40), inch(80)));
      final first = (await stored(SizeStore.sheet)).last;
      final typed = (await useCase(
        trade: Trade.drywall,
        size: inches(40, 80, id: first.id),
        width: mm(1200),
        height: mm(2500),
        system: MeasurementSystem.imperial,
      )).getRightOrNull()!;
      await repository.deleteSize(typed);
      await repository.addSize(added(mm(1200), mm(2500)));
      final again = (await stored(SizeStore.sheet)).last;

      await useCase(
        trade: Trade.drywall,
        size: typed.piece,
        width: inch(50),
        height: inch(100),
        system: MeasurementSystem.imperial,
      );

      final rows = await stored(SizeStore.sheet);
      expect(rows, hasLength(4));
      expect(
        (rows.last.id, rows.last.width, rows.last.height),
        (again.id, inch(50), inch(100)),
      );
    });

    test('a deleted size typed in decimal inches finer than 1/64in, 47.3in '
        'x 96.1in, rewrites the equal row added again: no new row '
        '(row 527)', () async {
      await repository.addSize(added(decimalInches(473), decimalInches(961)));
      final first = (await stored(SizeStore.sheet)).last;
      await repository.deleteSize(first);
      await repository.addSize(added(decimalInches(473), decimalInches(961)));
      final again = (await stored(SizeStore.sheet)).last;

      await useCase(
        trade: Trade.drywall,
        size: first.piece,
        width: inch(50),
        height: inch(100),
        system: MeasurementSystem.imperial,
      );

      final rows = await stored(SizeStore.sheet);
      expect(rows, hasLength(4));
      expect(
        (rows.last.id, rows.last.width, rows.last.height),
        (again.id, inch(50), inch(100)),
      );
    });

    test('an Imperial default updated under Metric is rewritten in its '
        'place, and shows under Metric too, after the last size, as a size '
        'the user added (rule 4.7, row 632)', () async {
      await useCase(
        trade: Trade.drywall,
        size: inches(48, 96, id: 'sheet_48x96in'),
        width: inch(48),
        height: inch(100),
        system: MeasurementSystem.metric,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 100in',
        '48in x 108in',
        '48in x 120in',
      ]);
      expect(await shown(SizeStore.sheet, MeasurementSystem.metric, metric), [
        '1200mm x 2400mm',
        '1200mm x 2700mm',
        '1200mm x 3000mm',
        '1219mm x 2540mm',
      ]);
    });

    test('a Metric default updated under Imperial is rewritten in its '
        'place, and shows under Imperial too, after the last size, as a size '
        'the user added (rule 4.7, row 632)', () async {
      final metricDefault = (await stored(
        SizeStore.sheet,
        MeasurementSystem.metric,
      )).first;

      await useCase(
        trade: Trade.drywall,
        size: metricDefault.piece,
        width: mm(1200),
        height: mm(2500),
        system: MeasurementSystem.imperial,
      );

      expect(await shown(SizeStore.sheet, MeasurementSystem.metric, metric), [
        '1200mm x 2500mm',
        '1200mm x 2700mm',
        '1200mm x 3000mm',
      ]);
      expect(await shown(SizeStore.sheet), [
        '48in x 96in',
        '48in x 108in',
        '48in x 120in',
        '47.24in x 98.43in',
      ]);
    });

    test('under Metric, a deleted row the size of the Imperial default '
        '48in x 96in rewrites that default: no second 48in x 96in '
        '(row 527)', () async {
      await repository.addSize(added(inch(48), inch(96)));
      final user = (await stored(SizeStore.sheet)).last;
      await repository.deleteSize(user);

      await useCase(
        trade: Trade.drywall,
        size: user.piece,
        width: inch(48),
        height: inch(96),
        system: MeasurementSystem.metric,
      );

      expect(await shown(SizeStore.sheet), [
        '48in x 96in',
        '48in x 108in',
        '48in x 120in',
      ]);
      expect((await stored(SizeStore.sheet)).first.id, isNotNull);
    });

    test('under Metric, of two stored rows equal to a deleted one, the one '
        'the Metric list shows first is rewritten (row 527)', () async {
      await repository.addSize(added(mm(1200), mm(2400)));
      await repository.addSize(added(mm(1200), mm(2400)));
      final deleted = (await stored(SizeStore.sheet)).last;
      await repository.deleteSize(deleted);

      await useCase(
        trade: Trade.drywall,
        size: deleted.piece,
        width: mm(1200),
        height: mm(2500),
        system: MeasurementSystem.metric,
      );

      expect(await shown(SizeStore.sheet, MeasurementSystem.metric, metric), [
        '1200mm x 2500mm',
        '1200mm x 2700mm',
        '1200mm x 3000mm',
        '1200mm x 2400mm',
      ]);
    });

    test('an added row answers as the store keeps it: 4ft wide and 100in '
        'high, so the count and the store name one size (rows 220, '
        '434)', () async {
      await repository.addSize(added(inch(48), inch(96)));
      final user = (await stored(SizeStore.sheet)).last;

      final updated = (await useCase(
        trade: Trade.drywall,
        size: user.piece,
        width: feet(4),
        height: inch(100),
        system: MeasurementSystem.imperial,
      )).getRightOrNull()!;

      final row = (await stored(SizeStore.sheet)).last;
      expect(updated, row);
      expect(updated.piece, row.piece);
    });

    test('an added row updated to 1200mm x 2464mm answers as the store '
        'keeps it (rows 220, 434)', () async {
      await repository.addSize(added(inch(48), inch(96)));
      final user = (await stored(SizeStore.sheet)).last;

      final updated = (await useCase(
        trade: Trade.drywall,
        size: user.piece,
        width: mm(1200),
        height: mm(2464),
        system: MeasurementSystem.imperial,
      )).getRightOrNull()!;

      final row = (await stored(SizeStore.sheet)).last;
      expect(updated, row);
      expect(updated.piece, row.piece);
    });

    test(
      'with nobody signed in the store refuses and nothing changes',
      () async {
        supabase.setInternalUserId(null);

        final updated = await useCase(
          trade: Trade.drywall,
          size: inches(48, 96, id: 'sheet_48x96in'),
          width: inch(48),
          height: inch(100),
          system: MeasurementSystem.imperial,
        );

        expect(updated.isLeft(), isTrue);
        supabase.setInternalUserId('user-1');
        expect((await shown(SizeStore.sheet)).first, '48in x 96in');
      },
    );
  });
}
