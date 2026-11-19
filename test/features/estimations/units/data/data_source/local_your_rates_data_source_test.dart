import 'dart:async';

import 'package:construculator/features/estimation/data/data_source/interfaces/your_rates_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/local_your_rates_data_source.dart';
import 'package:construculator/features/estimation/data/models/your_rate_entry_dto.dart';
import 'package:construculator/libraries/powersync/models/your_rate_id.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_your_rates_database.dart';

void main() {
  group('LocalYourRatesDataSource', () {
    late FakeYourRatesDatabase database;
    late FakeClockImpl clock;
    late YourRatesDataSource dataSource;

    Map<String, Object?> row({
      required String id,
      String companyId = 'company-1',
      String category = 'equipment',
      String itemName = 'Excavator',
      String savedAt = '2026-09-23T12:00:00.000Z',
    }) => {
      'id': id,
      'company_id': companyId,
      'category': category,
      'item_name': itemName,
      'rate_amount': 250.0,
      'rate_currency': 'USD',
      'unit': null,
      'equipment_method': 'day',
      'entry_label': null,
      'saved_at': savedAt,
      'created_at': savedAt,
      'updated_at': savedAt,
    };

    YourRateEntryDto newDto({
      String companyId = 'company-1',
      String category = 'equipment',
      String itemName = 'Excavator',
      double rateAmount = 250.0,
      String? entryLabel,
    }) => YourRateEntryDto(
      id: '',
      companyId: companyId,
      category: category,
      itemName: itemName,
      rateAmount: rateAmount,
      rateCurrency: 'USD',
      equipmentMethod: 'day',
      entryLabel: entryLabel,
      savedAt: '2026-10-01T08:00:00.000Z',
    );

    setUp(() {
      database = FakeYourRatesDatabase();
      clock = FakeClockImpl();
      Modular.init(_DataSourceTestModule(database, clock));
      dataSource = Modular.get<YourRatesDataSource>();
    });

    tearDown(Modular.destroy);

    group('loadRates', () {
      test(
        'returns the rows that sync delivered, with no network call',
        () async {
          database.seedRow(row(id: 'a'));

          final rates = await dataSource.loadRates();

          expect(rates.map((rate) => rate.id), ['a']);
        },
      );

      test(
        'keeps one company\'s rows out of another company\'s read',
        () async {
          database.seedRow(row(id: 'mine'));
          database.seedRow(row(id: 'theirs', companyId: 'company-2'));

          final rates = await dataSource.loadRates(companyId: 'company-1');

          expect(rates.map((rate) => rate.id), ['mine']);
        },
      );

      test('returns only the asked category', () async {
        database.seedRow(row(id: 'equipment-row'));
        database.seedRow(row(id: 'labor-row', category: 'labor'));

        final rates = await dataSource.loadRates(category: 'labor');

        expect(rates.map((rate) => rate.id), ['labor-row']);
      });

      test('orders most recently saved first', () async {
        database.seedRow(row(id: 'older', savedAt: '2026-09-01T00:00:00.000Z'));
        database.seedRow(row(id: 'newer', savedAt: '2026-09-02T00:00:00.000Z'));

        final rates = await dataSource.loadRates();

        expect(rates.map((rate) => rate.id), ['newer', 'older']);
      });

      test(
        'orders a synced timestamp and a locally written one by time',
        () async {
          database.seedRow(
            row(id: 'synced', savedAt: '2026-09-02 00:00:00+00'),
          );
          database.seedRow(
            row(id: 'local', savedAt: '2026-09-02T09:00:00.000Z'),
          );

          final rates = await dataSource.loadRates();

          expect(rates.map((rate) => rate.id), ['local', 'synced']);
        },
      );

      test('caps the result at the limit after ordering', () async {
        database.seedRow(
          row(id: 'oldest', savedAt: '2026-09-01T00:00:00.000Z'),
        );
        database.seedRow(
          row(id: 'middle', savedAt: '2026-09-02T00:00:00.000Z'),
        );
        database.seedRow(
          row(id: 'newest', savedAt: '2026-09-03T00:00:00.000Z'),
        );

        final rates = await dataSource.loadRates(limit: 2);

        expect(rates.map((rate) => rate.id), ['newest', 'middle']);
      });

      test('reports a read the phone cannot do', () async {
        database.getAllError = StateError('database locked');

        await expectLater(dataSource.loadRates(), throwsStateError);
      });
    });

    group('insertRate', () {
      test('gives the new row the id its identity works out to', () async {
        final saved = await dataSource.insertRate(newDto());

        final rates = await dataSource.loadRates();
        expect(
          saved.id,
          YourRateId.of(
            companyId: 'company-1',
            category: 'equipment',
            itemName: 'Excavator',
            equipmentMethod: 'day',
          ),
        );
        expect(rates.map((rate) => rate.id), [saved.id]);
      });

      test('gives a labelled and an unlabelled entry two ids and keeps both '
          'rows', () async {
        final unlabelled = await dataSource.insertRate(newDto());
        final labelled = await dataSource.insertRate(
          newDto(entryLabel: 'With operator'),
        );

        final rates = await dataSource.loadRates(companyId: 'company-1');
        expect(labelled.id, isNot(unlabelled.id));
        expect(rates.map((rate) => rate.id), {unlabelled.id, labelled.id});
      });

      test('gives a label that differs only by capital letters or extra spaces '
          'the same id', () async {
        final first = await dataSource.insertRate(
          newDto(entryLabel: 'With operator'),
        );
        await dataSource.deleteRateById(first.id);
        final second = await dataSource.insertRate(
          newDto(entryLabel: '  WITH   Operator '),
        );

        expect(second.id, first.id);
      });

      test('ignores an id the caller put on the entry', () async {
        final saved = await dataSource.insertRate(
          YourRateEntryDto(
            id: 'chosen-by-caller',
            companyId: 'company-1',
            category: 'equipment',
            itemName: 'Excavator',
            rateAmount: 250,
            rateCurrency: 'USD',
            equipmentMethod: 'day',
            savedAt: '2026-10-01T08:00:00.000Z',
          ),
        );

        expect(saved.id, isNot('chosen-by-caller'));
      });

      test('stamps created and updated time from the clock', () async {
        clock.advance(const Duration(hours: 1));

        final saved = await dataSource.insertRate(newDto());

        final expected = clock.now().toUtc().toIso8601String();
        expect(saved.createdAt, expected);
        expect(saved.updatedAt, expected);
      });

      test('keeps every saved value', () async {
        final saved = await dataSource.insertRate(
          newDto(itemName: 'Skid steer', rateAmount: 310, entryLabel: '20 ton'),
        );

        expect(saved.itemName, 'Skid steer');
        expect(saved.rateAmount, 310);
        expect(saved.entryLabel, '20 ton');
        expect(saved.equipmentMethod, 'day');
      });

      test('reports a write the phone cannot do', () async {
        database.executeError = StateError('disk full');

        await expectLater(dataSource.insertRate(newDto()), throwsStateError);
      });
    });

    group('updateRate', () {
      test('replaces the price on the row with that id', () async {
        final saved = await dataSource.insertRate(newDto());

        await dataSource.updateRate(saved.id, newDto(rateAmount: 400));

        final rates = await dataSource.loadRates();
        expect(rates.single.rateAmount, 400);
      });

      test(
        'moves updated time forward and leaves created time alone',
        () async {
          final saved = await dataSource.insertRate(newDto());
          clock.advance(const Duration(hours: 2));

          final updated = await dataSource.updateRate(saved.id, newDto());

          expect(updated.createdAt, saved.createdAt);
          expect(updated.updatedAt, isNot(saved.updatedAt));
        },
      );

      test('reports a row that is not on the phone', () async {
        await expectLater(
          dataSource.updateRate('missing', newDto()),
          throwsStateError,
        );
      });
    });

    group('putRate', () {
      test('writes the whole row over the row with that id', () async {
        final saved = await dataSource.insertRate(newDto());

        final put = await dataSource.putRate(saved.id, newDto(rateAmount: 400));

        final rates = await dataSource.loadRates();
        expect(rates.single.rateAmount, 400);
        expect(put.id, saved.id);
      });

      test('queues a full row, not a change to the old row', () async {
        final saved = await dataSource.insertRate(newDto());
        database.reset();

        await dataSource.putRate(saved.id, newDto(rateAmount: 400));

        expect(database.updatedRowIds, isEmpty);
        expect(database.insertedRows.single['id'], saved.id);
      });

      test('writes a row the phone does not hold yet', () async {
        final put = await dataSource.putRate('new-id', newDto());

        expect(put.id, 'new-id');
      });

      test('reports a write the phone cannot do', () async {
        database.executeError = StateError('disk full');

        await expectLater(dataSource.putRate('r1', newDto()), throwsStateError);
      });
    });

    group('deleteRateById', () {
      test('removes the row with that id and keeps the others', () async {
        final removed = await dataSource.insertRate(newDto());
        final kept = await dataSource.insertRate(newDto(itemName: 'Dozer'));

        await dataSource.deleteRateById(removed.id);

        final rates = await dataSource.loadRates();
        expect(rates.map((rate) => rate.id), [kept.id]);
      });

      test('does nothing for an id the phone does not hold', () async {
        final kept = await dataSource.insertRate(newDto());

        await dataSource.deleteRateById('missing');

        final rates = await dataSource.loadRates();
        expect(rates.map((rate) => rate.id), [kept.id]);
      });

      test('reports a write the phone cannot do', () async {
        database.executeError = StateError('disk full');

        await expectLater(dataSource.deleteRateById('any'), throwsStateError);
      });
    });

    group('sync stream', () {
      test('is activated once however many reads and writes follow', () async {
        await dataSource.loadRates();
        await dataSource.insertRate(newDto());
        await dataSource.loadRates();

        expect(database.syncStreamCalls, ['user_rates']);
      });

      test('is waited on for its first rows before the first read', () async {
        database.firstSyncGate = Completer();

        final read = dataSource.loadRates();
        await database.firstSyncRequested;
        expect(database.getAllCalls, isEmpty);

        database.firstSyncGate!.complete();
        await read;

        expect(database.getAllCalls, hasLength(1));
      });

      test('holds a second read until the first sync is done', () {
        fakeAsync((async) {
          database.firstSyncGate = Completer();
          dataSource.loadRates();
          async.flushMicrotasks();
          dataSource.loadRates();
          async.flushMicrotasks();

          expect(database.getAllCalls, isEmpty);

          database.firstSyncGate!.complete();
          async.flushMicrotasks();

          expect(database.getAllCalls, hasLength(2));
        });
      });

      test('is not waited on for ever when it cannot sync', () {
        fakeAsync((async) {
          database.firstSyncGate = Completer();
          var finished = false;
          dataSource.loadRates().then((_) => finished = true);

          async.elapse(const Duration(seconds: 2));
          expect(finished, isFalse);

          async.elapse(const Duration(seconds: 2));
          expect(finished, isTrue);
        });
      });

      test(
        'is waited on by waitForFirstSync until its first rows come',
        () async {
          database.firstSyncGate = Completer();
          var finished = false;

          final waiting = dataSource
              .waitForFirstSync(atMost: const Duration(hours: 1))
              .then((_) => finished = true);
          await database.firstSyncRequested;
          expect(finished, isFalse);

          database.firstSyncGate!.complete();
          await waiting;

          expect(finished, isTrue);
        },
      );

      test('is not waited on by waitForFirstSync for longer than atMost', () {
        fakeAsync((async) {
          database.firstSyncGate = Completer();
          var finished = false;
          dataSource
              .waitForFirstSync(atMost: const Duration(seconds: 1))
              .then((_) => finished = true);

          async.elapse(const Duration(milliseconds: 999));
          expect(finished, isFalse);

          async.elapse(const Duration(milliseconds: 1));
          expect(finished, isTrue);
        });
      });

      test('is read at once after waitForFirstSync stopped waiting', () {
        fakeAsync((async) {
          database.firstSyncGate = Completer();
          dataSource.waitForFirstSync(atMost: const Duration(seconds: 1));
          async.elapse(const Duration(seconds: 1));

          dataSource.loadRates();
          async.flushMicrotasks();

          expect(database.getAllCalls, hasLength(1));
        });
      });

      test('is written at once after waitForFirstSync stopped waiting', () {
        fakeAsync((async) {
          database.firstSyncGate = Completer();
          dataSource.waitForFirstSync(atMost: const Duration(seconds: 1));
          async.elapse(const Duration(seconds: 1));

          dataSource.insertRate(newDto());
          async.flushMicrotasks();

          expect(database.insertedRows, hasLength(1));
        });
      });

      test('keeps a read that began first waiting for the default wait', () {
        fakeAsync((async) {
          database.firstSyncGate = Completer();
          var readFinished = false;
          var waitFinished = false;
          dataSource.loadRates().then((_) => readFinished = true);
          async.flushMicrotasks();
          dataSource
              .waitForFirstSync(atMost: const Duration(seconds: 1))
              .then((_) => waitFinished = true);

          async.elapse(const Duration(seconds: 1));
          expect(waitFinished, isTrue);
          expect(readFinished, isFalse);

          async.elapse(const Duration(seconds: 2));
          expect(readFinished, isTrue);
        });
      });

      test('is not activated again by waitForFirstSync once it is', () async {
        await dataSource.loadRates();

        await dataSource.waitForFirstSync(atMost: const Duration(seconds: 1));

        expect(database.syncStreamCalls, ['user_rates']);
      });

      test('is reported by waitForFirstSync when it cannot start', () async {
        database.syncStreamError = StateError('not ready');

        await expectLater(
          dataSource.waitForFirstSync(atMost: const Duration(seconds: 1)),
          throwsStateError,
        );
      });

      test('is waited on again after the one waitForFirstSync gave up on '
          'failed', () {
        fakeAsync((async) {
          final held = database.firstSyncGate = Completer();
          dataSource.waitForFirstSync(atMost: const Duration(seconds: 1));
          async.elapse(const Duration(seconds: 1));

          database.firstSyncGate = null;
          held.completeError(StateError('sync broke'));
          async.flushMicrotasks();
          dataSource.loadRates();
          async.flushMicrotasks();

          expect(database.syncStreamCalls, ['user_rates', 'user_rates']);
        });
      });

      test('is not waited on again by waitForFirstSync once one wait gave '
          'up', () {
        fakeAsync((async) {
          database.firstSyncGate = Completer();
          dataSource.waitForFirstSync(atMost: const Duration(seconds: 1));
          async.elapse(const Duration(seconds: 1));

          var secondFinished = false;
          dataSource
              .waitForFirstSync(atMost: const Duration(seconds: 1))
              .then((_) => secondFinished = true);
          async.flushMicrotasks();

          expect(secondFinished, isTrue);
        });
      });

      test('is released when the data source is disposed', () async {
        await dataSource.loadRates();

        await (dataSource as LocalYourRatesDataSource).dispose();

        expect(database.syncStreamUnsubscribes, ['user_rates']);
      });

      test('is retried on the next call after activating it failed', () async {
        database.syncStreamError = StateError('not ready');
        await expectLater(dataSource.loadRates(), throwsStateError);
        database.syncStreamError = null;

        final rates = await dataSource.loadRates();

        expect(rates, isEmpty);
        expect(database.syncStreamCalls, ['user_rates', 'user_rates']);
      });
    });
  });
}

class _DataSourceTestModule extends Module {
  final FakeYourRatesDatabase database;
  final FakeClockImpl clock;

  _DataSourceTestModule(this.database, this.clock);

  @override
  void binds(Injector i) {
    i.addSingleton<YourRatesDataSource>(
      () => LocalYourRatesDataSource(database: database, clock: clock),
    );
  }
}
