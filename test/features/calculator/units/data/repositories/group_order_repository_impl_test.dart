import 'package:async/async.dart';
import 'package:construculator/features/calculator/calculator_module.dart';
import 'package:construculator/features/calculator/data/data_source/interfaces/local_group_order_data_source.dart';
import 'package:construculator/features/calculator/data/repositories/group_order_repository_impl.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../helpers/fake_trade_stores_database.dart';

void main() {
  late FakeTradeStoresDatabase database;
  late LocalGroupOrderDataSource dataSource;
  late FakeClockImpl clock;
  late GroupOrderRepositoryImpl repository;
  const defaults = ['Basic Geometry', 'Shapes', 'Materials', 'Unit', 'Trig'];
  const unitFirst = ['Unit', 'Basic Geometry', 'Shapes', 'Materials', 'Trig'];

  Matcher isLeft(CalculatorErrorType errorType) =>
      predicate<Either<Failure, Object?>>(
        (result) => result.fold(
          (f) => f == CalculatorFailure(errorType: errorType),
          (_) => false,
        ),
        'Left(CalculatorFailure($errorType))',
      );

  setUp(() {
    database = FakeTradeStoresDatabase();
    Modular.init(
      CalculatorModule(
        FakeAppBootstrapFactory.create(powerSyncDatabase: database),
      ),
    );
    // Modular keeps the first test's database across destroy.
    Modular.replaceInstance<PowerSyncDatabase>(database);
    dataSource = Modular.get<LocalGroupOrderDataSource>();
    clock = FakeClockImpl(DateTime.utc(2026, 11, 25, 9));
    // ignore: no_direct_instantiation, reason: the test hands in its own default order, which the module cannot take
    repository = GroupOrderRepositoryImpl(
      dataSource: dataSource,
      clock: clock,
      defaultOrder: defaults,
    );
  });

  tearDown(() async {
    repository.dispose();
    await database.closeChanges();
    Modular.destroy();
  });

  group('GroupOrderRepositoryImpl', () {
    test('shows the default order until one is saved, then the saved one, '
        'and the order set is the order shown after a restart', () async {
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final events = StreamQueue(repository.watchGroupOrder());
      expect(await events.next, defaults);
      expect(
        await repository.saveGroupOrder(unitFirst),
        isA<Right<Object?, Object?>>(),
      );
      expect(await events.next, unitFirst);
      await events.cancel();

      // a restart: a new data source and repository over the same database
      Modular.dispose<LocalGroupOrderDataSource>();
      // ignore: no_direct_instantiation, reason: the test hands in its own default order, which the module cannot take
      final restarted = GroupOrderRepositoryImpl(
        dataSource: Modular.get<LocalGroupOrderDataSource>(),
        clock: clock,
        defaultOrder: defaults,
      );
      expect(await restarted.watchGroupOrder().first, unitFirst);
      restarted.dispose();
      expect(
        database.tables['calculator_group_order']!.single['updated_at'],
        '2026-11-25T09:00:00.000Z',
      );
    });

    test('a stored order that does not name this build\'s groups once each '
        'shows the default: a missing group, an extra one, a repeat, an '
        'unknown id', () async {
      for (final stale in [
        ['Unit', 'Shapes', 'Materials', 'Trig'],
        ['Unit', 'Basic Geometry', 'Shapes', 'Materials', 'Trig', 'More'],
        ['Unit', 'Unit', 'Shapes', 'Materials', 'Trig'],
        ['Unit', 'Basic Geometry', 'Shapes', 'Materials', 'Trigonometry'],
      ]) {
        await dataSource.replaceGroupOrder(stale, clock.now());
        expect(
          await repository.watchGroupOrder().first,
          defaults,
          reason: '$stale',
        );
      }
      await dataSource.replaceGroupOrder(unitFirst, clock.now());
      expect(await repository.watchGroupOrder().first, unitFirst);
    });

    test('the group ids are a stored format: a row an earlier build wrote '
        'with these exact words is read back as the user\'s order, and a '
        'save writes them as they are (L3, CA-1307)', () async {
      expect(CalculatorGroupId.defaultOrder, [
        'Basic Geometry',
        'Shapes',
        'Materials',
        'Unit',
        'Trigonometry',
      ]);
      // ignore: no_direct_instantiation
      final shipped = GroupOrderRepositoryImpl(
        dataSource: dataSource,
        clock: clock,
        defaultOrder: CalculatorGroupId.defaultOrder,
      );
      await database.execute(
        'INSERT INTO calculator_group_order (id, group_order, updated_at) '
        'VALUES (?, ?, ?)',
        [
          'group_order',
          '["Unit","Basic Geometry","Shapes","Materials","Trigonometry"]',
          '2026-11-25T09:00:00.000Z',
        ],
      );
      expect(await shipped.watchGroupOrder().first, [
        CalculatorGroupId.unit,
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
        CalculatorGroupId.trigonometry,
      ]);

      await shipped.saveGroupOrder(CalculatorGroupId.defaultOrder);
      expect(
        database.tables['calculator_group_order']!.single['group_order'],
        '["Basic Geometry","Shapes","Materials","Unit","Trigonometry"]',
      );
    });

    test('an empty stored order shows the default', () async {
      await dataSource.replaceGroupOrder(const [], clock.now());
      expect(await repository.watchGroupOrder().first, defaults);
    });

    test('an error the store raises on the watch that is not an unreadable '
        'row is passed through, not turned into the default', () async {
      final order = repository.watchGroupOrder();
      final saw = expectLater(
        order,
        emitsInOrder([defaults, emitsError(isA<StateError>())]),
      );
      await expectLater(order, emits(defaults));
      database.readError = StateError('locked');
      await database.execute(
        'INSERT INTO calculator_group_order (id, group_order, updated_at) '
        'VALUES (?, ?, ?)',
        ['group_order', '["Unit"]', '2026-11-25T09:00:00.000Z'],
      );
      await saw;
      database.readError = null;
    });

    test(
      'an error the watch raises that is not an unreadable row is '
      'reported once, as an error; an unreadable row is not reported',
      () async {
        final sentry = FakeSentryWrapper();
        AppLogger.setSentryWrapper(sentry);
        addTearDown(() => AppLogger.setSentryWrapper(null));
        final order = repository.watchGroupOrder();
        final saw = expectLater(
          order,
          emitsInOrder([defaults, emitsError(isA<StateError>()), defaults]),
        );
        await expectLater(order, emits(defaults));
        final error = StateError('locked');
        database.readError = error;
        await database.execute(
          'INSERT INTO calculator_group_order (id, group_order, updated_at) '
          'VALUES (?, ?, ?)',
          ['group_order', '["Unit"]', '2026-11-25T09:00:00.000Z'],
        );
        database.readError = null;
        await database.execute(
          'UPDATE calculator_group_order SET group_order = ?, updated_at = ? '
          'WHERE id = ?',
          ['not json', '2026-11-25T09:01:00.000Z', 'group_order'],
        );
        await saw;

        expect(sentry.exceptions.map((call) => call.exception.toString()), [
          'StateError',
        ]);
      },
    );

    test('the same order saved twice is shown once; the watch\'s next order '
        'is the next different one', () async {
      const trigFirst = [
        'Trig',
        'Unit',
        'Basic Geometry',
        'Shapes',
        'Materials',
      ];
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final events = StreamQueue(repository.watchGroupOrder());
      expect(await events.next, defaults);
      await repository.saveGroupOrder(unitFirst);
      expect(await events.next, unitFirst);
      await repository.saveGroupOrder(unitFirst);
      await repository.saveGroupOrder(trigFirst);
      expect(await events.next, trigFirst);
      await events.cancel();
    });

    test('a row this build cannot read shows the default and keeps the '
        'watch alive', () async {
      await dataSource.replaceGroupOrder(unitFirst, clock.now());
      database.tables['calculator_group_order']!.single['group_order'] = '[1]';
      expect(await repository.watchGroupOrder().first, defaults);
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final events = StreamQueue(repository.watchGroupOrder());
      expect(await events.next, defaults);
      await dataSource.replaceGroupOrder(unitFirst, clock.now());
      expect(await events.next, unitFirst, reason: 'the watch stays alive');
      await events.cancel();
    });

    test('a save the store refuses is a storage failure', () async {
      database.writeError = StateError('full');
      expect(
        await repository.saveGroupOrder(unitFirst),
        isLeft(CalculatorErrorType.storageError),
      );
    });

    test('dispose ends the watches handed out', () async {
      final order = repository.watchGroupOrder();
      final ended = expectLater(order, emitsInOrder([defaults, emitsDone]));
      await expectLater(order, emits(defaults));
      repository.dispose();
      await ended;
    });

    test('dispose returns when the store refuses to let a watch go, and the '
        'watch still ends', () async {
      final order = repository.watchGroupOrder();
      final ended = expectLater(order, emitsInOrder([defaults, emitsDone]));
      await expectLater(order, emits(defaults));
      database.cancelError = StateError('busy');
      expect(repository.dispose, returnsNormally);
      await ended;
      database.cancelError = null;
    });

    test('dispose twice does not throw', () async {
      final order = repository.watchGroupOrder();
      final ended = expectLater(order, emitsInOrder([defaults, emitsDone]));
      await expectLater(order, emits(defaults));
      expect(repository.dispose, returnsNormally);
      expect(repository.dispose, returnsNormally);
      await ended;
    });
  });
}
