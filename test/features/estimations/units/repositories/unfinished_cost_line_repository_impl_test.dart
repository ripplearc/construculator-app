import 'dart:async';
import 'dart:convert';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';

UserCredential _credential(String id) => UserCredential(
  id: id,
  email: '$id@example.com',
  metadata: const {},
  createdAt: DateTime(2026),
);

final _openedAt = DateTime(2026, 11, 10, 9);

UnfinishedCostLine _line({
  String itemName = 'Interior paint',
  String? costItemId,
  DateTime? updatedAt,
}) => UnfinishedCostLine(
  category: CostItemType.material,
  estimateId: 'estimate-1',
  costItemId: costItemId,
  itemName: itemName,
  quantity: 12,
  unit: Unit.liters,
  rate: 14.3,
  rateStatus: RateStatus.sampleRateUnverified,
  attachedBuyUnit: Unit.liters,
  wastePercent: 10,
  note: 'Two coats',
  updatedAt: updatedAt ?? _openedAt,
);

void main() {
  group('UnfinishedCostLineRepository', () {
    const key = 'unfinished_cost_line.account-1';
    late FakeStorageService storage;
    late FakeClockImpl clock;
    late FakeAuthRepository auth;
    late UnfinishedCostLineRepository repository;

    setUp(() {
      clock = FakeClockImpl(_openedAt);
      storage = FakeStorageService();
      auth = FakeAuthRepository(clock: clock)
        ..setCurrentCredentials(_credential('account-1'));
      Modular.init(
        EstimationModule(
          FakeAppBootstrapFactory.create(
            supabaseWrapper: FakeSupabaseWrapper(clock: clock),
          ),
        ),
      );
      addTearDown(Modular.destroy);
      Modular.replaceInstance<StorageService>(storage);
      Modular.replaceInstance<AuthRepository>(auth);
      Modular.replaceInstance<Clock>(clock);
      repository = Modular.get<UnfinishedCostLineRepository>();
    });

    test('returns nothing when no line was saved', () async {
      expect(await repository.read(), isNull);
    });

    test('returns every field of the saved line', () async {
      await repository.save(_line(costItemId: 'item-7'));

      final line = await repository.read();

      expect(line, _line(costItemId: 'item-7'));
      expect(
        line,
        _lineWith('isChangeToSavedLine', (l) => l.isChangeToSavedLine, isTrue),
      );
    });

    test('reads a line with only a category and an estimate', () async {
      await repository.save(
        UnfinishedCostLine(
          category: CostItemType.labor,
          estimateId: 'estimate-2',
          updatedAt: _openedAt,
        ),
      );

      final line = await repository.read();

      expect(
        line,
        _lineWith('category', (l) => l.category, CostItemType.labor),
      );
      expect(line, _lineWith('itemName', (l) => l.itemName, ''));
      expect(line, _lineWith('quantity', (l) => l.quantity, isNull));
      expect(line, _lineWith('unit', (l) => l.unit, isNull));
      expect(
        line,
        _lineWith('isChangeToSavedLine', (l) => l.isChangeToSavedLine, isFalse),
      );
    });

    test('a newer line replaces the older one', () async {
      await repository.save(_line(itemName: 'Primer'));
      await repository.save(_line(itemName: 'Interior paint'));

      expect(
        (await repository.read()),
        _lineWith('itemName', (l) => l.itemName, 'Interior paint'),
      );
    });

    test('saves in the order asked, without waiting between saves', () async {
      final saves = [
        repository.save(_line(itemName: 'P')),
        repository.save(_line(itemName: 'Pa')),
        repository.remove(),
        repository.save(_line(itemName: 'Pai')),
      ];
      await Future.wait(saves);

      expect(
        (await repository.read()),
        _lineWith('itemName', (l) => l.itemName, 'Pai'),
      );
    });

    test('a slow older save never lands after a newer one', () async {
      final slowWrite = storage.holdNextWrite();
      final older = repository.save(_line(itemName: 'Primer'));
      final newer = repository.save(_line(itemName: 'Interior paint'));
      await storage.heldWriteStarted;
      slowWrite.complete();
      await Future.wait([older, newer]);

      expect(
        (await repository.read()),
        _lineWith('itemName', (l) => l.itemName, 'Interior paint'),
      );
    });

    test('a read waits for a save still running', () async {
      final slowWrite = storage.holdNextWrite();
      unawaited(repository.save(_line()));
      await storage.heldWriteStarted;
      final read = repository.read();
      slowWrite.complete();

      expect(await read, _line());
    });

    test('remove leaves no line', () async {
      await repository.save(_line());

      await repository.remove();

      expect(await repository.read(), isNull);
      expect(storage.valueOf(key), isNull);
    });

    test('keeps a line changed less than 7 days ago', () async {
      await repository.save(_line());
      clock.set(_openedAt.add(const Duration(days: 7) - _oneSecond));

      expect(await repository.read(), _line());
    });

    test('removes a line changed 7 days ago', () async {
      await repository.save(_line());
      clock.set(_openedAt.add(const Duration(days: 7)));

      expect(await repository.read(), isNull);
      expect(storage.valueOf(key), isNull);
    });

    test('a save made while an old line is read is kept', () async {
      await repository.save(_line(itemName: 'Old'));
      clock.set(_openedAt.add(const Duration(days: 8)));
      final newer = _line(itemName: 'New', updatedAt: clock.now());

      final read = repository.read();
      final save = repository.save(newer);
      await Future.wait([read, save]);

      expect(await read, isNull);
      expect(await repository.read(), newer);
    });

    test('keeps a line apart for each account', () async {
      await repository.save(_line(itemName: 'Primer'));
      auth.setCurrentCredentials(_credential('account-2'));

      expect(await repository.read(), isNull);

      await repository.save(_line(itemName: 'Tile'));
      auth.setCurrentCredentials(_credential('account-1'));

      expect(
        (await repository.read()),
        _lineWith('itemName', (l) => l.itemName, 'Primer'),
      );
    });

    test('saves nothing with no signed-in account', () async {
      auth.reset();

      await repository.save(_line());

      expect(await repository.read(), isNull);
      auth.setCurrentCredentials(_credential('account-1'));
      expect(await repository.read(), isNull);
    });

    test('returns nothing when the line cannot be read', () async {
      await repository.save(_line());
      storage.shouldThrowOnRead = true;

      expect(await repository.read(), isNull);
    });

    test('keeps the previous line when a save fails', () async {
      await repository.save(_line(itemName: 'Primer'));
      storage.shouldThrowOnWrite = true;

      await repository.save(_line(itemName: 'Tile'));
      storage.shouldThrowOnWrite = false;

      expect(
        (await repository.read()),
        _lineWith('itemName', (l) => l.itemName, 'Primer'),
      );
    });

    test('keeps the line when removing it fails', () async {
      await repository.save(_line(itemName: 'Primer'));
      storage.shouldThrowOnRemove = true;

      await repository.remove();
      storage.shouldThrowOnRemove = false;

      expect(
        (await repository.read()),
        _lineWith('itemName', (l) => l.itemName, 'Primer'),
      );
    });

    for (final (name, stored) in [
      ('is not JSON', 'not json'),
      ('is not an object', '[1, 2]'),
      ('has an unknown category', _storedWith({'category': 'tools'})),
      ('has no estimate', _storedWith({'estimateId': null})),
      ('has no change time', _storedWith({'updatedAt': 'yesterday'})),
    ]) {
      test('returns nothing when the stored line $name', () async {
        await storage.saveData<String>(key, stored);

        expect(await repository.read(), isNull);
      });
    }

    group('logs', () {
      late FakeSentryWrapper sentry;

      setUp(() {
        sentry = FakeSentryWrapper();
        AppLogger.setSentryWrapper(sentry);
        addTearDown(() => AppLogger.setSentryWrapper(null));
      });

      test('no typed words when the stored line is damaged', () async {
        final whole = _storedWith({'note': 'call Jo 555-1234'});
        await storage.saveData<String>(
          key,
          whole.substring(0, whole.length - 1),
        );

        expect(await repository.read(), isNull);
        expect(sentry.breadcrumbs, hasLength(1));
        expect(sentry.breadcrumbs.single.data, {'error': 'FormatException'});
        expect(sentry.breadcrumbs.single.message, isNot(contains('call Jo')));
      });

      test('only the error type when a save fails', () async {
        storage.shouldThrowOnWrite = true;

        await repository.save(_line());

        expect(sentry.breadcrumbs.single.message, contains('Could not change'));
        expect(sentry.breadcrumbs.single.data, {'error': 'StateError'});
      });
    });

    test('reads an unknown unit as no unit', () async {
      await storage.saveData<String>(key, _storedWith({'unit': 'furlongs'}));

      final line = await repository.read();

      expect(line, _lineWith('unit', (l) => l.unit, isNull));
      expect(line, _lineWith('itemName', (l) => l.itemName, 'Interior paint'));
    });
  });
}

const _oneSecond = Duration(seconds: 1);

String _storedWith(Map<String, Object?> changes) =>
    jsonEncode({..._line().toJson(), ...changes});

Matcher _lineWith(
  String name,
  Object? Function(UnfinishedCostLine line) field,
  Object? value,
) => isA<UnfinishedCostLine>().having(field, name, value);
