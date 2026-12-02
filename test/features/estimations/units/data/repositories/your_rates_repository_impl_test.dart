import 'dart:async';

import 'package:construculator/features/estimation/data/data_source/interfaces/your_rate_refusal_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/interfaces/your_rates_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/local_your_rates_data_source.dart';
import 'package:construculator/features/estimation/data/repositories/your_rates_repository_impl.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/refused_your_rate_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/your_rates_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/models/your_rate_id.dart';
import 'package:construculator/libraries/powersync/models/your_rate_refusal_key.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../../utils/fake_your_rates_database.dart';

void main() {
  group('YourRatesRepositoryImpl', () {
    late YourRatesRepositoryImpl repository;
    late YourRatesRepositoryImpl impatientRepository;
    late FakeYourRatesDatabase database;

    const testCompanyId = 'company-1';
    const testUserId = 'user-1';

    Map<String, dynamic> row({
      required String id,
      String companyId = testCompanyId,
      String category = 'equipment',
      String itemName = 'Excavator',
      double rateAmount = 250.0,
      String rateCurrency = 'USD',
      String? unit = 'days',
      String? equipmentMethod = 'day',
      String? entryLabel,
      String savedAt = '2026-01-01T00:00:00.000Z',
      String? lastUsedAt,
    }) {
      return {
        'id': id,
        'company_id': companyId,
        'category': category,
        'item_name': itemName,
        'rate_amount': rateAmount,
        'rate_currency': rateCurrency,
        'unit': unit,
        'equipment_method': equipmentMethod,
        'entry_label': entryLabel,
        'saved_at': savedAt,
        'last_used_at': lastUsedAt,
        'created_at': savedAt,
        'updated_at': savedAt,
      };
    }

    YourRateEntry buildEntry({
      String id = '',
      String itemName = 'Excavator',
      CostItemType category = CostItemType.equipment,
      double amount = 250.0,
      String? entryLabel,
      EquipmentPricingMethod method = EquipmentPricingMethod.day,
      DateTime? savedAt,
      Unit? unit,
    }) {
      var entrySavedAt = DateTime.parse('2026-01-05T00:00:00.000Z');
      if (savedAt != null) {
        entrySavedAt = savedAt;
      }
      return YourRateEntry(
        id: id,
        companyId: testCompanyId,
        itemName: itemName,
        category: category,
        rate: Money(amount: amount),
        savedAt: entrySavedAt,
        equipmentMethod: category == CostItemType.equipment ? method : null,
        entryLabel: entryLabel,
        unit: unit,
      );
    }

    setUpAll(() {
      database = FakeYourRatesDatabase();
      final supabaseWrapper = FakeSupabaseWrapper(clock: FakeClockImpl())
        ..setCurrentUser(
          FakeUser(id: testUserId, createdAt: '2026-01-01T00:00:00.000Z'),
        );
      Modular.init(
        EstimationModule(
          FakeAppBootstrapFactory.create(supabaseWrapper: supabaseWrapper),
        ),
      );
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
      repository =
          Modular.get<YourRatesRepository>() as YourRatesRepositoryImpl;
    });

    tearDownAll(() {
      Modular.destroy();
    });

    setUp(() {
      database.reset();
      // ignore: no_direct_instantiation
      impatientRepository = YourRatesRepositoryImpl(
        dataSource: Modular.get<YourRatesDataSource>(),
        refusalDataSource: Modular.get<YourRateRefusalDataSource>(),
        authRepository: Modular.get<AuthRepository>(),
        saveTimeLimit: Duration.zero,
      );
    });

    void seed(List<Map<String, dynamic>> rows) {
      rows.forEach(database.seedRow);
    }

    group('search', () {
      test(
        'empty query returns all rows for category, most recent first',
        () async {
          seed([
            row(id: 'r1', savedAt: '2026-01-01T00:00:00.000Z'),
            row(id: 'r2', savedAt: '2026-01-03T00:00:00.000Z'),
            row(id: 'r3', savedAt: '2026-01-02T00:00:00.000Z'),
          ]);

          final result = await repository.search(
            '',
            category: CostItemType.equipment,
            companyId: testCompanyId,
          );

          expect(result.isRight(), true);
          final entries = result.getRightOrNull()!;
          expect(entries.map((e) => e.id).toList(), ['r2', 'r3', 'r1']);
        },
      );

      test(
        'empty query with no category returns rows across categories',
        () async {
          seed([
            row(
              id: 'r1',
              category: 'equipment',
              savedAt: '2026-01-01T00:00:00.000Z',
            ),
            row(
              id: 'r2',
              category: 'material',
              savedAt: '2026-01-02T00:00:00.000Z',
            ),
          ]);

          final result = await repository.search('', companyId: testCompanyId);

          expect(result.isRight(), true);
          expect(result.getRightOrNull()!.length, 2);
        },
      );

      test(
        'non-empty query filters by case-insensitive item name substring',
        () async {
          seed([
            row(id: 'r1', itemName: 'Excavator'),
            row(id: 'r2', itemName: 'Bulldozer'),
            row(id: 'r3', itemName: 'Mini excavator'),
          ]);

          final result = await repository.search(
            'exc',
            category: CostItemType.equipment,
            companyId: testCompanyId,
          );

          expect(result.isRight(), true);
          expect(result.getRightOrNull()!.map((e) => e.itemName).toSet(), {
            'Excavator',
            'Mini excavator',
          });
        },
      );

      test(
        'matches a row when any typed word is in its name, ignoring case',
        () async {
          seed([
            row(id: 'r1', itemName: 'Mini excavator - 1.5 ton'),
            row(id: 'r2', itemName: 'Bulldozer'),
          ]);

          final result = await repository.search(
            'MINI Excavator 1.5t',
            category: CostItemType.equipment,
            companyId: testCompanyId,
          );

          expect(result.getRightOrNull()!.map((e) => e.id).toList(), ['r1']);
        },
      );

      test('treats a query of only spaces like an empty query', () async {
        seed([row(id: 'r1'), row(id: 'r2', itemName: 'Bulldozer')]);

        final result = await repository.search(
          '   ',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );

        expect(result.getRightOrNull(), hasLength(2));
      });

      test('caps an empty query at the limit, newest first', () async {
        seed([
          row(id: 'r1', savedAt: '2026-01-01T00:00:00.000Z'),
          row(id: 'r2', savedAt: '2026-01-03T00:00:00.000Z'),
          row(id: 'r3', savedAt: '2026-01-02T00:00:00.000Z'),
        ]);

        final result = await repository.search(
          '',
          category: CostItemType.equipment,
          companyId: testCompanyId,
          limit: 2,
        );

        expect(result.getRightOrNull()!.map((e) => e.id).toList(), [
          'r2',
          'r3',
        ]);
      });

      test('orders rows with the same last use by their save date', () async {
        seed([
          row(
            id: 'saved-earlier',
            savedAt: '2026-01-01T00:00:00.000Z',
            lastUsedAt: '2026-01-09T00:00:00.000Z',
          ),
          row(
            id: 'saved-later',
            savedAt: '2026-01-02T00:00:00.000Z',
            lastUsedAt: '2026-01-09T00:00:00.000Z',
          ),
        ]);

        final result = await repository.search(
          '',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );

        expect(result.getRightOrNull()!.map((e) => e.id).toList(), [
          'saved-later',
          'saved-earlier',
        ]);
      });

      test('puts a rate used after a newer save above that save', () async {
        seed([
          row(id: 'saved-later', savedAt: '2026-01-05T00:00:00.000Z'),
          row(
            id: 'used-later',
            savedAt: '2026-01-01T00:00:00.000Z',
            lastUsedAt: '2026-01-06T00:00:00.000Z',
          ),
        ]);

        final result = await repository.search(
          '',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );

        expect(result.getRightOrNull()!.map((e) => e.id).toList(), [
          'used-later',
          'saved-later',
        ]);
      });

      test('sorts a never-used rate by its save date', () async {
        seed([
          row(
            id: 'used-earlier',
            savedAt: '2026-01-01T00:00:00.000Z',
            lastUsedAt: '2026-01-02T00:00:00.000Z',
          ),
          row(id: 'saved-later', savedAt: '2026-01-03T00:00:00.000Z'),
        ]);

        final result = await repository.search(
          '',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );

        expect(result.getRightOrNull()!.map((e) => e.id).toList(), [
          'saved-later',
          'used-earlier',
        ]);
      });

      test('applies the limit after ordering by last use', () async {
        seed([
          row(id: 'r1', savedAt: '2026-01-03T00:00:00.000Z'),
          row(id: 'r2', savedAt: '2026-01-02T00:00:00.000Z'),
          row(
            id: 'r3',
            savedAt: '2026-01-01T00:00:00.000Z',
            lastUsedAt: '2026-01-09T00:00:00.000Z',
          ),
        ]);

        final result = await repository.search(
          '',
          category: CostItemType.equipment,
          companyId: testCompanyId,
          limit: 1,
        );

        expect(result.getRightOrNull()!.map((e) => e.id).toList(), ['r3']);
      });

      test(
        'ignores the limit once a query is given, so every match is returned',
        () async {
          seed([
            row(id: 'r1', itemName: 'Excavator 1'),
            row(id: 'r2', itemName: 'Excavator 2'),
            row(id: 'r3', itemName: 'Bulldozer'),
          ]);

          final result = await repository.search(
            'excavator',
            category: CostItemType.equipment,
            limit: 1,
            companyId: testCompanyId,
          );

          expect(result.getRightOrNull(), hasLength(2));
        },
      );

      test("keeps a second company's rows out of the result", () async {
        seed([
          row(id: 'mine', companyId: testCompanyId, itemName: 'Excavator'),
          row(id: 'theirs', companyId: 'company-2', itemName: 'Excavator'),
        ]);

        final result = await repository.search(
          '',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );

        expect(result.isRight(), true);
        expect(result.getRightOrNull()!.map((e) => e.id).toList(), ['mine']);
      });

      test(
        'reports a read the phone cannot do as a database failure',
        () async {
          database.getAllError = StateError('database locked');

          final result = await repository.search(
            '',
            category: CostItemType.equipment,
            companyId: testCompanyId,
          );

          expect(result.isLeft(), true);
          expect(
            result.getLeftOrNull(),
            isA<EstimationFailure>().having(
              (f) => f.errorType,
              'errorType',
              EstimationErrorType.unexpectedDatabaseError,
            ),
          );
        },
      );
    });

    test('reports a stored row it cannot read as a parsing failure', () async {
      seed([
        row(id: 'broken').map(
          (key, value) => MapEntry(key, key == 'rate_amount' ? 'abc' : value),
        ),
      ]);

      final result = await repository.search(
        '',
        category: CostItemType.equipment,
        companyId: testCompanyId,
      );

      expect(
        result.getLeftOrNull(),
        isA<EstimationFailure>().having(
          (f) => f.errorType,
          'errorType',
          EstimationErrorType.parsingError,
        ),
      );
    });

    group('getByItemName', () {
      test(
        'returns the entry when exactly one row matches the grouping',
        () async {
          seed([row(id: 'r1', itemName: 'Excavator')]);

          final result = await repository.getByItemName(
            'Excavator',
            CostItemType.equipment,
            companyId: testCompanyId,
          );

          expect(result.isRight(), true);
          expect(result.getRightOrNull()!.id, 'r1');
        },
      );

      test(
        'matches the name without regard to capital letters or extra spaces',
        () async {
          seed([row(id: 'r1', itemName: 'Mini excavator')]);

          final result = await repository.getByItemName(
            '  MINI   Excavator ',
            CostItemType.equipment,
            companyId: testCompanyId,
          );

          expect(result.getRightOrNull()!.id, 'r1');
        },
      );

      test('companyId actually keeps a same-name row in a second company from '
          'being returned', () async {
        seed([
          row(id: 'theirs', companyId: 'company-2', itemName: 'Excavator'),
        ]);

        final result = await repository.getByItemName(
          'Excavator',
          CostItemType.equipment,
          companyId: testCompanyId,
        );

        expect(result.isRight(), true);
        expect(result.getRightOrNull(), isNull);
      });

      test('returns Right(null) when no row matches', () async {
        final result = await repository.getByItemName(
          'Excavator',
          CostItemType.equipment,
          companyId: testCompanyId,
        );

        expect(result.isRight(), true);
        expect(result.getRightOrNull(), isNull);
      });

      test(
        'returns Right(null) when multiple rows match the grouping',
        () async {
          seed([
            row(id: 'r1', itemName: 'Excavator', entryLabel: 'Supplier A'),
            row(id: 'r2', itemName: 'Excavator', entryLabel: 'Supplier B'),
          ]);

          final result = await repository.getByItemName(
            'Excavator',
            CostItemType.equipment,
            companyId: testCompanyId,
          );

          expect(result.isRight(), true);
          expect(result.getRightOrNull(), isNull);
        },
      );
    });

    group('getByItemNameAndLabel', () {
      Future<YourRateEntry?> lookup({
        String itemName = 'Excavator',
        EquipmentPricingMethod? method = EquipmentPricingMethod.day,
        String label = 'Supplier A',
        String companyId = testCompanyId,
      }) async {
        final result = await repository.getByItemNameAndLabel(
          itemName,
          CostItemType.equipment,
          method: method,
          label: label,
          companyId: companyId,
        );
        return result.getRightOrNull();
      }

      test('returns the row that has the label', () async {
        seed([
          row(id: 'a', entryLabel: 'Supplier A', rateAmount: 100),
          row(id: 'b', entryLabel: 'Supplier B', rateAmount: 200),
        ]);

        final found = await lookup(label: 'Supplier B');

        expect(found!.id, 'b');
        expect(found.rate.amount, 200);
      });

      test(
        'ignores capital letters and extra spaces in name and label',
        () async {
          seed([row(id: 'a', entryLabel: 'Supplier A')]);

          final found = await lookup(
            itemName: '  EXCAVATOR ',
            label: ' supplier   a',
          );

          expect(found!.id, 'a');
        },
      );

      test('returns null when no row has the label', () async {
        seed([row(id: 'a', entryLabel: 'Supplier A')]);

        expect(await lookup(label: 'Supplier Z'), isNull);
      });

      test('returns null for an unlabeled row', () async {
        seed([row(id: 'a')]);

        expect(await lookup(label: 'Supplier A'), isNull);
      });

      test(
        'does not match the same label under the other pricing method',
        () async {
          seed([
            row(id: 'a', entryLabel: 'Supplier A', equipmentMethod: 'job'),
          ]);

          expect(await lookup(method: EquipmentPricingMethod.day), isNull);
          expect((await lookup(method: EquipmentPricingMethod.job))!.id, 'a');
        },
      );

      test('does not match the same label on another name', () async {
        seed([row(id: 'a', itemName: 'Backhoe', entryLabel: 'Supplier A')]);

        expect(await lookup(), isNull);
      });

      test('does not match another company\'s row', () async {
        seed([row(id: 'a', companyId: 'company-2', entryLabel: 'Supplier A')]);

        expect(await lookup(), isNull);
      });

      test('agrees with save on which label is taken', () async {
        seed([row(id: 'a', entryLabel: 'Supplier A')]);

        final saved = await repository.save(
          buildEntry(entryLabel: 'supplier a'),
        );

        expect(
          saved.getLeftOrNull(),
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.duplicateLabel,
          ),
        );
        expect((await lookup(label: 'supplier a'))!.id, 'a');
      });

      test(
        'fails with permissionDenied and reads nothing for a blank company',
        () async {
          final result = await repository.getByItemNameAndLabel(
            'Excavator',
            CostItemType.equipment,
            method: EquipmentPricingMethod.day,
            label: 'Supplier A',
            companyId: ' ',
          );

          expect(
            result.getLeftOrNull(),
            isA<EstimationFailure>().having(
              (f) => f.errorType,
              'errorType',
              EstimationErrorType.permissionDenied,
            ),
          );
          expect(database.getAllCalls, isEmpty);
        },
      );
    });

    group('a blank company id', () {
      test('search returns a failure and reads nothing', () async {
        final result = await repository.search('', companyId: '  ');

        expect(
          result.getLeftOrNull(),
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.permissionDenied,
          ),
        );
        expect(database.getAllCalls, isEmpty);
      });

      test('getByItemName treats a whitespace-only id as blank', () async {
        final result = await repository.getByItemName(
          'Excavator',
          CostItemType.equipment,
          companyId: '  ',
        );

        expect(result.isLeft(), true);
        expect(database.getAllCalls, isEmpty);
      });

      test('save treats a whitespace-only id as blank', () async {
        final result = await repository.save(
          buildEntry().copyWith(companyId: '  '),
        );

        expect(result.isLeft(), true);
        expect(database.getAllCalls, isEmpty);
        expect(database.insertedRows, isEmpty);
      });

      test('getByItemName returns a failure and reads nothing', () async {
        final result = await repository.getByItemName(
          'Excavator',
          CostItemType.equipment,
          companyId: '',
        );

        expect(result.isLeft(), true);
        expect(database.getAllCalls, isEmpty);
      });

      test('save returns a failure and reads and writes nothing', () async {
        final result = await repository.save(
          buildEntry().copyWith(companyId: ''),
        );

        expect(result.isLeft(), true);
        expect(database.getAllCalls, isEmpty);
        expect(database.insertedRows, isEmpty);
        expect(database.updatedRowIds, isEmpty);
      });
    });

    group('a save made while the first sync is still running', () {
      setUp(() async {
        await (Modular.get<YourRatesDataSource>() as LocalYourRatesDataSource)
            .dispose();
        final gate = database.firstSyncGate = Completer<void>();
        addTearDown(() {
          if (!gate.isCompleted) gate.complete();
        });
      });

      test('waits for the sync, then saves on what the phone holds, inside '
          'the time limit', () {
        fakeAsync((async) {
          final gate = database.firstSyncGate!;
          var saved = false;
          late Either<Failure, void> result;
          repository.save(buildEntry()).then((r) {
            result = r;
            saved = true;
          });

          async.elapse(const Duration(milliseconds: 999));
          expect(saved, isFalse);
          expect(database.insertedRows, isEmpty);

          async.elapse(const Duration(milliseconds: 1));

          expect(result.isRight(), true);
          expect(database.insertedRows, hasLength(1));

          gate.complete();
          async.flushMicrotasks();
        });
      });

      test(
        'still checks the rows the phone holds for a name already saved',
        () {
          seed([row(id: 'r1')]);
          fakeAsync((async) {
            final gate = database.firstSyncGate!;
            late Either<Failure, void> result;
            repository.save(buildEntry()).then((r) => result = r);

            async.elapse(yourRatesSaveFirstSyncWait);

            expect(
              result.getLeftOrNull(),
              isA<EstimationFailure>().having(
                (f) => f.errorType,
                'errorType',
                EstimationErrorType.duplicateEntry,
              ),
            );
            expect(database.insertedRows, isEmpty);

            gate.complete();
            async.flushMicrotasks();
          });
        },
      );

      test('waits one second when it has more than two seconds left', () {
        fakeAsync((async) {
          final gate = database.firstSyncGate!;
          var saved = false;
          late Either<Failure, void> result;
          repository
              .save(buildEntry(), within: const Duration(seconds: 10))
              .then((r) {
                result = r;
                saved = true;
              });

          async.elapse(const Duration(milliseconds: 999));
          expect(saved, isFalse);

          async.elapse(const Duration(milliseconds: 1));

          expect(result.isRight(), true);

          gate.complete();
          async.flushMicrotasks();
        });
      });

      test('waits no longer than half of the time left to it', () {
        fakeAsync((async) {
          final gate = database.firstSyncGate!;
          var saved = false;
          late Either<Failure, void> result;
          repository
              .save(buildEntry(), within: const Duration(milliseconds: 600))
              .then((r) {
                result = r;
                saved = true;
              });

          async.elapse(const Duration(milliseconds: 299));
          expect(saved, isFalse);

          async.elapse(const Duration(milliseconds: 1));

          expect(result.isRight(), true);
          expect(database.insertedRows, hasLength(1));

          gate.complete();
          async.flushMicrotasks();
        });
      });

      test('is saved at once when the sync finishes first', () async {
        final saving = repository.save(buildEntry());
        await database.firstSyncRequested;
        database.firstSyncGate!.complete();

        final result = await saving;

        expect(result.isRight(), true);
        expect(database.insertedRows, hasLength(1));
      });
    });

    group('a save that runs past its time limit', () {
      test('reports a timeout', () async {
        database.insertGate = Completer<void>();

        final result = await impatientRepository.save(buildEntry());

        expect(
          result.getLeftOrNull(),
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.timeoutError,
          ),
        );
        final deleted = database.nextRowDeleted;
        database.insertGate!.complete();
        await deleted;
      });

      test('is deleted again when the phone finishes it later', () async {
        final gate = database.insertGate = Completer<void>();
        await impatientRepository.save(buildEntry(itemName: 'Skid steer'));
        final deleted = database.nextRowDeleted;

        gate.complete();
        await deleted;

        final result = await repository.search(
          'skid',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );
        expect(result.getRightOrNull(), isEmpty);
      });

      test('gives a replaced row its old price back when the phone finishes '
          'the replace later', () async {
        seed([row(id: 'r1', rateAmount: 400.0)]);
        final gate = database.updateGate = Completer<void>();
        final result = await impatientRepository.save(
          buildEntry(amount: 450.0),
          replacesRateId: 'r1',
        );

        gate.complete();
        await impatientRepository.save(
          buildEntry(itemName: 'Dozer'),
          within: const Duration(seconds: 30),
        );

        final found = await repository.search(
          'excavator',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );
        expect(result.isLeft(), isTrue);
        expect(found.getRightOrNull()!.single.rate.amount, 400.0);
      });

      test('gives a labeled legacy row its old price back and keeps its label '
          'when the phone finishes the replace later', () async {
        seed([row(id: 'r1', rateAmount: 400.0, entryLabel: 'Supplier A')]);
        final gate = database.updateGate = Completer<void>();
        await impatientRepository.save(
          buildEntry(amount: 450.0),
          replacesRateId: 'r1',
        );

        gate.complete();
        await impatientRepository.save(
          buildEntry(itemName: 'Dozer'),
          within: const Duration(seconds: 30),
        );

        final found = await repository.search(
          'excavator',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );
        final restored = found.getRightOrNull()!.single;
        expect(restored.rate.amount, 400.0);
        expect(restored.entryLabel, 'Supplier A');
      });

      test('leaves the rows saved before it alone', () async {
        seed([row(id: 'kept', itemName: 'Dozer')]);
        final gate = database.insertGate = Completer<void>();
        await impatientRepository.save(buildEntry(itemName: 'Skid steer'));
        final deleted = database.nextRowDeleted;

        gate.complete();
        await deleted;

        expect(database.deletedRowIds, isNot(contains('kept')));
        final result = await repository.search(
          'dozer',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );
        expect(result.getRightOrNull()!.map((e) => e.id), ['kept']);
      });

      test('a late save that fails deletes nothing', () async {
        seed([row(id: 'existing', itemName: 'Skid steer')]);
        final gate = database.getAllGate = Completer<void>();
        await impatientRepository.save(buildEntry(itemName: 'Skid steer'));

        gate.complete();
        await impatientRepository.save(
          buildEntry(itemName: 'Dozer'),
          within: const Duration(seconds: 30),
        );

        expect(database.deletedRowIds, isEmpty);
        final result = await repository.search(
          'skid',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );
        expect(result.getRightOrNull()!.map((e) => e.id), ['existing']);
      });

      test('a save made while the late one is pending waits for its undo, '
          'then saves once', () async {
        final gate = database.insertGate = Completer<void>();
        await impatientRepository.save(buildEntry(itemName: 'Skid steer'));
        final retry = await impatientRepository.save(
          buildEntry(itemName: 'Skid steer'),
        );
        expect(retry.isLeft(), isTrue);

        gate.complete();
        final third = await impatientRepository.save(
          buildEntry(itemName: 'Skid steer'),
          within: const Duration(seconds: 30),
        );

        expect(third.isRight(), isTrue);
        final result = await repository.search(
          'skid',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );
        expect(result.getRightOrNull(), hasLength(1));
      });
      test('a save made while a late save is being undone waits for the undo '
          'before it writes', () async {
        final insertGate = database.insertGate = Completer<void>();
        final deleteGate = database.deleteGate = Completer<void>();
        await impatientRepository.save(buildEntry(itemName: 'Skid steer'));
        insertGate.complete();

        final whileUndoing = await impatientRepository.save(
          buildEntry(itemName: 'Skid steer', entryLabel: 'Supplier A'),
        );
        deleteGate.complete();
        final afterUndo = await impatientRepository.save(
          buildEntry(itemName: 'Skid steer', entryLabel: 'Supplier B'),
          within: const Duration(seconds: 30),
        );

        expect(
          whileUndoing.getLeftOrNull(),
          const EstimationFailure(errorType: EstimationErrorType.timeoutError),
        );
        expect(afterUndo.isRight(), isTrue);
      });

      test('a failing undo leaves the row and does not crash', () async {
        final gate = database.insertGate = Completer<void>();
        await impatientRepository.save(buildEntry(itemName: 'Skid steer'));
        database.failRowDeletes = true;

        gate.complete();
        await impatientRepository.save(
          buildEntry(itemName: 'Dozer'),
          within: const Duration(seconds: 30),
        );

        final result = await repository.search(
          'skid',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );
        expect(result.getRightOrNull(), hasLength(1));
      });

      test('its undo leaves a row that another phone saved under the same id, '
          'and the row of this phone is not deleted by id', () async {
        final skidSteerId = YourRateId.of(
          companyId: testCompanyId,
          category: 'equipment',
          itemName: 'Skid steer',
          equipmentMethod: 'day',
        );
        final gate = database.insertGate = Completer<void>();
        await impatientRepository.save(buildEntry(itemName: 'Skid steer'));
        database.afterInsert = () => database.replaceRow(
          row(
            id: skidSteerId,
            itemName: 'Skid steer',
            rateAmount: 999.0,
            savedAt: '2026-03-03T00:00:00.000Z',
          ),
        );

        gate.complete();
        await impatientRepository.save(
          buildEntry(itemName: 'Dozer'),
          within: const Duration(seconds: 30),
        );

        final found = await repository.search(
          'skid',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );
        expect(database.deletedRowIds, isEmpty);
        expect(found.getRightOrNull()!.single.rate.amount, 999.0);
      });

      // The written row has price 250, no unit, saved 2026-01-05 and no label.
      final otherPhoneVersions = {
        'price': row(id: 'x', rateAmount: 999.0, unit: null),
        'unit': row(id: 'x', rateAmount: 250.0, unit: 'meters'),
        'saved time': row(
          id: 'x',
          rateAmount: 250.0,
          unit: null,
          savedAt: '2026-03-03T00:00:00.000Z',
        ),
        'label': row(
          id: 'x',
          rateAmount: 250.0,
          unit: null,
          savedAt: '2026-01-05T00:00:00.000Z',
          entryLabel: 'With operator',
        ),
      };
      for (final version in otherPhoneVersions.entries) {
        test('its undo leaves a row that differs from what it wrote only by '
            'the ${version.key}', () async {
          final entryLabel = version.key == 'label' ? 'with   OPERATOR' : null;
          final skidSteerId = YourRateId.of(
            companyId: testCompanyId,
            category: 'equipment',
            itemName: 'Skid steer',
            equipmentMethod: 'day',
            entryLabel: entryLabel,
          );
          final gate = database.insertGate = Completer<void>();
          await impatientRepository.save(
            buildEntry(itemName: 'Skid steer', entryLabel: entryLabel),
          );
          database.afterInsert = () => database.replaceRow({
            ...version.value,
            'id': skidSteerId,
            'item_name': 'Skid steer',
          });

          gate.complete();
          await impatientRepository.save(
            buildEntry(itemName: 'Dozer'),
            within: const Duration(seconds: 30),
          );

          expect(database.deletedRowIds, isEmpty);
        });
      }

      test('a save inside the limit is kept', () async {
        final result = await repository.save(
          buildEntry(itemName: 'Skid steer'),
        );

        expect(result.isRight(), isTrue);
        expect(database.deletedRowIds, isEmpty);
      });

      test('a longer within is honoured', () async {
        final gate = database.insertGate = Completer<void>();
        final patient = impatientRepository.save(
          buildEntry(itemName: 'Skid steer'),
          within: const Duration(seconds: 30),
        );
        await impatientRepository.save(buildEntry(itemName: 'Dozer'));
        gate.complete();

        expect((await patient).isRight(), isTrue);
      });
    });

    group('save', () {
      test(
        'a saved rate is found by the next search, with no signal',
        () async {
          await repository.save(buildEntry(itemName: 'Skid steer'));

          final result = await repository.search(
            'skid',
            category: CostItemType.equipment,
            companyId: testCompanyId,
          );

          expect(result.getRightOrNull()!.map((e) => e.itemName), [
            'Skid steer',
          ]);
        },
      );

      test('inserts a new row when the grouping is empty', () async {
        final entry = buildEntry();

        final result = await repository.save(entry);

        expect(result.isRight(), true);
        expect(database.insertedRows, hasLength(1));
        expect(database.updatedRowIds, isEmpty);
      });

      test('rejects an unlabeled save when the grouping has an unlabeled row, '
          'leaving the saved price alone', () async {
        seed([row(id: 'existing', rateAmount: 100.0)]);

        final result = await repository.save(buildEntry(amount: 300.0));

        expect(result.isLeft(), true);
        expect(
          result.getLeftOrNull(),
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.duplicateEntry,
          ),
        );
        expect(database.insertedRows, isEmpty);
        expect(database.updatedRowIds, isEmpty);
      });

      test(
        'rejects a labeled save whose label the grouping already has, leaving '
        'the saved price alone',
        () async {
          seed([
            row(id: 'other-label', entryLabel: 'Supplier A', rateAmount: 100.0),
            row(id: 'same-label', entryLabel: 'Supplier B', rateAmount: 200.0),
          ]);

          final result = await repository.save(
            buildEntry(entryLabel: 'Supplier B', amount: 999.0),
          );

          expect(result.isLeft(), true);
          expect(
            result.getLeftOrNull(),
            isA<EstimationFailure>().having(
              (f) => f.errorType,
              'errorType',
              EstimationErrorType.duplicateLabel,
            ),
          );
          expect(database.insertedRows, isEmpty);
          expect(database.updatedRowIds, isEmpty);
        },
      );

      test(
        'treats a label that differs only by capital letters or extra spaces '
        'as the same label',
        () async {
          seed([
            row(id: 'existing', entryLabel: 'Supplier A', rateAmount: 100),
          ]);

          final result = await repository.save(
            buildEntry(entryLabel: '  supplier   a ', amount: 150),
          );

          expect(result.isLeft(), true);
          expect(
            result.getLeftOrNull(),
            isA<EstimationFailure>().having(
              (f) => f.errorType,
              'errorType',
              EstimationErrorType.duplicateLabel,
            ),
          );
          expect(database.insertedRows, isEmpty);
          expect(database.updatedRowIds, isEmpty);
        },
      );

      test('saves a label that another pricing method of the same name already '
          'has', () async {
        seed([row(id: 'day-row', entryLabel: 'Supplier A', rateAmount: 145)]);

        final result = await repository.save(
          buildEntry(
            entryLabel: 'Supplier A',
            amount: 520,
            method: EquipmentPricingMethod.job,
          ),
        );

        expect(result.isRight(), true);
        expect(database.insertedRows, hasLength(1));
        expect(database.updatedRowIds, isEmpty);
      });

      test(
        'inserts a new distinct row when a labeled entry has no matching label',
        () async {
          seed([row(id: 'existing', entryLabel: 'Supplier A')]);
          final entry = buildEntry(entryLabel: 'Supplier B');

          final result = await repository.save(entry);

          expect(result.isRight(), true);
          expect(database.insertedRows, hasLength(1));
          expect(database.updatedRowIds, isEmpty);
        },
      );

      test(
        'rejects an unlabeled save when the grouping has one labeled row',
        () async {
          seed([row(id: 'existing', entryLabel: 'Supplier A')]);
          final entry = buildEntry();

          final result = await repository.save(entry);

          expect(result.isLeft(), true);
          expect(
            result.getLeftOrNull(),
            isA<EstimationFailure>().having(
              (f) => f.errorType,
              'errorType',
              EstimationErrorType.duplicateEntry,
            ),
          );
          expect(database.insertedRows, isEmpty);
          expect(database.updatedRowIds, isEmpty);
        },
      );

      test(
        'rejects an unlabeled save when the grouping has multiple labeled rows',
        () async {
          seed([
            row(id: 'r1', entryLabel: 'Supplier A'),
            row(id: 'r2', entryLabel: 'Supplier B'),
          ]);
          final entry = buildEntry();

          final result = await repository.save(entry);

          expect(result.isLeft(), true);
          expect(
            result.getLeftOrNull(),
            isA<EstimationFailure>().having(
              (f) => f.errorType,
              'errorType',
              EstimationErrorType.duplicateEntry,
            ),
          );
        },
      );

      test('rejects an empty-string label the same as null when the grouping '
          'has a labeled row', () async {
        seed([row(id: 'existing', entryLabel: 'Supplier A')]);
        final entry = buildEntry(entryLabel: '');

        final result = await repository.save(entry);

        expect(result.isLeft(), true);
        expect(
          result.getLeftOrNull(),
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.duplicateEntry,
          ),
        );
        expect(database.insertedRows, isEmpty);
      });

      test('treats a whitespace-only label as no label and rejects it when the '
          'grouping has an unlabeled row', () async {
        seed([row(id: 'existing', entryLabel: null, rateAmount: 100.0)]);

        final result = await repository.save(
          buildEntry(entryLabel: '   ', amount: 999.0),
        );

        expect(result.isLeft(), true);
        expect(
          result.getLeftOrNull(),
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.duplicateEntry,
          ),
        );
        expect(database.insertedRows, isEmpty);
        expect(database.updatedRowIds, isEmpty);
      });

      test(
        'saves a Job price next to a Day price of the same name, leaving the '
        'Day row alone',
        () async {
          seed([
            row(id: 'day-row', itemName: 'Mini excavator', rateAmount: 145),
          ]);
          final entry = buildEntry(
            itemName: 'Mini excavator',
            amount: 520,
            method: EquipmentPricingMethod.job,
          );

          final result = await repository.save(entry);

          expect(result.isRight(), true);
          expect(database.insertedRows, hasLength(1));
          expect(database.updatedRowIds, isEmpty);
        },
      );

      test(
        'saves a Day price next to a Job price of the same name, leaving the '
        'Job row alone',
        () async {
          seed([
            row(
              id: 'job-row',
              itemName: 'Mini excavator',
              rateAmount: 520,
              equipmentMethod: 'job',
            ),
          ]);

          final result = await repository.save(
            buildEntry(itemName: 'Mini excavator', amount: 145),
          );

          expect(result.isRight(), true);
          expect(database.insertedRows, hasLength(1));
          expect(database.updatedRowIds, isEmpty);
        },
      );

      test('rejects an unlabeled save when the name differs only by capital '
          'letters or extra spaces from a saved unlabeled row', () async {
        seed([
          row(id: 'existing', itemName: 'Mini excavator', rateAmount: 145),
        ]);

        final result = await repository.save(
          buildEntry(itemName: '  mini   EXCAVATOR ', amount: 160),
        );

        expect(result.isLeft(), true);
        expect(
          result.getLeftOrNull(),
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.duplicateEntry,
          ),
        );
        expect(database.insertedRows, isEmpty);
        expect(database.updatedRowIds, isEmpty);
      });

      test('rejects a second unlabeled save after a labeled save added a row, '
          'leaving the unlabeled price alone', () async {
        seed([
          row(id: 'unlabeled', rateAmount: 145),
          row(id: 'labeled', entryLabel: 'Supplier A', rateAmount: 160),
        ]);

        final result = await repository.save(buildEntry(amount: 170));

        expect(result.isLeft(), true);
        expect(
          result.getLeftOrNull(),
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.duplicateEntry,
          ),
        );
        expect(database.insertedRows, isEmpty);
        expect(database.updatedRowIds, isEmpty);
      });

      test(
        'scopes the collision check to category, name and pricing method',
        () async {
          seed([
            row(id: 'other-category', category: 'material', entryLabel: null),
            row(id: 'other-item', itemName: 'Bulldozer', entryLabel: null),
            row(id: 'other-method', equipmentMethod: 'job', entryLabel: null),
          ]);
          final entry = buildEntry();

          final result = await repository.save(entry);

          expect(result.isRight(), true);
          expect(database.insertedRows, hasLength(1));
        },
      );

      test('an unlabeled row in a second company does not collide with this '
          "entry's own save, so it inserts rather than overwriting", () async {
        seed([
          row(
            id: 'theirs',
            companyId: 'company-2',
            entryLabel: null,
            rateAmount: 100.0,
          ),
        ]);
        final entry = buildEntry(amount: 300.0);

        final result = await repository.save(entry);

        expect(result.isRight(), true);
        expect(database.insertedRows, hasLength(1));
        expect(database.updatedRowIds, isEmpty);
      });

      Future<List<YourRateEntry>> savedRates() async =>
          (await repository.search(
            '',
            category: CostItemType.equipment,
            companyId: testCompanyId,
          )).getRightOrNull()!;

      test('replaces the saved price for the same name and method without '
          'adding a row', () async {
        seed([row(id: 'existing', rateAmount: 100.0)]);

        final result = await repository.save(
          buildEntry(amount: 300.0),
          replacesRateId: 'existing',
        );

        expect(result.isRight(), true);
        expect(database.insertedRows, isEmpty);
        expect(database.updatedRowIds, ['existing']);
        final saved = await savedRates();
        expect(saved.map((entry) => entry.id), ['existing']);
        expect(saved.single.rate.amount, 300.0);
      });

      test('stamps the replaced row with the new saved time', () async {
        seed([row(id: 'existing', savedAt: '2026-01-01T00:00:00.000Z')]);

        await repository.save(
          buildEntry(savedAt: DateTime.parse('2026-03-09T10:00:00.000Z')),
          replacesRateId: 'existing',
        );

        expect(
          (await savedRates()).single.savedAt,
          DateTime.utc(2026, 3, 9, 10),
        );
      });

      test('keeps the method and the label of the replaced row', () async {
        seed([
          row(id: 'existing', entryLabel: 'Supplier A', equipmentMethod: 'job'),
        ]);

        await repository.save(
          buildEntry(
            amount: 700.0,
            method: EquipmentPricingMethod.job,
            entryLabel: 'Another label',
          ),
          replacesRateId: 'existing',
        );

        final replaced = (await savedRates()).single;
        expect(replaced.equipmentMethod, EquipmentPricingMethod.job);
        expect(replaced.entryLabel, 'Supplier A');
        expect(replaced.rate.amount, 700.0);
      });

      test('keeps when the replaced rate was last used', () async {
        seed([row(id: 'existing', lastUsedAt: '2026-02-02T00:00:00.000Z')]);

        await repository.save(
          buildEntry(amount: 300.0),
          replacesRateId: 'existing',
        );

        expect(
          (await savedRates()).single.lastUsedAt,
          DateTime.utc(2026, 2, 2),
        );
      });

      test(
        'leaves last_used_at out of the saved body, so a new save records no use',
        () async {
          await repository.save(buildEntry(amount: 300.0));

          final body = database.insertedRows.single;
          expect(body.containsKey('last_used_at'), isFalse);
          expect(body['rate_amount'], 300.0);
        },
      );

      test(
        'replaces the unlabeled row when the grouping also has labeled rows, '
        'leaving the labeled ones alone',
        () async {
          seed([
            row(id: 'unlabeled', rateAmount: 145),
            row(id: 'labeled', entryLabel: 'Supplier A', rateAmount: 160),
          ]);

          await repository.save(
            buildEntry(amount: 170),
            replacesRateId: 'unlabeled',
          );

          expect(database.updatedRowIds, ['unlabeled']);
          expect(database.insertedRows, isEmpty);
          expect(
            {for (final e in await savedRates()) e.id: e.rate.amount},
            {'unlabeled': 170.0, 'labeled': 160.0},
          );
        },
      );

      test('replaces the row it is asked to replace, not the newest one, when '
          'every row has a label', () async {
        seed([
          row(
            id: 'older',
            entryLabel: 'Supplier A',
            savedAt: '2026-01-01T00:00:00.000Z',
          ),
          row(
            id: 'newer',
            entryLabel: 'Supplier B',
            savedAt: '2026-02-01T00:00:00.000Z',
          ),
        ]);

        await repository.save(
          buildEntry(amount: 999.0),
          replacesRateId: 'older',
        );

        expect(database.updatedRowIds, ['older']);
        expect(database.insertedRows, isEmpty);
      });
      test('clears the stored unit when the saved entry has none', () async {
        seed([row(id: 'existing', unit: 'days')]);

        await repository.save(
          buildEntry(amount: 999.0),
          replacesRateId: 'existing',
        );

        expect(database.updatedRowIds, ['existing']);
        final found = await repository.search(
          'excavator',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );
        expect(found.getRightOrNull()!.single.unit, isNull);
      });

      test('saves a new row with a blank label as no label', () async {
        await repository.save(buildEntry(entryLabel: '   '));

        expect(database.insertedRows.single['entry_label'], isNull);
      });

      test(
        'takes the unit of the saved entry when it replaces a row',
        () async {
          seed([
            row(
              id: 'existing',
              category: 'material',
              itemName: 'Gravel',
              equipmentMethod: null,
              unit: 'meters',
            ),
          ]);

          await repository.save(
            buildEntry(
              itemName: 'Gravel',
              category: CostItemType.material,
              unit: Unit.pieces,
            ),
            replacesRateId: 'existing',
          );

          final replaced = (await repository.search(
            '',
            category: CostItemType.material,
            companyId: testCompanyId,
          )).getRightOrNull()!.single;
          expect(replaced.unit, Unit.pieces);
        },
      );

      test('replaces a row whose name differs only by capital letters or '
          'extra spaces', () async {
        seed([
          row(id: 'existing', itemName: 'Mini excavator', rateAmount: 145),
        ]);

        await repository.save(
          buildEntry(itemName: '  mini   EXCAVATOR ', amount: 160),
          replacesRateId: 'existing',
        );

        expect(database.updatedRowIds, ['existing']);
        expect(database.insertedRows, isEmpty);
        expect((await savedRates()).single.rate.amount, 160.0);
      });

      test('saving a Day price and a Job price of one name gives two rows, and '
          'saving each again replaces only its own', () async {
        await repository.save(
          buildEntry(itemName: 'Mini excavator', amount: 145),
        );
        await repository.save(
          buildEntry(
            itemName: 'Mini excavator',
            amount: 520,
            method: EquipmentPricingMethod.job,
          ),
        );
        final dayRowId = (await savedRates())
            .singleWhere((e) => e.equipmentMethod == EquipmentPricingMethod.day)
            .id;
        await repository.save(
          buildEntry(itemName: 'Mini excavator', amount: 150),
          replacesRateId: dayRowId,
        );

        final byMethod = {
          for (final e in await savedRates()) e.equipmentMethod: e.rate.amount,
        };
        expect(byMethod, {
          EquipmentPricingMethod.day: 150.0,
          EquipmentPricingMethod.job: 520.0,
        });
      });

      test('saves the name trimmed', () async {
        final result = await repository.save(
          buildEntry(itemName: '  Backhoe  '),
        );

        expect(result.isRight(), true);
        expect(database.insertedRows.single['item_name'], 'Backhoe');
      });

      test(
        'replaces nothing of another category, item or pricing method',
        () async {
          seed([
            row(id: 'other-category', category: 'material', entryLabel: null),
            row(id: 'other-item', itemName: 'Bulldozer', entryLabel: null),
            row(id: 'other-method', equipmentMethod: 'job', entryLabel: null),
          ]);
          final entry = buildEntry();

          final result = await repository.save(entry);

          expect(result.isRight(), true);
          expect(database.insertedRows, hasLength(1));
        },
      );

      test("a row in a second company is not replaced by this company's "
          'save', () async {
        seed([
          row(
            id: 'theirs',
            companyId: 'company-2',
            entryLabel: null,
            rateAmount: 100.0,
          ),
        ]);
        final entry = buildEntry(amount: 300.0);

        final result = await repository.save(entry);

        expect(result.isRight(), true);
        expect(database.insertedRows, hasLength(1));
        expect(database.updatedRowIds, isEmpty);
      });

      test(
        'reports a write the phone cannot do as a database failure',
        () async {
          database.executeError = StateError('disk full');

          final result = await repository.save(buildEntry());

          expect(result.isLeft(), true);
          expect(
            result.getLeftOrNull(),
            isA<EstimationFailure>().having(
              (f) => f.errorType,
              'errorType',
              EstimationErrorType.unexpectedDatabaseError,
            ),
          );
        },
      );

      test('a failed replace reports a database failure and keeps the saved '
          'price', () async {
        seed([row(id: 'existing', rateAmount: 100.0)]);
        database.executeError = StateError('disk full');

        final result = await repository.save(
          buildEntry(amount: 300.0),
          replacesRateId: 'existing',
        );
        database.executeError = null;

        expect(
          result.getLeftOrNull(),
          const EstimationFailure(
            errorType: EstimationErrorType.unexpectedDatabaseError,
          ),
        );
        expect((await savedRates()).single.rate.amount, 100.0);
      });
      test('a replace of an id no saved row has returns a not-found failure '
          'and writes nothing', () async {
        seed([row(id: 'existing', rateAmount: 100.0)]);

        final result = await repository.save(
          buildEntry(amount: 300.0),
          replacesRateId: 'gone',
        );

        expect(
          result.getLeftOrNull(),
          const EstimationFailure(errorType: EstimationErrorType.notFoundError),
        );
        expect(database.updatedRowIds, isEmpty);
        expect(database.insertedRows, isEmpty);
        expect((await savedRates()).single.rate.amount, 100.0);
      });

      test('a save without a row to replace never changes a saved price, '
          'whatever its price', () async {
        seed([row(id: 'existing', rateAmount: 100.0)]);

        final result = await repository.save(buildEntry(amount: 100.0));

        expect(
          result.getLeftOrNull(),
          const EstimationFailure(
            errorType: EstimationErrorType.duplicateEntry,
          ),
        );
        expect(database.updatedRowIds, isEmpty);
      });
    });

    group('recordRateUse', () {
      test('puts the used rate above a newer save', () async {
        seed([
          row(id: 'older', savedAt: '2026-01-01T00:00:00.000Z'),
          row(id: 'newer', savedAt: '2026-01-10T00:00:00.000Z'),
        ]);

        final recorded = await repository.recordRateUse('older');
        final result = await repository.search(
          '',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );

        expect(recorded.isRight(), true);
        expect(result.getRightOrNull()!.map((e) => e.id).toList(), [
          'older',
          'newer',
        ]);
      });

      test('keeps the saved price and label of the used rate', () async {
        seed([row(id: 'used', rateAmount: 250.0, entryLabel: 'Supplier A')]);

        await repository.recordRateUse('used');
        final result = await repository.search(
          '',
          category: CostItemType.equipment,
          companyId: testCompanyId,
        );

        final entry = result.getRightOrNull()!.single;
        expect(entry.rate.amount, 250.0);
        expect(entry.entryLabel, 'Supplier A');
      });

      test(
        'reports a write the phone cannot do as a database failure',
        () async {
          seed([row(id: 'used')]);
          database.executeError = StateError('disk full');

          final result = await repository.recordRateUse('used');

          expect(
            result.getLeftOrNull(),
            isA<EstimationFailure>().having(
              (f) => f.errorType,
              'errorType',
              EstimationErrorType.unexpectedDatabaseError,
            ),
          );
        },
      );
    });

    group('after the server refused a default', () {
      final excavatorKey = YourRateRefusalKey.of(
        userId: testUserId,
        companyId: testCompanyId,
        category: 'equipment',
        itemName: 'Excavator',
        equipmentMethod: 'day',
      );

      void refuse({
        double refused = 450.0,
        double? accepted = 400.0,
        String refusedRowId = 'r1',
        String companyId = testCompanyId,
        String userId = testUserId,
        String? shownAt,
      }) {
        database.seedRefusal({
          'id': YourRateRefusalKey.of(
            userId: userId,
            companyId: companyId,
            category: 'equipment',
            itemName: 'Excavator',
            equipmentMethod: 'day',
          ),
          'user_id': userId,
          'company_id': companyId,
          'category': 'equipment',
          'refused_row_id': refusedRowId,
          'item_name': 'Excavator',
          'equipment_method': 'day',
          'refused_amount': refused,
          'accepted_amount': accepted,
          'shown_at': shownAt,
        });
      }

      Future<List<YourRateEntry>> lookUp({int? limit}) async =>
          (await repository.search(
            '',
            category: CostItemType.equipment,
            companyId: testCompanyId,
            limit: limit,
          )).getRightOrNull()!;

      test('the lookup shows the last accepted price', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse();

        final entries = await lookUp();

        expect(entries.single.rate.amount, 400.0);
      });

      test('another user\'s refusal does not change the lookup', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse(userId: 'user-2');

        final entries = await lookUp();

        expect(entries.single.rate.amount, 450.0);
      });

      test('a saved item lookup shows the last accepted price', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse();

        final result = await repository.getByItemName(
          'Excavator',
          CostItemType.equipment,
          companyId: testCompanyId,
        );

        expect(result.getRightOrNull()!.rate.amount, 400.0);
      });

      test('the lookup leaves out an item the server never accepted', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse(accepted: null);

        expect(await lookUp(), isEmpty);
      });

      test(
        'the lookup shows the phone price once sync has put the server price back',
        () async {
          seed([row(id: 'r1', rateAmount: 400.0)]);
          refuse();

          final entries = await lookUp();

          expect(entries.single.rate.amount, 400.0);
        },
      );

      test(
        'the lookup shows a price changed on another phone after the refusal',
        () async {
          seed([row(id: 'r1', rateAmount: 520.0)]);
          refuse();

          final entries = await lookUp();

          expect(entries.single.rate.amount, 520.0);
        },
      );

      test('another item keeps its own price', () async {
        seed([
          row(id: 'r1', rateAmount: 450.0),
          row(id: 'r2', itemName: 'Dozer', rateAmount: 900.0),
        ]);
        refuse();

        final entries = await lookUp();

        expect(
          {for (final entry in entries) entry.itemName: entry.rate.amount},
          {'Excavator': 400.0, 'Dozer': 900.0},
        );
      });

      test('a limit counts only the items still shown', () async {
        seed([
          row(id: 'r1', rateAmount: 450.0, savedAt: '2026-01-03T00:00:00.000Z'),
          row(id: 'r2', itemName: 'Dozer', savedAt: '2026-01-02T00:00:00.000Z'),
        ]);
        refuse(accepted: null);

        final entries = await lookUp(limit: 1);

        expect(entries.map((entry) => entry.itemName), ['Dozer']);
      });

      test('a save the repository rejects keeps the refusal', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse();

        final result = await repository.save(
          buildEntry(amount: 500.0).copyWith(companyId: ''),
        );

        expect(result.isLeft(), isTrue);
        expect(database.refusalRow(excavatorKey), isNotNull);
        final entries = await lookUp();
        expect(entries.single.rate.amount, 400.0);
      });

      test(
        'a row the server accepted is not hidden by a refusal of another row',
        () async {
          seed([
            row(id: 'r1', rateAmount: 450.0),
            row(id: 'r2', rateAmount: 450.0, entryLabel: 'Weekend'),
          ]);
          refuse(accepted: 400.0);

          final entries = await lookUp();

          expect(
            {for (final entry in entries) entry.id: entry.rate.amount},
            {'r1': 400.0, 'r2': 450.0},
          );
        },
      );

      test(
        'a refusal after sync removed the refused row hides nothing',
        () async {
          seed([row(id: 'r9', rateAmount: 450.0)]);
          refuse(refusedRowId: 'r1');

          final entries = await lookUp();

          expect(entries.single.rate.amount, 450.0);
        },
      );

      test(
        'another company\'s refusal does not change this company\'s rows',
        () async {
          seed([row(id: 'r1', rateAmount: 450.0)]);
          refuse(
            companyId: 'company-2',
            refusedRowId: 'r-other',
            accepted: null,
          );

          final entries = await lookUp();

          expect(entries.single.rate.amount, 450.0);
        },
      );

      test('a save over a row the server never accepted inserts a fresh row '
          'and deletes the old one', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse(accepted: null);

        final result = await repository.save(buildEntry(amount: 500.0));

        expect(result.isRight(), isTrue);
        expect(database.updatedRowIds, isEmpty);
        expect(database.deletedRowIds, ['r1']);
        expect(database.insertedRows.single['rate_amount'], 500.0);
        final entries = await lookUp();
        expect(entries.map((entry) => entry.rate.amount), [500.0]);
        expect(entries.single.id, isNot('r1'));
        expect(database.refusalRow(excavatorKey), isNull);
      });

      test('a save deletes a row the server never accepted and replaces the '
          'accepted one of the same name', () async {
        seed([
          row(id: 'r1', rateAmount: 450.0),
          row(id: 'r2', rateAmount: 300.0, entryLabel: 'Weekend'),
        ]);
        refuse(accepted: null);

        await repository.save(buildEntry(amount: 500.0), replacesRateId: 'r2');

        expect(database.deletedRowIds, ['r1']);
        expect(database.updatedRowIds, ['r2']);
        expect(database.insertedRows, isEmpty);
        expect(database.refusalRow(excavatorKey), isNull);
      });

      test('a save whose write fails after it deleted a row the server never '
          'accepted fails, and a retry saves one row', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse(accepted: null);
        database.failRowInserts = true;

        final failed = await repository.save(buildEntry(amount: 500.0));
        database.failRowInserts = false;
        final retried = await repository.save(buildEntry(amount: 500.0));

        expect(failed.isLeft(), isTrue);
        expect(retried.isRight(), isTrue);
        expect((await lookUp()).map((entry) => entry.rate.amount), [500.0]);
      });

      test('a replace that ran past its limit does not bring back the row the '
          'server never accepted', () async {
        seed([
          row(id: 'r1', rateAmount: 450.0),
          row(id: 'r2', rateAmount: 300.0, entryLabel: 'Weekend'),
        ]);
        refuse(accepted: null);
        final gate = database.updateGate = Completer<void>();
        await impatientRepository.save(
          buildEntry(amount: 500.0),
          replacesRateId: 'r2',
        );

        gate.complete();
        await impatientRepository.save(
          buildEntry(itemName: 'Dozer'),
          within: const Duration(seconds: 30),
        );

        expect(database.deletedRowIds, ['r1']);
        expect(database.insertedRows.map((row) => row['item_name']), ['Dozer']);
      });

      test('a save forgets the refusal when it deletes a row the server never '
          'accepted, even if the accepted row keeps its price', () async {
        seed([
          row(id: 'r1', rateAmount: 450.0),
          row(id: 'r2', rateAmount: 500.0, entryLabel: 'Weekend'),
        ]);
        refuse(accepted: null);

        await repository.save(buildEntry(amount: 500.0), replacesRateId: 'r2');

        expect(database.deletedRowIds, ['r1']);
        expect(database.refusalRow(excavatorKey), isNull);
      });

      test('a failed delete of a row the server never accepted reports a '
          'database failure and saves nothing', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse(accepted: null);
        database.failRowDeletes = true;

        final result = await repository.save(buildEntry(amount: 500.0));

        expect(
          result.getLeftOrNull(),
          const EstimationFailure(
            errorType: EstimationErrorType.unexpectedDatabaseError,
          ),
        );
        expect(database.insertedRows, isEmpty);
        expect(database.refusalRow(excavatorKey), isNotNull);
      });
      test('a successful save with a new label forgets the refusal', () async {
        seed([row(id: 'r2', rateAmount: 300.0, entryLabel: 'Weekend')]);
        refuse(refusedRowId: 'r2');

        final result = await repository.save(
          buildEntry(amount: 500.0, entryLabel: 'With operator'),
        );

        expect(result.isRight(), isTrue);
        expect(database.refusalRow(excavatorKey), isNull);
      });
      test('a save over a row the server never accepted under the same id '
          'writes that row again whole and deletes nothing', () async {
        final excavatorId = YourRateId.of(
          companyId: testCompanyId,
          category: 'equipment',
          itemName: 'Excavator',
          equipmentMethod: 'day',
        );
        seed([row(id: excavatorId, rateAmount: 450.0)]);
        refuse(accepted: null, refusedRowId: excavatorId);

        final result = await repository.save(buildEntry(amount: 500.0));

        expect(result.isRight(), isTrue);
        expect(database.deletedRowIds, isEmpty);
        expect(database.updatedRowIds, isEmpty);
        expect(database.insertedRows.map((row) => row['id']), [excavatorId]);
        expect((await lookUp()).single.rate.amount, 500.0);
        expect(database.refusalRow(excavatorKey), isNull);
      });

      test('a late save over a row the server never accepted under the same id '
          'writes the refused price back and deletes nothing', () async {
        final excavatorId = YourRateId.of(
          companyId: testCompanyId,
          category: 'equipment',
          itemName: 'Excavator',
          equipmentMethod: 'day',
        );
        seed([row(id: excavatorId, rateAmount: 450.0)]);
        refuse(accepted: null, refusedRowId: excavatorId);
        final gate = database.insertGate = Completer<void>();
        await impatientRepository.save(buildEntry(amount: 500.0));

        gate.complete();
        await impatientRepository.save(
          buildEntry(itemName: 'Dozer'),
          within: const Duration(seconds: 30),
        );

        expect(database.updatedRowIds, isEmpty);
        expect(
          database.insertedRows
              .map((row) => row['id'])
              .where((id) => id == excavatorId),
          [excavatorId, excavatorId],
        );
        expect(database.deletedRowIds, isEmpty);
      });

      test('a late save that the server refused before its undo is still '
          'deleted by the undo', () async {
        final excavatorId = YourRateId.of(
          companyId: testCompanyId,
          category: 'equipment',
          itemName: 'Excavator',
          equipmentMethod: 'day',
        );
        final gate = database.insertGate = Completer<void>();
        await impatientRepository.save(buildEntry(amount: 500.0));
        refuse(refused: 500.0, accepted: null, refusedRowId: excavatorId);

        gate.complete();
        await impatientRepository.save(
          buildEntry(itemName: 'Dozer'),
          within: const Duration(seconds: 30),
        );

        expect(database.deletedRowIds, [excavatorId]);
      });

      test('a save keeps the row the server accepted at its old price when it '
          'replaces the price', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse();

        await repository.save(buildEntry(amount: 500.0), replacesRateId: 'r1');

        expect(database.updatedRowIds, ['r1']);
        expect(database.deletedRowIds, isEmpty);
        expect((await lookUp()).single.rate.amount, 500.0);
      });

      test('saving the price the server refused again forgets the refusal, so '
          'Your rates shows that price', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse();

        await repository.save(buildEntry(amount: 450.0), replacesRateId: 'r1');

        expect(database.refusalRow(excavatorKey), isNull);
        expect(database.updatedRowIds, ['r1', 'r1']);
        expect((await lookUp()).single.rate.amount, 450.0);
      });

      test('a successful first save of the item forgets its refusal', () async {
        refuse();

        final result = await repository.save(buildEntry(amount: 500.0));

        expect(result.isRight(), isTrue);
        expect(database.refusalRow(excavatorKey), isNull);
      });

      test('a save that ran past its limit keeps the refusal', () async {
        refuse();
        final gate = database.insertGate = Completer<void>();
        await impatientRepository.save(buildEntry(amount: 500.0));

        gate.complete();
        await impatientRepository.save(
          buildEntry(itemName: 'Dozer'),
          within: const Duration(seconds: 30),
        );

        expect(database.refusalRow(excavatorKey), isNotNull);
      });

      test('a successful replace forgets the refusal', () async {
        seed([row(id: 'r1', rateAmount: 450.0)]);
        refuse();

        final result = await repository.save(
          buildEntry(amount: 500.0),
          replacesRateId: 'r1',
        );

        expect(result.isRight(), isTrue);
        expect(database.refusalRow(excavatorKey), isNull);
      });

      test('a save that worked is not reported as failed when the refusal '
          'cannot be forgotten', () async {
        refuse();
        database.failRefusalDeletes = true;

        final result = await repository.save(buildEntry(amount: 500.0));

        expect(result.isRight(), isTrue);
      });

      test('saving a default for another item keeps the refusal', () async {
        refuse();

        await repository.save(buildEntry(itemName: 'Dozer', amount: 900.0));

        expect(database.refusalRow(excavatorKey), isNotNull);
      });
      group('watchRefusal', () {
        Stream<Either<Failure, RefusedYourRate?>> watchExcavator([
          EquipmentPricingMethod method = EquipmentPricingMethod.day,
          String companyId = testCompanyId,
        ]) => repository.watchRefusal(
          companyId: companyId,
          category: CostItemType.equipment,
          itemName: 'Excavator',
          equipmentMethod: method,
        );

        Stream<RefusedYourRate?> refusalOfExcavator() =>
            watchExcavator().map((result) => result.getRightOrNull());

        test(
          'emits nothing to show while the server refused nothing',
          () async {
            await expectLater(refusalOfExcavator(), emits(isNull));
          },
        );

        test('emits the refused and the accepted amounts', () async {
          refuse();

          await expectLater(
            refusalOfExcavator(),
            emits(
              const RefusedYourRate(
                itemName: 'Excavator',
                equipmentMethod: EquipmentPricingMethod.day,
                refusedAmount: 450.0,
                acceptedAmount: 400.0,
                wasShown: false,
              ),
            ),
          );
        });

        test(
          'emits no accepted amount when the server never kept one',
          () async {
            refuse(accepted: null);

            await expectLater(
              refusalOfExcavator(),
              emits(
                isA<RefusedYourRate>().having(
                  (refusal) => refusal.acceptedAmount,
                  'acceptedAmount',
                  isNull,
                ),
              ),
            );
          },
        );

        test(
          'emits the refusal as soon as the upload step records it',
          () async {
            final emissions = expectLater(
              refusalOfExcavator(),
              emitsInOrder([isNull, isA<RefusedYourRate>()]),
            );

            refuse();

            await emissions;
          },
        );

        test('reports the refusal as shown once it was marked shown', () async {
          refuse();

          final emissions = expectLater(
            refusalOfExcavator(),
            emitsInOrder([
              isA<RefusedYourRate>().having(
                (r) => r.wasShown,
                'wasShown',
                false,
              ),
              isA<RefusedYourRate>().having(
                (r) => r.wasShown,
                'wasShown',
                true,
              ),
            ]),
          );

          await repository.markRefusalShown(
            companyId: testCompanyId,
            category: CostItemType.equipment,
            itemName: 'Excavator',
            equipmentMethod: EquipmentPricingMethod.day,
          );

          await emissions;
        });

        test(
          'reports a refusal that was shown before a restart as shown',
          () async {
            refuse(shownAt: '2026-10-07T09:00:00.000Z');

            await expectLater(
              refusalOfExcavator(),
              emits(
                isA<RefusedYourRate>().having(
                  (r) => r.wasShown,
                  'wasShown',
                  true,
                ),
              ),
            );
          },
        );

        test(
          'emits nothing to show while the phone holds a newer price',
          () async {
            seed([row(id: 'r3', rateAmount: 460.0)]);
            refuse();

            await expectLater(refusalOfExcavator(), emits(isNull));
          },
        );

        test(
          'emits nothing to show when a newer price syncs down later',
          () async {
            refuse();

            final emissions = expectLater(
              refusalOfExcavator(),
              emitsInOrder([isA<RefusedYourRate>(), isNull]),
            );
            seed([row(id: 'r3', rateAmount: 460.0)]);

            await emissions;
          },
        );

        test('emits nothing to show for another company', () async {
          refuse();

          await expectLater(
            watchExcavator(
              EquipmentPricingMethod.day,
              'company-2',
            ).map((result) => result.getRightOrNull()),
            emits(isNull),
          );
        });

        test('keeps the other pricing method of the item unaffected', () async {
          refuse();

          await expectLater(
            watchExcavator(
              EquipmentPricingMethod.job,
            ).map((result) => result.getRightOrNull()),
            emits(isNull),
          );
        });

        test('reports a failed read of the phone and keeps watching', () async {
          final emissions = expectLater(
            watchExcavator().map((result) => result.getLeftOrNull()),
            emitsInOrder([
              isNull,
              isA<EstimationFailure>().having(
                (f) => f.errorType,
                'errorType',
                EstimationErrorType.unexpectedDatabaseError,
              ),
              isNull,
            ]),
          );

          database.failRefusalWatches(StateError('disk full'));
          refuse();

          await emissions;
        });

        test(
          'stops emitting once a first default is saved for the item',
          () async {
            refuse(accepted: null);

            final emissions = expectLater(
              refusalOfExcavator(),
              emitsInOrder([isA<RefusedYourRate>(), isNull]),
            );

            await repository.save(buildEntry(amount: 500.0));

            await emissions;
          },
        );
      });

      test('marking an item without a refusal shown succeeds', () async {
        final result = await repository.markRefusalShown(
          companyId: testCompanyId,
          category: CostItemType.equipment,
          itemName: 'Dozer',
          equipmentMethod: EquipmentPricingMethod.day,
        );

        expect(result.isRight(), isTrue);
        expect(database.refusalRow(excavatorKey), isNull);
      });

      test('marking shown fails when the phone cannot write', () async {
        database.executeError = StateError('disk full');

        final result = await repository.markRefusalShown(
          companyId: testCompanyId,
          category: CostItemType.equipment,
          itemName: 'Excavator',
          equipmentMethod: EquipmentPricingMethod.day,
        );

        expect(
          result.getLeftOrNull(),
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.unexpectedDatabaseError,
          ),
        );
      });
    });
  });
}
