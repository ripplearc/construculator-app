import 'dart:async';
import 'dart:convert';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/last_used_unit_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/identifiers/interfaces/id_generator.dart';
import 'package:construculator/libraries/identifiers/testing/fake_id_generator_impl.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_cost_items_database.dart';
import '../../../../utils/fake_your_rates_database.dart';

final _lookedUpRate = YourRateEntry(
  id: 'paint-rate',
  companyId: 'company-1',
  itemName: 'Interior paint',
  category: CostItemType.material,
  rate: const Money(amount: 40),
  savedAt: DateTime.utc(2026, 1, 10),
);

const _started = MaterialCostFormStarted(estimateId: 'estimate-1');

MaterialCostFormData _dataOf(MaterialCostFormState state) =>
    (state as MaterialCostFormEditing).data;

DateTime _nowUnless(DateTime? time) => time ?? Modular.get<Clock>().now();

void main() {
  group('MaterialCostFormBloc', () {
    late MaterialCostFormBloc bloc;
    late FakeSupabaseWrapper fakeSupabase;
    late FakeCostItemsDatabase database;
    late FakeStorageService storage;
    late FakeAuthRepository auth;
    late LastUsedUnitRepository lastUsedUnits;
    late FakeYourRatesDatabase yourRates;
    late UnfinishedCostLineRepository unfinishedLines;

    setUpAll(() {
      final clock = FakeClockImpl();
      fakeSupabase = FakeSupabaseWrapper(clock: clock);
      yourRates = FakeYourRatesDatabase();
      database = yourRates.costItems;
      storage = FakeStorageService();
      auth = FakeAuthRepository(clock: clock);
      Modular.init(
        EstimationModule(
          FakeAppBootstrapFactory.create(supabaseWrapper: fakeSupabase),
        ),
      );
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(yourRates);
      Modular.replaceInstance<StorageService>(storage);
      Modular.replaceInstance<AuthRepository>(auth);
      lastUsedUnits = Modular.get<LastUsedUnitRepository>();
    });

    tearDownAll(() {
      Modular.dispose();
    });

    setUp(() {
      fakeSupabase.reset();
      yourRates.reset();
      Modular.replaceInstance<IdGenerator>(FakeIdGeneratorImpl());
      storage.reset();
      auth.reset();
      auth.setCurrentCredentials(
        UserCredential(
          id: 'account-1',
          email: 'a@example.com',
          metadata: const {},
          createdAt: DateTime(2026),
        ),
      );
      // The module lives for the whole group, so drop the store to stop an
      // earlier test's pending write from reaching this one.
      Modular.dispose<UnfinishedCostLineRepository>();
      unfinishedLines = Modular.get<UnfinishedCostLineRepository>();
      bloc = Modular.get<MaterialCostFormBloc>();
    });

    test('initial state is MaterialCostFormInitial', () {
      expect(bloc.state, isA<MaterialCostFormInitial>());
    });

    Future<void> remember(String itemName, Unit unit) =>
        lastUsedUnits.saveLastUnit(CostItemType.material, itemName, unit);

    // Runs [steps] in fake time with a bloc made inside it, flushing the
    // bloc and the fake storage after each step instead of waiting on a timer.
    void inFakeTime(
      void Function(MaterialCostFormBloc bloc, void Function() settle) steps,
    ) {
      fakeAsync((async) {
        final fakeTimeBloc = Modular.get<MaterialCostFormBloc>();
        steps(fakeTimeBloc, async.flushMicrotasks);
        unawaited(fakeTimeBloc.close());
        async.flushMicrotasks();
      });
    }

    void rememberNow(void Function() settle, String itemName, Unit unit) {
      unawaited(remember(itemName, unit));
      settle();
    }

    group('unit preselection', () {
      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'opens with no unit before a name is typed',
        setUp: () => remember('Interior paint', Unit.gallons),
        build: () => bloc,
        act: (b) => b.add(_started),
        expect: () => <MaterialCostFormState>[],
      );

      test('fills an empty unit with the one last used for the typed '
          'material, whatever its capitals and spaces', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Interior paint', Unit.gallons);
          b.add(_started);
          settle();
          b.add(const MaterialCostItemTypeChanged(' interior  PAINT '));
          settle();

          expect(_dataOf(b.state).unit, Unit.gallons);
        });
      });

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'fills it for a name typed before the remembered units loaded',
        setUp: () => remember('Interior paint', Unit.gallons),
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(_started),
        verify: (b) => expect(_dataOf(b.state).unit, Unit.gallons),
      );

      test('leaves the unit empty for a material with no remembered unit', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Interior paint', Unit.gallons);
          b.add(_started);
          settle();
          b.add(const MaterialCostItemTypeChanged('Drywall screws'));
          settle();

          expect(_dataOf(b.state).unit, isNull);
        });
      });

      test('ignores units remembered for another category', () {
        inFakeTime((b, settle) {
          unawaited(
            lastUsedUnits.saveLastUnit(
              CostItemType.labor,
              'Interior paint',
              Unit.hours,
            ),
          );
          settle();
          b.add(_started);
          settle();
          b.add(const MaterialCostItemTypeChanged('Interior paint'));
          settle();

          expect(_dataOf(b.state).unit, isNull);
        });
      });

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'leaves the unit empty when the remembered units cannot be read',
        setUp: () async {
          await remember('Interior paint', Unit.gallons);
          storage.shouldThrowOnRead = true;
        },
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialCostItemTypeChanged('Interior paint')),
        verify: (b) => expect(_dataOf(b.state).unit, isNull),
      );

      test('never replaces a unit already shown when the name changes, so a '
          'typed rate keeps the unit it was typed for', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Drywall', Unit.sheets);
          rememberNow(settle, 'Paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialCostItemTypeChanged('Drywall'))
            ..add(const MaterialRateUpdated('14'))
            ..add(const MaterialCostItemTypeChanged('Paint'));
          settle();

          expect(_dataOf(b.state).unit, Unit.sheets);
          expect(_dataOf(b.state).rate, 14);
        });
      });

      test('keeps a unit the user picked when the name changes', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Interior paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialUnitSelected(Unit.squareFeet))
            ..add(const MaterialCostItemTypeChanged('Interior paint'));
          settle();

          expect(_dataOf(b.state).unit, Unit.squareFeet);
        });
      });

      test('gives a longer name its own unit when it is typed one letter at a '
          'time past a shorter remembered name', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Drywall', Unit.sheets);
          rememberNow(settle, 'Drywall screws', Unit.pounds);
          b.add(_started);
          settle();
          const name = 'Drywall screws';
          for (var length = 1; length <= name.length; length++) {
            b.add(MaterialCostItemTypeChanged(name.substring(0, length)));
          }
          settle();

          expect(_dataOf(b.state).unit, Unit.pounds);
        });
      });

      test('moves a remembered unit to the new name while nothing else is '
          'typed', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Drywall', Unit.sheets);
          rememberNow(settle, 'Paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialCostItemTypeChanged('Drywall'))
            ..add(const MaterialCostItemTypeChanged('Paint'));
          settle();

          expect(_dataOf(b.state).unit, Unit.gallons);
        });
      });

      test('empties a remembered unit when the new name has none', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Drywall', Unit.sheets);
          b.add(_started);
          settle();
          b
            ..add(const MaterialCostItemTypeChanged('Drywall'))
            ..add(const MaterialCostItemTypeChanged('Drywall tape'));
          settle();

          expect(_dataOf(b.state).unit, isNull);
        });
      });

      test('keeps a remembered unit once a quantity is typed for it', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Drywall', Unit.sheets);
          rememberNow(settle, 'Paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialCostItemTypeChanged('Drywall'))
            ..add(const MaterialQuantityUpdated('3'))
            ..add(const MaterialCostItemTypeChanged('Paint'));
          settle();

          expect(_dataOf(b.state).unit, Unit.sheets);
        });
      });

      test('moves a remembered unit to the new name again once a typed '
          'quantity is cleared', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Drywall', Unit.sheets);
          rememberNow(settle, 'Paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialCostItemTypeChanged('Drywall'))
            ..add(const MaterialQuantityUpdated('5'))
            ..add(const MaterialQuantityUpdated(''))
            ..add(const MaterialCostItemTypeChanged('Paint'));
          settle();

          expect(_dataOf(b.state).quantity, isNull);
          expect(_dataOf(b.state).unit, Unit.gallons);
        });
      });

      test('moves a remembered unit to the new name again once a typed rate '
          'is cleared', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Drywall', Unit.sheets);
          rememberNow(settle, 'Paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialCostItemTypeChanged('Drywall'))
            ..add(const MaterialRateUpdated('14'))
            ..add(const MaterialRateUpdated(''))
            ..add(const MaterialCostItemTypeChanged('Paint'));
          settle();

          expect(_dataOf(b.state).rate, isNull);
          expect(_dataOf(b.state).unit, Unit.gallons);
        });
      });

      test('keeps a picked unit after a typed quantity is cleared', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialUnitSelected(Unit.squareFeet))
            ..add(const MaterialQuantityUpdated('5'))
            ..add(const MaterialQuantityUpdated(''))
            ..add(const MaterialCostItemTypeChanged('Paint'));
          settle();

          expect(_dataOf(b.state).unit, Unit.squareFeet);
        });
      });

      test('still fills an empty unit when the quantity was typed first', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialQuantityUpdated('3'))
            ..add(const MaterialCostItemTypeChanged('Paint'));
          settle();

          expect(_dataOf(b.state).unit, Unit.gallons);
        });
      });

      test('a picked rate sets its unit over a remembered one, and a name '
          'change keeps it', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Interior paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialCostItemTypeChanged('Interior paint'))
            ..add(
              MaterialRateLookedUp(_lookedUpRate.copyWith(unit: Unit.pieces)),
            )
            ..add(const MaterialCostItemTypeChanged('Drywall'));
          settle();

          expect(_dataOf(b.state).unit, Unit.pieces);
        });
      });

      test('a name change takes the remembered unit once the rate of a picked '
          'rate is typed over and cleared', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Drywall', Unit.sheets);
          b.add(_started);
          settle();
          b
            ..add(
              MaterialRateLookedUp(_lookedUpRate.copyWith(unit: Unit.gallons)),
            )
            ..add(const MaterialRateUpdated(''))
            ..add(const MaterialCostItemTypeChanged('Drywall'));
          settle();

          expect(_dataOf(b.state).rate, isNull);
          expect(_dataOf(b.state).unit, Unit.sheets);
        });
      });
    });

    group('changing the unit', () {
      final sheetRate = _lookedUpRate.copyWith(unit: Unit.sheets);
      const samplePick = MaterialSampleRatePicked(
        itemName: 'Plywood',
        rate: 40,
        unit: Unit.sheets,
        measureUnit: Unit.squareFeet,
      );
      final picks = <(String, MaterialCostFormEvent, AttachedPrice)>[
        (
          'a recalled saved rate',
          MaterialSavedRateRecalled(sheetRate),
          const AttachedPrice(buyUnit: Unit.sheets),
        ),
        (
          'a looked-up saved rate',
          MaterialRateLookedUp(sheetRate),
          const AttachedPrice(buyUnit: Unit.sheets),
        ),
        (
          'a sample rate',
          samplePick,
          const AttachedPrice(
            buyUnit: Unit.sheets,
            measureUnit: Unit.squareFeet,
          ),
        ),
      ];

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'never converts the typed quantity',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialQuantityUpdated('12'))
          ..add(const MaterialUnitSelected(Unit.feet))
          ..add(const MaterialUnitSelected(Unit.yards)),
        verify: (b) {
          expect(_dataOf(b.state).quantity, 12);
          expect(_dataOf(b.state).unit, Unit.yards);
        },
      );

      for (final (source, pick, price) in picks) {
        for (final unit in [price.buyUnit, ?price.measureUnit]) {
          blocTest<MaterialCostFormBloc, MaterialCostFormState>(
            'keeps $source when switching to ${unit.name}',
            build: () => bloc,
            act: (b) => b
              ..add(pick)
              ..add(MaterialUnitSelected(unit)),
            verify: (b) {
              final data = _dataOf(b.state);
              expect(data.rate, 40);
              expect(data.attachedPrice, price);
              expect(data.unit, unit);
            },
          );
        }

        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'clears $source for a unit it is not counted in',
          build: () => bloc,
          act: (b) => b
            ..add(const MaterialQuantityUpdated('30'))
            ..add(pick)
            ..add(const MaterialUnitSelected(Unit.pieces)),
          verify: (b) {
            final data = _dataOf(b.state);
            expect(data.rate, isNull);
            expect(data.attachedPrice, isNull);
            expect(data.rateStatus, RateStatus.missing);
            expect(data.quantity, 30);
            expect(data.unit, Unit.pieces);
          },
        );

        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'keeps a rate typed over $source whatever unit is picked',
          build: () => bloc,
          act: (b) => b
            ..add(pick)
            ..add(const MaterialRateUpdated('15'))
            ..add(const MaterialUnitSelected(Unit.pieces)),
          verify: (b) {
            expect(_dataOf(b.state).rate, 15);
            expect(_dataOf(b.state).attachedPrice, isNull);
          },
        );
      }

      final noUnitPicks = <(String, MaterialCostFormEvent)>[
        ('a recalled saved rate', MaterialSavedRateRecalled(_lookedUpRate)),
        ('a looked-up saved rate', MaterialRateLookedUp(_lookedUpRate)),
        (
          'a sample rate',
          const MaterialSampleRatePicked(
            itemName: 'Plywood',
            rate: 40,
            measureUnit: Unit.squareFeet,
          ),
        ),
      ];
      for (final (source, pick) in noUnitPicks) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'keeps $source without a unit whatever unit is picked',
          build: () => bloc,
          act: (b) => b
            ..add(pick)
            ..add(const MaterialUnitSelected(Unit.pieces)),
          verify: (b) {
            expect(_dataOf(b.state).rate, 40);
            expect(_dataOf(b.state).attachedPrice, isNull);
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'a sample rate cleared by a unit change stays cleared when its '
        'Save as my default finishes',
        build: () => bloc,
        act: (b) => b
          ..add(samplePick)
          ..add(const MaterialRateSaveRunningChanged(isRunning: true))
          ..add(const MaterialUnitSelected(Unit.pieces))
          ..add(const MaterialRateSavedAsDefault(40, savedRateId: 'saved'))
          ..add(const MaterialRateSaveRunningChanged(isRunning: false)),
        verify: (b) {
          final data = _dataOf(b.state);
          expect(data.rate, isNull);
          expect(data.rateStatus, RateStatus.missing);
          expect(data.recalledRateId, isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'clears a picked rate on a unit change after a failed add, and keeps '
        'the failure',
        setUp: () => database.executeError = StateError('disk full'),
        build: () => bloc,
        act: (b) async {
          b
            ..add(MaterialRateLookedUp(sheetRate))
            ..add(const MaterialQuantityUpdated('3'))
            ..add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
          await b.stream.firstWhere((s) => s is MaterialCostFormFailure);
          b.add(const MaterialUnitSelected(Unit.pieces));
        },
        verify: (b) {
          expect(b.state, isA<MaterialCostFormFailure>());
          expect(b.state.data.rate, isNull);
          expect(b.state.data.attachedPrice, isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'drops the units of an earlier pick when a rate without a unit is '
        'picked',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialRateLookedUp(sheetRate))
          ..add(MaterialRateLookedUp(_lookedUpRate))
          ..add(const MaterialUnitSelected(Unit.pieces)),
        verify: (b) {
          expect(_dataOf(b.state).rate, 40);
          expect(_dataOf(b.state).attachedPrice, isNull);
        },
      );
    });

    group('submit', () {
      const estimateId = 'estimate-1';
      const filledEvents = <MaterialCostFormEvent>[
        MaterialCostItemTypeChanged('  Interior paint '),
        MaterialQuantityUpdated('7'),
        MaterialUnitSelected(Unit.liters),
        MaterialRateUpdated('2.55'),
      ];

      Map<String, Object?> savedRow() => database.rows.single;

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves a valid line and reports success',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        skip: 4,
        expect: () => [
          isA<MaterialCostFormSubmitting>(),
          isA<MaterialCostFormSuccess>().having(
            (s) => s.savedItem.itemName,
            'itemName',
            'Interior paint',
          ),
        ],
        verify: (_) {
          final row = savedRow();
          expect(row['estimate_id'], estimateId);
          expect(row['item_name'], 'Interior paint');
          expect(row['item_type'], 'material');
          expect(row['quantity'], 7.0);
          expect(row['unit_measurement'], 'liters');
          expect(row['unit_price'], 2.55);
          expect(row['item_total_cost'], 19.64);
          expect(jsonDecode(row['calculation']! as String), {
            'unit_price': 2.55,
            'quantity': 7.0,
          });
          expect(row['rate_status'], 'own_rate_unconfirmed');
          expect(row['quantity_provenance'], 'manual');
          expect(row['currency'], 'USD');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves the 10% a new material starts with, and no note',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) {
          expect(savedRow()['waste_percent'], 10.0);
          expect(savedRow()['description'], isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves an emptied waste as empty',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b
            ..add(const MaterialWasteUpdated(''))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) {
          expect(savedRow()['waste_percent'], isNull);
          expect(savedRow()['item_total_cost'], 17.85);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves the waste, the total with waste and the note as the '
        'description',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b
            ..add(const MaterialWasteUpdated('12.5'))
            ..add(const MaterialNoteUpdated(' Bedroom walls only '))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) {
          final row = savedRow();
          expect(row['waste_percent'], 12.5);
          expect(row['item_total_cost'], 20.08);
          expect(row['description'], ' Bedroom walls only ');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves a typed 0 waste as zero, not as empty',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b
            ..add(const MaterialWasteUpdated('0'))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) => expect(savedRow()['waste_percent'], 0.0),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'ignores a waste and a note typed while the save is in flight',
        setUp: () => database.writeGate = Completer<void>(),
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b
            ..add(const MaterialWasteUpdated('10'))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormSubmitting);
          final nextState = expectLater(
            b.stream,
            emits(isA<MaterialCostFormSuccess>()),
          );
          b
            ..add(const MaterialWasteUpdated('50'))
            ..add(const MaterialNoteUpdated('Late note'));
          database.writeGate!.complete();
          await nextState;
        },
        verify: (b) {
          final data = (b.state as MaterialCostFormSuccess).data;
          expect(data.wastePercent, 10);
          expect(data.note, isNull);
          expect(savedRow()['waste_percent'], 10.0);
          expect(savedRow()['description'], isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves a waste and a note typed after a failed save on the next try',
        setUp: () => database.executeError = StateError('disk full'),
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormFailure);
          b
            ..add(const MaterialWasteUpdated('12.5'))
            ..add(const MaterialNoteUpdated('Walls'));
          await b.stream.firstWhere(
            (s) => s is MaterialCostFormFailure && s.data.note == 'Walls',
          );
          database.executeError = null;
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormSuccess);
        },
        verify: (_) {
          final row = savedRow();
          expect(row['waste_percent'], 12.5);
          expect(row['item_total_cost'], 20.08);
          expect(row['description'], 'Walls');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'rounds the line total to the cent',
        build: () => bloc,
        act: (b) {
          b
            ..add(const MaterialCostItemTypeChanged('Nails'))
            ..add(const MaterialQuantityUpdated('1.5'))
            ..add(const MaterialUnitSelected(Unit.boxes))
            ..add(const MaterialRateUpdated('2.55'))
            ..add(const MaterialWasteUpdated(''))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) => expect(savedRow()['item_total_cost'], 3.83),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'remembers the unit as the last one used for this material',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) async => expect(
          (await lastUsedUnits.getLastUnits(
            CostItemType.material,
          )).forItem('interior paint'),
          Unit.liters,
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves nothing and stays on the form when a value is missing',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Paint'))
          ..add(const MaterialCostFormSubmitted(estimateId: estimateId)),
        verify: (b) {
          expect(b.state, isA<MaterialCostFormEditing>());
          expect(database.executeCalls, isEmpty);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'rounds a part quantity to the cent without losing a half cent',
        build: () => bloc,
        act: (b) {
          b
            ..add(const MaterialCostItemTypeChanged('Nails'))
            ..add(const MaterialQuantityUpdated('0.5'))
            ..add(const MaterialUnitSelected(Unit.boxes))
            ..add(const MaterialRateUpdated('2.01'))
            ..add(const MaterialWasteUpdated(''))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) => expect(savedRow()['item_total_cost'], 1.01),
      );

      final invalidValues = <String, List<MaterialCostFormEvent>>{
        'a blank name': [const MaterialCostItemTypeChanged('   ')],
        'a quantity of zero': [const MaterialQuantityUpdated('0')],
        'a rate below the minimum': [const MaterialRateUpdated('0.001')],
        'a rate above the maximum': [const MaterialRateUpdated('1000000')],
      };
      for (final entry in invalidValues.entries) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'saves nothing when everything is filled but ${entry.key}',
          build: () => bloc,
          act: (b) {
            filledEvents.forEach(b.add);
            entry.value.forEach(b.add);
            b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          },
          verify: (b) {
            expect(b.state, isA<MaterialCostFormEditing>());
            expect(database.executeCalls, isEmpty);
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps every value and the last unit when saving fails',
        setUp: () => database.executeError = StateError('disk full'),
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (b) async {
          final failure = b.state as MaterialCostFormFailure;
          expect(failure.data.itemName, '  Interior paint ');
          expect(failure.data.quantity, 7);
          expect(failure.data.unit, Unit.liters);
          expect(failure.data.rate, 2.55);
          expect(
            (await lastUsedUnits.getLastUnits(
              CostItemType.material,
            )).forItem('Interior paint'),
            isNull,
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves on a second try after a failure',
        setUp: () => database.executeError = StateError('disk full'),
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormFailure);
          database.executeError = null;
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (b) => expect(b.state, isA<MaterialCostFormSuccess>()),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'stays failed while a field is edited, with the edited value',
        setUp: () => database.executeError = StateError('disk full'),
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormFailure);
          b.add(const MaterialQuantityUpdated('8'));
        },
        verify: (b) {
          final failed = b.state as MaterialCostFormFailure;
          expect(failed.data.quantity, 8);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves once when Add is tapped twice while the first save runs',
        setUp: () => database.writeGate = Completer<void>(),
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormSubmitting);
          database.writeGate!.complete();
          await b.stream.firstWhere((s) => s is MaterialCostFormSuccess);
        },
        verify: (_) => expect(database.executeCalls, hasLength(1)),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'ignores edits made while the save is in flight, so the saved line and '
        'the form stay the same',
        setUp: () => database.writeGate = Completer<void>(),
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormSubmitting);
          b
            ..add(const MaterialCostItemTypeChanged('Other name'))
            ..add(const MaterialQuantityUpdated('99'))
            ..add(const MaterialRateUpdated('1'))
            ..add(const MaterialUnitSelected(Unit.bags))
            ..add(const MaterialCostFormSubmitted(estimateId: estimateId));
          database.writeGate!.complete();
          await b.stream.firstWhere((s) => s is MaterialCostFormSuccess);
        },
        verify: (b) {
          final data = (b.state as MaterialCostFormSuccess).data;
          expect(data.itemName, '  Interior paint ');
          expect(data.quantity, 7);
          expect(data.rate, 2.55);
          expect(data.unit, Unit.liters);
          expect(database.executeCalls, hasLength(1));
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'emits nothing for an edit made while the save is in flight',
        setUp: () => database.writeGate = Completer<void>(),
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormSubmitting);
          b.add(const MaterialCostItemTypeChanged('Other name'));
          database.writeGate!.complete();
          await b.stream.firstWhere((s) => s is MaterialCostFormSuccess);
        },
        skip: 4,
        expect: () => [
          isA<MaterialCostFormSubmitting>(),
          isA<MaterialCostFormSuccess>(),
        ],
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'ignores edits after the line was saved',
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormSuccess);
          b.add(const MaterialCostItemTypeChanged('Other name'));
        },
        verify: (b) {
          expect(b.state, isA<MaterialCostFormSuccess>());
          expect(
            (b.state as MaterialCostFormSuccess).data.itemName,
            '  Interior paint ',
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'does not save again after it succeeded',
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormSuccess);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) => expect(database.executeCalls, hasLength(1)),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves the line under the id the form was opened with',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (b) {
          expect(savedRow()['id'], FakeIdGeneratorImpl.idAt(1));
          expect(
            (b.state as MaterialCostFormSuccess).savedItem.id,
            FakeIdGeneratorImpl.idAt(1),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'stamps the line with UTC times, so the server reads the same moment',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (_) {
          final createdAt = DateTime.parse(savedRow()['created_at']! as String);
          final updatedAt = DateTime.parse(savedRow()['updated_at']! as String);
          expect(createdAt.isUtc, isTrue);
          expect(updatedAt, createdAt);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'sends a retry after a failed save under the same id',
        setUp: () => database.executeError = StateError('disk full'),
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormFailure);
          database.executeError = null;
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormSuccess);
        },
        verify: (_) {
          expect(database.executeCalls.map((call) => call.parameters.first), [
            FakeIdGeneratorImpl.idAt(1),
            FakeIdGeneratorImpl.idAt(1),
          ]);
          expect(database.rows, hasLength(1));
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the sheet on the form with a failure when the phone cannot write',
        setUp: () => database.executeError = StateError('disk full'),
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        },
        verify: (b) => expect(b.state, isA<MaterialCostFormFailure>()),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'never asks the server to save the line',
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: estimateId));
          await b.stream.firstWhere((s) => s is MaterialCostFormSuccess);
        },
        verify: (_) =>
            expect(fakeSupabase.getMethodCallsFor('insert'), isEmpty),
      );

      test('gives each form that is opened its own id', () async {
        final second = Modular.get<MaterialCostFormBloc>();
        filledEvents.forEach(second.add);
        second.add(const MaterialCostFormSubmitted(estimateId: estimateId));
        await second.stream.firstWhere((s) => s is MaterialCostFormSuccess);

        expect(savedRow()['id'], FakeIdGeneratorImpl.idAt(2));
        await second.close();
      });
    });

    group('saved rate picked on Your recents', () {
      final savedRate = YourRateEntry(
        id: 'paint-rate',
        companyId: 'company-1',
        itemName: 'Interior paint',
        category: CostItemType.material,
        rate: const Money(amount: 52),
        unit: Unit.liters,
        savedAt: DateTime.utc(2026, 1, 10),
      );

      setUp(() {
        yourRates.seedRow({
          'id': 'paint-rate',
          'company_id': 'company-1',
          'category': 'material',
          'item_name': 'Interior paint',
          'rate_amount': 52.0,
          'rate_currency': 'USD',
          'unit': 'liters',
          'saved_at': '2026-01-10T00:00:00.000Z',
        });
      });

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'opens the quantity-only form for a saved rate with a unit',
        build: () => bloc,
        act: (b) => b.add(MaterialSavedRateRecalled(savedRate)),
        verify: (b) => expect(_dataOf(b.state).opensQuantityOnly, isTrue),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'opens the full form for a saved rate with no unit, which cannot be '
        'added without one',
        build: () => bloc,
        act: (b) => b.add(
          MaterialSavedRateRecalled(savedRate.copyWith(unit: clearField)),
        ),
        verify: (b) => expect(_dataOf(b.state).opensQuantityOnly, isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'leaves the quantity-only form when a later recalled rate has no unit',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(
            MaterialSavedRateRecalled(savedRate.copyWith(unit: clearField)),
          ),
        verify: (b) => expect(_dataOf(b.state).quantityOnlyRate, isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the quantity-only form while the quantity is typed and cleared',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialQuantityUpdated('')),
        verify: (b) => expect(_dataOf(b.state).opensQuantityOnly, isTrue),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'a form opened blank or on a looked-up rate is never quantity-only',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(MaterialRateLookedUp(savedRate)),
        verify: (b) => expect(_dataOf(b.state).opensQuantityOnly, isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'fills the name, rate and unit as the saved, confirmed rate',
        build: () => bloc,
        act: (b) => b.add(MaterialSavedRateRecalled(savedRate)),
        verify: (b) {
          final data = _dataOf(b.state);
          expect(data.itemName, 'Interior paint');
          expect(data.rate, 52);
          expect(data.unit, Unit.liters);
          expect(data.rateStatus, RateStatus.ownRateConfirmed);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'counts the picked values as how the form opened, so there are no '
        'unsaved changes',
        setUp: () => remember('Interior paint', Unit.bags),
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(MaterialSavedRateRecalled(savedRate)),
        verify: (b) {
          expect(_dataOf(b.state).unit, Unit.liters);
          expect(_dataOf(b.state).hasUnsavedChanges, isFalse);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'has no unsaved changes again once a typed quantity is cleared, '
        'when the remembered unit arrives after the pick',
        setUp: () => remember('Interior paint', Unit.bags),
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(_started)
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialQuantityUpdated('')),
        verify: (b) => expect(_dataOf(b.state).hasUnsavedChanges, isFalse),
      );

      for (final startedFirst in [true, false]) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'leaves the unit empty, with no unsaved changes, when the saved '
          'rate has no unit (remembered unit read '
          '${startedFirst ? 'before' : 'after'} the pick)',
          setUp: () => remember('Interior paint', Unit.bags),
          build: () => bloc,
          act: (b) {
            final recall = MaterialSavedRateRecalled(
              savedRate.copyWith(unit: clearField),
            );
            if (startedFirst) {
              b
                ..add(_started)
                ..add(recall);
            } else {
              b
                ..add(recall)
                ..add(_started);
            }
          },
          verify: (b) {
            expect(_dataOf(b.state).unit, isNull);
            expect(_dataOf(b.state).hasUnsavedChanges, isFalse);
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'marks the saved rate as used once the line is added',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialCostFormSubmitted(estimateId: 'estimate-1')),
        verify: (_) {
          expect(yourRates.updatedRowIds, ['paint-rate']);
          expect(database.rows.single['rate_status'], 'own_rate_confirmed');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'still adds the line when marking the rate as used fails',
        setUp: () => yourRates.failRowUpdates = true,
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialCostFormSubmitted(estimateId: 'estimate-1')),
        verify: (b) {
          expect(b.state, isA<MaterialCostFormSuccess>());
          expect(database.rows, hasLength(1));
          expect(yourRates.updatedRowIds, isEmpty);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'opens with no waste and no suggestion, since a saved rate carries '
        'no waste',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(const MaterialQuantityUpdated('3')),
        verify: (b) {
          expect(_dataOf(b.state).wastePercent, isNull);
          expect(_dataOf(b.state).isWasteSuggested, isFalse);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'does not call a typed 10% a suggestion on a saved rate',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(const MaterialWasteUpdated('10')),
        verify: (b) {
          expect(_dataOf(b.state).wastePercent, 10);
          expect(_dataOf(b.state).isWasteSuggested, isFalse);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves the line with no waste',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialCostFormSubmitted(estimateId: 'estimate-1')),
        verify: (_) => expect(database.rows.single['waste_percent'], isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'does not mark it as used when the line is never added',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(const MaterialQuantityUpdated('3')),
        verify: (_) => expect(yourRates.updatedRowIds, isEmpty),
      );

      for (final edit in <MaterialCostFormEvent>[
        const MaterialRateUpdated('60'),
        const MaterialCostItemTypeChanged('Exterior paint'),
      ]) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'does not mark it as used after ${edit.runtimeType} changes it',
          build: () => bloc,
          act: (b) => b
            ..add(MaterialSavedRateRecalled(savedRate))
            ..add(edit)
            ..add(const MaterialQuantityUpdated('3'))
            ..add(const MaterialCostFormSubmitted(estimateId: 'estimate-1')),
          verify: (_) {
            expect(database.rows, hasLength(1));
            expect(yourRates.updatedRowIds, isEmpty);
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'a typed rate is the user\'s own, not yet confirmed',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialSavedRateRecalled(savedRate))
          ..add(const MaterialRateUpdated('60')),
        verify: (b) =>
            expect(_dataOf(b.state).rateStatus, RateStatus.ownRateUnconfirmed),
      );
    });

    group('opened on a typed name', () {
      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'fills the name and counts it as how the form opened',
        setUp: () => remember('primer', Unit.bags),
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialNamePrefilled('primer')),
        verify: (b) {
          expect(_dataOf(b.state).itemName, 'primer');
          expect(_dataOf(b.state).unit, Unit.bags);
          expect(_dataOf(b.state).hasUnsavedChanges, isFalse);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'counts a later name edit as a change',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialNamePrefilled('primer'))
          ..add(const MaterialCostItemTypeChanged('primer coat')),
        verify: (b) => expect(_dataOf(b.state).hasUnsavedChanges, isTrue),
      );
    });

    group('rate picked on Look up a rate', () {
      final savedRate = YourRateEntry(
        id: 'paint-rate',
        companyId: 'company-1',
        itemName: 'Interior paint ProClassic',
        category: CostItemType.material,
        rate: const Money(amount: 52),
        unit: Unit.liters,
        savedAt: DateTime.utc(2026, 1, 10),
      );

      setUp(() {
        yourRates.seedRow({
          'id': 'paint-rate',
          'company_id': 'company-1',
          'category': 'material',
          'item_name': 'Interior paint ProClassic',
          'rate_amount': 52.0,
          'rate_currency': 'USD',
          'unit': 'liters',
          'saved_at': '2026-01-10T00:00:00.000Z',
        });
      });

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'fills the rate and its unit as the saved, confirmed rate and keeps '
        'the typed name',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(const MaterialUnitSelected(Unit.bags))
          ..add(MaterialRateLookedUp(savedRate)),
        verify: (b) {
          final data = _dataOf(b.state);
          expect(data.itemName, 'Interior paint');
          expect(data.rate, 52);
          expect(data.unit, Unit.liters);
          expect(data.rateStatus, RateStatus.ownRateConfirmed);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'fills the name too while it is empty',
        build: () => bloc,
        act: (b) => b.add(MaterialRateLookedUp(savedRate)),
        verify: (b) =>
            expect(_dataOf(b.state).itemName, 'Interior paint ProClassic'),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the picked unit when the saved rate has none',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialUnitSelected(Unit.bags))
          ..add(MaterialRateLookedUp(savedRate.copyWith(unit: clearField))),
        verify: (b) => expect(_dataOf(b.state).unit, Unit.bags),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'counts as a change, so closing the form asks first',
        build: () => bloc,
        act: (b) => b.add(MaterialRateLookedUp(savedRate)),
        verify: (b) => expect(_dataOf(b.state).hasUnsavedChanges, isTrue),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'marks the saved rate as used once the line is added',
        build: () => bloc,
        act: (b) => b
          ..add(MaterialRateLookedUp(savedRate))
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialCostFormSubmitted(estimateId: 'estimate-1')),
        verify: (_) => expect(yourRates.updatedRowIds, ['paint-rate']),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'empties the suggested 10% waste, since a saved rate carries no waste',
        build: () => bloc,
        act: (b) => b.add(MaterialRateLookedUp(savedRate)),
        verify: (b) {
          expect(_dataOf(b.state).wastePercent, isNull);
          expect(_dataOf(b.state).isWasteSuggested, isFalse);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps a waste the user typed',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialWasteUpdated('15'))
          ..add(MaterialRateLookedUp(savedRate)),
        verify: (b) => expect(_dataOf(b.state).wastePercent, 15),
      );
    });

    group('sample rate picked on Look up a rate', () {
      const picked = MaterialSampleRatePicked(
        itemName: 'Interior paint · ProClassic',
        rate: 52,
        unit: Unit.liters,
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'fills the name, rate and unit, tagged Sample rate',
        build: () => bloc,
        act: (b) => b.add(picked),
        verify: (b) {
          final data = _dataOf(b.state);
          expect(data.itemName, 'Interior paint · ProClassic');
          expect(data.rate, 52);
          expect(data.unit, Unit.liters);
          expect(data.rateStatus, RateStatus.sampleRateUnverified);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the suggested 10% waste of a new material',
        build: () => bloc,
        act: (b) => b.add(picked),
        verify: (b) {
          expect(_dataOf(b.state).wastePercent, 10);
          expect(_dataOf(b.state).isWasteSuggested, isTrue);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the picked unit when the sample rate has none',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialUnitSelected(Unit.bags))
          ..add(const MaterialSampleRatePicked(itemName: 'Paint', rate: 52)),
        verify: (b) => expect(_dataOf(b.state).unit, Unit.bags),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves the line tagged as a sample rate and marks no saved rate as '
        'used',
        setUp: () => yourRates.seedRow({
          'id': 'paint-rate',
          'company_id': 'company-1',
          'category': 'material',
          'item_name': 'Interior paint',
          'rate_amount': 40.0,
          'rate_currency': 'USD',
          'saved_at': '2026-01-10T00:00:00.000Z',
        }),
        build: () => bloc,
        act: (b) => b
          ..add(MaterialRateLookedUp(_lookedUpRate))
          ..add(picked)
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialCostFormSubmitted(estimateId: 'estimate-1')),
        verify: (_) {
          expect(database.rows.single['rate_status'], 'sample_rate_unverified');
          expect(yourRates.updatedRowIds, isEmpty);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'typing over the sample price makes it the user\'s own',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateUpdated('60')),
        verify: (b) =>
            expect(_dataOf(b.state).rateStatus, RateStatus.ownRateUnconfirmed),
      );
    });

    group('offering Save as my default', () {
      const picked = MaterialSampleRatePicked(
        itemName: 'Interior paint · ProClassic',
        rate: 52,
        unit: Unit.liters,
      );
      bool offers(MaterialCostFormBloc b) =>
          _dataOf(b.state).offersSaveAsDefault;

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is offered for a picked sample rate',
        build: () => bloc,
        act: (b) => b.add(picked),
        verify: (b) => expect(offers(b), isTrue),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'stays offered once the sample price is typed over',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateUpdated('60')),
        verify: (b) => expect(offers(b), isTrue),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is not offered while the material has no name',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialCostItemTypeChanged('  ')),
        verify: (b) => expect(offers(b), isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is not offered once the price is cleared',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateUpdated('')),
        verify: (b) {
          expect(offers(b), isFalse);
          expect(_dataOf(b.state).rateStatus, RateStatus.missing);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is not offered while the rate is out of range',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateUpdated('0')),
        verify: (b) => expect(offers(b), isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is not offered for a rate the user typed with no sample picked',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Primer'))
          ..add(const MaterialRateUpdated('9.5')),
        verify: (b) => expect(offers(b), isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is no longer offered once a saved rate is picked instead',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(MaterialRateLookedUp(_lookedUpRate)),
        verify: (b) => expect(offers(b), isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is not offered when a saved rate picked after a sample one is typed '
        'over',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(MaterialRateLookedUp(_lookedUpRate))
          ..add(const MaterialRateUpdated('60')),
        verify: (b) => expect(offers(b), isFalse),
      );
    });

    group('the name a later search finds the rate by', () {
      const pickedOnTypedName = MaterialSampleRatePicked(
        itemName: 'Interior paint · ProClassic',
        rate: 52,
        unit: Unit.liters,
        typedName: 'Interior paint',
      );
      String nameOf(MaterialCostFormBloc b) =>
          _dataOf(b.state).nameToFindRateBy;

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is the name typed before the product was appended',
        build: () => bloc,
        act: (b) => b.add(pickedOnTypedName),
        verify: (b) => expect(nameOf(b), 'Interior paint'),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is the whole name when nothing was typed before the pick',
        build: () => bloc,
        act: (b) => b.add(
          const MaterialSampleRatePicked(
            itemName: 'ProClassic',
            rate: 52,
            typedName: '  ',
          ),
        ),
        verify: (b) => expect(nameOf(b), 'ProClassic'),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'follows the name once it is edited after the pick',
        build: () => bloc,
        act: (b) => b
          ..add(pickedOnTypedName)
          ..add(const MaterialCostItemTypeChanged('Primer')),
        verify: (b) => expect(nameOf(b), 'Primer'),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is the whole name once a saved rate is picked instead',
        build: () => bloc,
        act: (b) => b
          ..add(pickedOnTypedName)
          ..add(MaterialRateLookedUp(_lookedUpRate)),
        verify: (b) => expect(nameOf(b), 'Interior paint · ProClassic'),
      );
    });

    group('rate saved as the default', () {
      const picked = MaterialSampleRatePicked(
        itemName: 'Interior paint · ProClassic',
        rate: 52,
        unit: Unit.liters,
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'makes the saved rate the user\'s own and stops offering to save it',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(
            const MaterialRateSavedAsDefault(52, savedRateId: 'saved-rate'),
          ),
        verify: (b) {
          final data = _dataOf(b.state);
          expect(data.rateStatus, RateStatus.ownRateConfirmed);
          expect(data.offersSaveAsDefault, isFalse);
          expect(data.recalledRateId, 'saved-rate');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'adds nothing while a Save as my default runs',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialRateSaveRunningChanged(isRunning: true))
          ..add(const MaterialCostFormSubmitted(estimateId: 'estimate-1')),
        verify: (b) {
          expect(b.state, isA<MaterialCostFormEditing>());
          expect(_dataOf(b.state).isRateSaveRunning, isTrue);
          expect(fakeSupabase.getMethodCallsFor('insert'), isEmpty);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'leaves a rate typed while the save ran untouched',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateUpdated('60'))
          ..add(
            const MaterialRateSavedAsDefault(52, savedRateId: 'saved-rate'),
          ),
        verify: (b) {
          final data = _dataOf(b.state);
          expect(data.rateStatus, RateStatus.ownRateUnconfirmed);
          expect(data.offersSaveAsDefault, isTrue);
          expect(data.savedDefaultRate, isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'remembers the saved default, even after a new rate is typed',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateSavedAsDefault(52, savedRateId: 'saved-rate'))
          ..add(const MaterialRateUpdated('60')),
        verify: (b) => expect(_dataOf(b.state).savedDefaultRate, 52),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'a second default saved on the form replaces the first',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateSavedAsDefault(52, savedRateId: 'saved-rate'))
          ..add(
            const MaterialSampleRatePicked(
              itemName: 'Interior paint · Duration',
              rate: 60,
              unit: Unit.liters,
            ),
          )
          ..add(const MaterialRateSavedAsDefault(60, savedRateId: 'second')),
        verify: (b) => expect(_dataOf(b.state).savedDefaultRate, 60),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'remembers no default when the save ends without saving',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateSaveRunningChanged(isRunning: true))
          ..add(const MaterialRateSaveRunningChanged(isRunning: false)),
        verify: (b) {
          final data = _dataOf(b.state);
          expect(data.savedDefaultRate, isNull);
          expect(data.isRateSaveRunning, isFalse);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'forgets the saved default when the name changes, so the Discard '
        'dialog never names the default of another material',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateSavedAsDefault(52, savedRateId: 'saved-rate'))
          ..add(const MaterialCostItemTypeChanged('Primer')),
        verify: (b) => expect(_dataOf(b.state).savedDefaultRate, isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'forgets the saved default when another sample rate is picked',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateSavedAsDefault(52, savedRateId: 'saved-rate'))
          ..add(
            const MaterialSampleRatePicked(
              itemName: 'Primer · Zinsser',
              rate: 30,
              unit: Unit.liters,
            ),
          ),
        verify: (b) => expect(_dataOf(b.state).savedDefaultRate, isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'forgets the saved default when one of Your rates is looked up',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateSavedAsDefault(52, savedRateId: 'saved-rate'))
          ..add(MaterialRateLookedUp(_lookedUpRate)),
        verify: (b) => expect(_dataOf(b.state).savedDefaultRate, isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'forgets the saved default when one of Your rates is recalled',
        build: () => bloc,
        act: (b) => b
          ..add(picked)
          ..add(const MaterialRateSavedAsDefault(52, savedRateId: 'saved-rate'))
          ..add(MaterialSavedRateRecalled(_lookedUpRate)),
        verify: (b) => expect(_dataOf(b.state).savedDefaultRate, isNull),
      );
    });

    group('line total', () {
      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is zero until both quantity and rate are set',
        build: () => bloc,
        act: (b) => b.add(const MaterialQuantityUpdated('3')),
        verify: (b) => expect(_dataOf(b.state).lineTotal, 0),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is quantity times rate rounded to the cent with no waste',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialQuantityUpdated('1.5'))
          ..add(const MaterialRateUpdated('2.55'))
          ..add(const MaterialWasteUpdated('')),
        verify: (b) => expect(_dataOf(b.state).lineTotal, 3.83),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps a half cent from a part quantity',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialQuantityUpdated('0.5'))
          ..add(const MaterialRateUpdated('2.01'))
          ..add(const MaterialWasteUpdated('')),
        verify: (b) => expect(_dataOf(b.state).lineTotal, 1.01),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'adds the waste to quantity times rate',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialRateUpdated('52'))
          ..add(const MaterialWasteUpdated('15')),
        verify: (b) {
          expect(_dataOf(b.state).wasteAmount, 23.40);
          expect(_dataOf(b.state).lineTotal, 179.40);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'rounds the waste to the cent',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialQuantityUpdated('1.5'))
          ..add(const MaterialRateUpdated('2.55'))
          ..add(const MaterialWasteUpdated('12.5')),
        verify: (b) {
          expect(_dataOf(b.state).wasteAmount, 0.48);
          expect(_dataOf(b.state).lineTotal, 4.31);
        },
      );

      for (final waste in ['', '0']) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'adds nothing for a waste of "$waste"',
          build: () => bloc,
          act: (b) => b
            ..add(const MaterialQuantityUpdated('3'))
            ..add(const MaterialRateUpdated('52'))
            ..add(const MaterialWasteUpdated('15'))
            ..add(MaterialWasteUpdated(waste)),
          verify: (b) {
            expect(_dataOf(b.state).wasteAmount, 0);
            expect(_dataOf(b.state).lineTotal, 156);
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'is zero when a value is not a finite number',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialQuantityUpdated('Infinity'))
          ..add(const MaterialRateUpdated('2')),
        verify: (b) => expect(_dataOf(b.state).lineTotal, 0),
      );
    });

    group('line total column', () {
      Future<void> fill(
        MaterialCostFormBloc b,
        String quantity,
        String rate,
      ) async {
        b
          ..add(const MaterialCostItemTypeChanged('Paint'))
          ..add(MaterialQuantityUpdated(quantity))
          ..add(const MaterialUnitSelected(Unit.liters))
          ..add(MaterialRateUpdated(rate))
          ..add(const MaterialWasteUpdated(''));
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'accepts a line total just under what the column holds',
        build: () => bloc,
        act: (b) => fill(b, '9999999999', '999999.99'),
        verify: (b) {
          expect(_dataOf(b.state).isValid, isTrue);
          expect(_dataOf(b.state).lineTotal, greaterThan(9.99e15));
          expect(_dataOf(b.state).lineTotal.isFinite, isTrue);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'accepts a line total one step under the limit',
        build: () => bloc,
        act: (b) => fill(b, '19999999999', '500000'),
        verify: (b) => expect(_dataOf(b.state).isValid, isTrue),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'refuses a line total of exactly the limit',
        build: () => bloc,
        act: (b) => fill(b, '20000000000', '500000'),
        verify: (b) {
          expect(_dataOf(b.state).isValid, isFalse);
          expect(
            _dataOf(b.state).fieldErrors[MaterialFormField.quantity],
            MaterialFieldError.quantityTooLarge,
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'flags the quantity when the waste pushes the total past the limit',
        build: () => bloc,
        act: (b) {
          fill(b, '19999999999', '500000');
          b.add(const MaterialWasteUpdated('1'));
        },
        verify: (b) => expect(
          _dataOf(b.state).fieldErrors[MaterialFormField.quantity],
          MaterialFieldError.quantityTooLarge,
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'flags the quantity when quantity times rate cannot be stored',
        build: () => bloc,
        act: (b) => fill(b, '20000000000', '999999.99'),
        verify: (b) {
          expect(_dataOf(b.state).isValid, isFalse);
          expect(
            _dataOf(b.state).fieldErrors[MaterialFormField.quantity],
            MaterialFieldError.quantityTooLarge,
          );
          expect(
            _dataOf(b.state).blocker,
            const MaterialFormBlocker(
              MaterialFormField.quantity,
              MaterialBlockerKind.invalid,
            ),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the largest allowed quantity and rate from overflowing the '
        'total',
        build: () => bloc,
        act: (b) => fill(b, '99999999999999', '999999.99'),
        verify: (b) {
          expect(_dataOf(b.state).isValid, isFalse);
          expect(_dataOf(b.state).lineTotal, greaterThan(9.9e19));
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'saves nothing when the total cannot be stored',
        build: () => bloc,
        act: (b) {
          fill(b, '20000000000', '999999.99');
          b.add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
        },
        verify: (b) {
          expect(b.state, isA<MaterialCostFormEditing>());
          expect(database.executeCalls, isEmpty);
        },
      );
    });

    group('unsaved changes', () {
      bool hasChanges(MaterialCostFormBloc b) =>
          _dataOf(b.state).hasUnsavedChanges;

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'are none until something is typed',
        build: () => bloc,
        act: (b) => b.add(_started),
        verify: (b) => expect(b.state.data.hasUnsavedChanges, isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'are none while the name is only spaces',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialCostItemTypeChanged('   ')),
        verify: (b) => expect(hasChanges(b), isFalse),
      );

      for (final event in <MaterialCostFormEvent>[
        const MaterialCostItemTypeChanged('Paint'),
        const MaterialQuantityUpdated('3'),
        const MaterialUnitSelected(Unit.liters),
        const MaterialRateUpdated('5'),
        const MaterialWasteUpdated('15'),
        const MaterialNoteUpdated('Bedroom walls'),
      ]) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'appear when ${event.runtimeType} changes a field',
          build: () => bloc,
          act: (b) => b
            ..add(_started)
            ..add(event),
          verify: (b) => expect(hasChanges(b), isTrue),
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'disappear when a typed value is cleared again',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialCostItemTypeChanged('Paint'))
          ..add(const MaterialCostItemTypeChanged('')),
        verify: (b) => expect(hasChanges(b), isFalse),
      );

      test('disappear when the name is cleared and its remembered unit goes '
          'with it', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialCostItemTypeChanged('Paint'))
            ..add(const MaterialCostItemTypeChanged(''));
          settle();

          expect(_dataOf(b.state).unit, isNull);
          expect(hasChanges(b), isFalse);
        });
      });

      test('stay when a picked unit is left after the name is cleared, since '
          'the unit is still on screen', () {
        inFakeTime((b, settle) {
          rememberNow(settle, 'Paint', Unit.gallons);
          b.add(_started);
          settle();
          b
            ..add(const MaterialCostItemTypeChanged('Paint'))
            ..add(const MaterialUnitSelected(Unit.gallons))
            ..add(const MaterialCostItemTypeChanged(''));
          settle();

          expect(_dataOf(b.state).unit, Unit.gallons);
          expect(hasChanges(b), isTrue);
        });
      });
    });

    group('waste and note', () {
      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'open at the suggested 10% waste with no note',
        build: () => bloc,
        act: (b) => b.add(const MaterialCostItemTypeChanged('Paint')),
        verify: (b) {
          expect(_dataOf(b.state).wastePercent, 10);
          expect(_dataOf(b.state).isWasteSuggested, isTrue);
          expect(_dataOf(b.state).note, isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'no longer hold the suggestion once another waste is typed',
        build: () => bloc,
        act: (b) => b.add(const MaterialWasteUpdated('15')),
        verify: (b) => expect(_dataOf(b.state).isWasteSuggested, isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'count a waste put back to 10% as unchanged',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialWasteUpdated('15'))
          ..add(const MaterialWasteUpdated('10')),
        verify: (b) {
          expect(_dataOf(b.state).isWasteSuggested, isTrue);
          expect(_dataOf(b.state).hasUnsavedChanges, isFalse);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keep a typed 0 waste apart from an empty one',
        build: () => bloc,
        act: (b) => b.add(const MaterialWasteUpdated('0')),
        verify: (b) => expect(_dataOf(b.state).wastePercent, 0),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'empty the waste when its text is cleared',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialWasteUpdated('15'))
          ..add(const MaterialWasteUpdated('')),
        verify: (b) => expect(_dataOf(b.state).wastePercent, isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'accept a waste of 100',
        build: () => bloc,
        act: (b) => b.add(const MaterialWasteUpdated('100')),
        verify: (b) => expect(_dataOf(b.state).wastePercent, 100),
      );

      for (final waste in ['100.1', '-1']) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'ignore a waste of $waste and keep the last one',
          build: () => bloc,
          act: (b) => b
            ..add(const MaterialWasteUpdated('15'))
            ..add(MaterialWasteUpdated(waste)),
          verify: (b) => expect(_dataOf(b.state).wastePercent, 15),
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'never block Add when the waste is empty',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Paint'))
          ..add(const MaterialQuantityUpdated('3'))
          ..add(const MaterialUnitSelected(Unit.gallons))
          ..add(const MaterialRateUpdated('52'))
          ..add(const MaterialWasteUpdated('')),
        verify: (b) => expect(_dataOf(b.state).isValid, isTrue),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'empty a note that is only spaces',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialNoteUpdated('Walls'))
          ..add(const MaterialNoteUpdated('   ')),
        verify: (b) => expect(_dataOf(b.state).note, isNull),
      );
    });

    group('material name', () {
      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the name as typed',
        build: () => bloc,
        act: (b) => b.add(const MaterialCostItemTypeChanged('Concrete')),
        verify: (b) => expect(_dataOf(b.state).itemName, 'Concrete'),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'treats a blank name as missing, not as an error',
        build: () => bloc,
        act: (b) => b.add(const MaterialCostItemTypeChanged('   ')),
        verify: (b) {
          final data = _dataOf(b.state);
          expect(data.isItemNameValid, isFalse);
          expect(data.fieldErrors, isEmpty);
          expect(
            data.blocker,
            const MaterialFormBlocker(
              MaterialFormField.itemName,
              MaterialBlockerKind.missing,
            ),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'accepts a name longer than 80 characters',
        build: () => bloc,
        act: (b) => b.add(MaterialCostItemTypeChanged('a' * 120)),
        verify: (b) {
          expect(_dataOf(b.state).itemName.length, 120);
          expect(_dataOf(b.state).isItemNameValid, isTrue);
        },
      );
    });

    group('quantity', () {
      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'reads a positive quantity',
        build: () => bloc,
        act: (b) => b.add(const MaterialQuantityUpdated('2.5')),
        verify: (b) {
          expect(_dataOf(b.state).quantity, 2.5);
          expect(_dataOf(b.state).fieldErrors, isEmpty);
        },
      );

      for (final entry in {'0': 0.0, '-3': -3.0}.entries) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'flags a quantity of ${entry.key} as not positive',
          build: () => bloc,
          act: (b) => b.add(MaterialQuantityUpdated(entry.key)),
          verify: (b) {
            expect(
              _dataOf(b.state).fieldErrors[MaterialFormField.quantity],
              MaterialFieldError.quantityNotPositive,
            );
            expect(_dataOf(b.state).quantity, entry.value);
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'flags NaN as not positive',
        build: () => bloc,
        act: (b) => b.add(const MaterialQuantityUpdated('NaN')),
        verify: (b) => expect(
          _dataOf(b.state).fieldErrors[MaterialFormField.quantity],
          MaterialFieldError.quantityNotPositive,
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'flags Infinity as not positive',
        build: () => bloc,
        act: (b) => b.add(const MaterialQuantityUpdated('Infinity')),
        verify: (b) => expect(
          _dataOf(b.state).fieldErrors[MaterialFormField.quantity],
          MaterialFieldError.quantityNotPositive,
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'accepts a quantity just under what the column holds',
        build: () => bloc,
        act: (b) => b.add(const MaterialQuantityUpdated('99999999999999')),
        verify: (b) => expect(_dataOf(b.state).fieldErrors, isEmpty),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'flags a quantity the column cannot hold',
        build: () => bloc,
        act: (b) => b.add(const MaterialQuantityUpdated('100000000000000')),
        verify: (b) => expect(
          _dataOf(b.state).fieldErrors[MaterialFormField.quantity],
          MaterialFieldError.quantityTooLarge,
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'treats an empty quantity as missing',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialQuantityUpdated('4'))
          ..add(const MaterialQuantityUpdated('')),
        verify: (b) {
          expect(_dataOf(b.state).quantity, isNull);
          expect(_dataOf(b.state).fieldErrors, isEmpty);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'treats an unreadable quantity as missing',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialQuantityUpdated('4'))
          ..add(const MaterialQuantityUpdated('1.2.3')),
        verify: (b) {
          expect(_dataOf(b.state).quantity, isNull);
          expect(_dataOf(b.state).fieldErrors, isEmpty);
          expect(_dataOf(b.state).isValid, isFalse);
        },
      );
    });

    group('rate', () {
      for (final text in ['0.01', '52', '999999.99']) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'accepts a rate of $text',
          build: () => bloc,
          act: (b) => b.add(MaterialRateUpdated(text)),
          verify: (b) {
            expect(_dataOf(b.state).rate, double.parse(text));
            expect(_dataOf(b.state).fieldErrors, isEmpty);
          },
        );
      }

      for (final text in ['0', '0.009', '1000000', '999999.995', '-1', 'NaN']) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'flags a rate of $text as out of range',
          build: () => bloc,
          act: (b) => b.add(MaterialRateUpdated(text)),
          verify: (b) => expect(
            _dataOf(b.state).fieldErrors[MaterialFormField.rate],
            MaterialFieldError.rateOutOfRange,
          ),
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'marks a typed rate as the user\'s own but not confirmed',
        build: () => bloc,
        act: (b) => b.add(const MaterialRateUpdated('52')),
        verify: (b) =>
            expect(_dataOf(b.state).rateStatus, RateStatus.ownRateUnconfirmed),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'returns to missing when the rate is cleared',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialRateUpdated('52'))
          ..add(const MaterialRateUpdated('')),
        verify: (b) {
          expect(_dataOf(b.state).rate, isNull);
          expect(_dataOf(b.state).rateStatus, RateStatus.missing);
        },
      );
    });

    group('Add enablement', () {
      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'stays disabled until name, quantity, unit and rate are all set',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(const MaterialQuantityUpdated('2'))
          ..add(const MaterialRateUpdated('52')),
        verify: (b) {
          expect(_dataOf(b.state).isValid, isFalse);
          expect(
            _dataOf(b.state).blocker,
            const MaterialFormBlocker(
              MaterialFormField.unit,
              MaterialBlockerKind.missing,
            ),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'enables the instant the fourth value arrives',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(const MaterialQuantityUpdated('2'))
          ..add(const MaterialRateUpdated('52'))
          ..add(const MaterialUnitSelected(Unit.liters)),
        expect: () => [
          isA<MaterialCostFormEditing>().having(
            (s) => s.data.isValid,
            'isValid',
            false,
          ),
          isA<MaterialCostFormEditing>().having(
            (s) => s.data.isValid,
            'isValid',
            false,
          ),
          isA<MaterialCostFormEditing>().having(
            (s) => s.data.isValid,
            'isValid',
            false,
          ),
          isA<MaterialCostFormEditing>()
              .having((s) => s.data.isValid, 'isValid', true)
              .having((s) => s.data.blocker, 'blocker', isNull),
        ],
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'disables again when a valid value becomes invalid',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(const MaterialQuantityUpdated('2'))
          ..add(const MaterialRateUpdated('52'))
          ..add(const MaterialUnitSelected(Unit.liters))
          ..add(const MaterialQuantityUpdated('0')),
        verify: (b) => expect(_dataOf(b.state).isValid, isFalse),
      );

      final allFields = <MaterialFormField, MaterialCostFormEvent>{
        MaterialFormField.itemName: const MaterialCostItemTypeChanged('Paint'),
        MaterialFormField.quantity: const MaterialQuantityUpdated('2'),
        MaterialFormField.unit: const MaterialUnitSelected(Unit.liters),
        MaterialFormField.rate: const MaterialRateUpdated('52'),
      };
      for (final missing in allFields.keys) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'stays disabled when only the ${missing.name} is missing',
          build: () => bloc,
          act: (b) {
            for (final entry in allFields.entries) {
              if (entry.key != missing) b.add(entry.value);
            }
          },
          verify: (b) {
            expect(_dataOf(b.state).isValid, isFalse);
            expect(
              _dataOf(b.state).blocker,
              MaterialFormBlocker(missing, MaterialBlockerKind.missing),
            );
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'reports the first missing field reading top to bottom',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialRateUpdated('52'))
          ..add(const MaterialUnitSelected(Unit.liters)),
        verify: (b) => expect(
          _dataOf(b.state).blocker,
          const MaterialFormBlocker(
            MaterialFormField.itemName,
            MaterialBlockerKind.missing,
          ),
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'names the unit before the rate when both are empty',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(const MaterialQuantityUpdated('2')),
        verify: (b) => expect(
          _dataOf(b.state).blocker,
          const MaterialFormBlocker(
            MaterialFormField.unit,
            MaterialBlockerKind.missing,
          ),
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'names the unit before an invalid rate',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(const MaterialQuantityUpdated('2'))
          ..add(const MaterialRateUpdated('1000000')),
        verify: (b) => expect(
          _dataOf(b.state).blocker,
          const MaterialFormBlocker(
            MaterialFormField.unit,
            MaterialBlockerKind.missing,
          ),
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'reports an invalid value as invalid, not missing',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(const MaterialQuantityUpdated('0')),
        verify: (b) => expect(
          _dataOf(b.state).blocker,
          const MaterialFormBlocker(
            MaterialFormField.quantity,
            MaterialBlockerKind.invalid,
          ),
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'names an invalid rate when everything else is set',
        build: () => bloc,
        act: (b) => b
          ..add(const MaterialCostItemTypeChanged('Interior paint'))
          ..add(const MaterialQuantityUpdated('2'))
          ..add(const MaterialUnitSelected(Unit.liters))
          ..add(const MaterialRateUpdated('1000000')),
        verify: (b) => expect(
          _dataOf(b.state).blocker,
          const MaterialFormBlocker(
            MaterialFormField.rate,
            MaterialBlockerKind.invalid,
          ),
        ),
      );
    });

    group('unfinished line', () {
      const filledEvents = <MaterialCostFormEvent>[
        _started,
        MaterialCostItemTypeChanged('Interior paint'),
        MaterialQuantityUpdated('7'),
        MaterialUnitSelected(Unit.liters),
        MaterialRateUpdated('2.55'),
      ];
      late UnfinishedCostLine earlierLine;

      setUp(() {
        earlierLine = UnfinishedCostLine(
          category: CostItemType.equipment,
          estimateId: 'estimate-9',
          itemName: 'Excavator',
          updatedAt: Modular.get<Clock>().now(),
        );
      });

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps what was typed after every change',
        build: () => bloc,
        act: (b) => filledEvents.forEach(b.add),
        verify: (_) async {
          expect(
            await unfinishedLines.read(),
            isA<UnfinishedCostLine>()
                .having((l) => l.category, 'category', CostItemType.material)
                .having((l) => l.estimateId, 'estimateId', 'estimate-1')
                .having((l) => l.itemName, 'itemName', 'Interior paint')
                .having((l) => l.quantity, 'quantity', 7)
                .having((l) => l.unit, 'unit', Unit.liters)
                .having((l) => l.rate, 'rate', 2.55)
                .having((l) => l.isChangeToSavedLine, 'saved line', isFalse),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the Sample rate tag and the attached price of a picked rate',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialCostItemTypeChanged('Plywood 3/4 in'))
          ..add(
            const MaterialSampleRatePicked(
              itemName: 'Plywood 3/4 in',
              rate: 42.5,
              unit: Unit.sheets,
              measureUnit: Unit.squareFeet,
            ),
          ),
        verify: (_) async {
          expect(
            await unfinishedLines.read(),
            isA<UnfinishedCostLine>()
                .having((l) => l.rate, 'rate', 42.5)
                .having(
                  (l) => l.rateStatus,
                  'rateStatus',
                  RateStatus.sampleRateUnverified,
                )
                .having(
                  (l) => l.attachedBuyUnit,
                  'attachedBuyUnit',
                  Unit.sheets,
                )
                .having(
                  (l) => l.attachedMeasureUnit,
                  'attachedMeasureUnit',
                  Unit.squareFeet,
                ),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the typed waste',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialWasteUpdated('15')),
        verify: (_) async {
          expect(
            await unfinishedLines.read(),
            isA<UnfinishedCostLine>().having(
              (l) => l.wastePercent,
              'wastePercent',
              15,
            ),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the typed note',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialNoteUpdated('Bedroom walls only')),
        verify: (_) async {
          expect(
            await unfinishedLines.read(),
            isA<UnfinishedCostLine>().having(
              (l) => l.note,
              'note',
              'Bedroom walls only',
            ),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps a half-typed line with only a name',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialCostItemTypeChanged('Pri')),
        verify: (_) async {
          expect(
            await unfinishedLines.read(),
            isA<UnfinishedCostLine>()
                .having((l) => l.itemName, 'itemName', 'Pri')
                .having((l) => l.quantity, 'quantity', isNull),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps nothing for a form opened and never changed',
        setUp: () => unfinishedLines.save(earlierLine),
        build: () => bloc,
        act: (b) => b.add(_started),
        verify: (_) async => expect(await unfinishedLines.read(), earlierLine),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps nothing while the form is still opening with a remembered unit',
        setUp: () async {
          await remember('Interior paint', Unit.gallons);
          await unfinishedLines.save(earlierLine);
        },
        build: () => bloc,
        act: (b) async {
          b
            ..add(const MaterialCostItemTypeChanged('Interior paint'))
            ..add(_started);
          await b.stream.firstWhere((s) => s.data.unit == Unit.gallons);
        },
        verify: (_) async => expect(await unfinishedLines.read(), earlierLine),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'removes the line when the form is changed back to how it opened',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialCostItemTypeChanged('Paint'))
          ..add(const MaterialCostItemTypeChanged('')),
        verify: (_) async => expect(await unfinishedLines.read(), isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'removes the line once it is added to the estimate',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
        },
        verify: (b) async {
          expect(b.state, isA<MaterialCostFormSuccess>());
          expect(await unfinishedLines.read(), isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the line when adding it fails',
        setUp: () => database.executeError = StateError('disk full'),
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
        },
        verify: (b) async {
          expect(b.state, isA<MaterialCostFormFailure>());
          expect(
            await unfinishedLines.read(),
            isA<UnfinishedCostLine>().having(
              (l) => l.itemName,
              'itemName',
              'Interior paint',
            ),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'removes the line when it is discarded',
        build: () => bloc,
        act: (b) {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormDiscarded());
        },
        verify: (_) async => expect(await unfinishedLines.read(), isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'removes the line when it is discarded after adding it failed',
        setUp: () => database.executeError = StateError('disk full'),
        build: () => bloc,
        act: (b) async {
          filledEvents.forEach(b.add);
          b.add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
          await b.stream.firstWhere((s) => s is MaterialCostFormFailure);
          b.add(const MaterialCostFormDiscarded());
        },
        verify: (_) async => expect(await unfinishedLines.read(), isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'leaves an earlier line alone when an unchanged form is discarded',
        setUp: () => unfinishedLines.save(earlierLine),
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(const MaterialCostFormDiscarded()),
        verify: (_) async => expect(await unfinishedLines.read(), earlierLine),
      );
    });

    group('opened on an unfinished line', () {
      final savedLine = MaterialCostItem(
        id: 'line-7',
        estimateId: 'estimate-1',
        itemName: 'Interior paint',
        calculation: const {},
        itemTotalCost: 624,
        createdAt: DateTime.utc(2026, 11, 1),
        updatedAt: DateTime.utc(2026, 11, 1),
        currency: 'USD',
        unitPrice: const Money(amount: 52),
        quantity: const Quantity(value: 12, unit: Unit.gallons),
        rateStatus: RateStatus.ownRateConfirmed,
        quantityProvenance: QuantityProvenance.manual,
      );
      late DateTime twoDaysAgo;

      UnfinishedCostLine typedLine({
        String? costItemId,
        double quantity = 3,
        DateTime? updatedAt,
      }) => UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: 'estimate-1',
        costItemId: costItemId,
        itemName: 'Interior paint',
        quantity: quantity,
        unit: Unit.gallons,
        rate: 52,
        rateStatus: RateStatus.sampleRateUnverified,
        attachedBuyUnit: Unit.gallons,
        wastePercent: 15,
        note: 'Two coats',
        updatedAt: _nowUnless(updatedAt),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'fills the form as it was left and counts it as changed',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(MaterialCostFormResumed(typedLine())),
        verify: (b) {
          final data = b.state.data;
          expect(data.itemName, 'Interior paint');
          expect(data.quantity, 3);
          expect(data.unit, Unit.gallons);
          expect(data.rate, 52);
          expect(data.rateStatus, RateStatus.sampleRateUnverified);
          expect(
            data.attachedPrice,
            const AttachedPrice(buyUnit: Unit.gallons),
          );
          expect(data.wastePercent, 15);
          expect(data.note, 'Two coats');
          expect(data.editedItem, isNull);
          expect(data.hasUnsavedChanges, isTrue);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'stays changed when the form finishes opening after the line is '
        'filled in, so typing the same value back keeps the line',
        build: () => bloc,
        act: (b) async {
          b
            ..add(MaterialCostFormResumed(typedLine()))
            ..add(_started);
          await b.stream.firstWhere((s) => s.data.hasUnsavedChanges);
          await b.startFinished;
          b
            ..add(const MaterialCostItemTypeChanged('Primer'))
            ..add(const MaterialCostItemTypeChanged('Interior paint'));
        },
        verify: (b) async {
          expect(b.state.data.hasUnsavedChanges, isTrue);
          expect(
            await unfinishedLines.read(),
            isA<UnfinishedCostLine>().having(
              (l) => l.itemName,
              'itemName',
              'Interior paint',
            ),
          );
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'does not save the line again on opening, so its 7 days still run '
        'from the last change',
        setUp: () {
          twoDaysAgo = Modular.get<Clock>().now().subtract(
            const Duration(days: 2),
          );
          return unfinishedLines.save(typedLine(updatedAt: twoDaysAgo));
        },
        build: () => bloc,
        act: (b) async {
          final line = await unfinishedLines.read();
          b
            ..add(_started)
            ..add(MaterialCostFormResumed(line!));
        },
        verify: (_) async => expect(
          await unfinishedLines.read(),
          isA<UnfinishedCostLine>().having(
            (line) => line.updatedAt,
            'updatedAt',
            twoDaysAgo,
          ),
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'removes the line when it is discarded with nothing typed since',
        setUp: () => unfinishedLines.save(typedLine()),
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(MaterialCostFormResumed(typedLine()))
          ..add(const MaterialCostFormDiscarded()),
        verify: (_) async => expect(await unfinishedLines.read(), isNull),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'removes the line once it is added to the estimate',
        setUp: () => unfinishedLines.save(typedLine()),
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(MaterialCostFormResumed(typedLine()))
          ..add(const MaterialCostFormSubmitted(estimateId: 'estimate-1')),
        verify: (b) async {
          expect(b.state, isA<MaterialCostFormSuccess>());
          expect(await unfinishedLines.read(), isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'opens a change to a saved line as an edit of that line',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(
            MaterialCostFormResumed(
              typedLine(costItemId: 'line-7'),
              savedItem: savedLine,
            ),
          ),
        verify: (b) {
          expect(b.state.data.editedItem, savedLine);
          expect(b.state.data.quantity, 3);
          expect(b.state.data.hasUnsavedChanges, isTrue);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'removes a change once it is typed back to the saved line',
        setUp: () => unfinishedLines.save(typedLine(costItemId: 'line-7')),
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(
            MaterialCostFormResumed(
              typedLine(costItemId: 'line-7', quantity: 12),
              savedItem: savedLine,
            ),
          )
          ..add(const MaterialRateUpdated('52'))
          ..add(const MaterialWasteUpdated(''))
          ..add(const MaterialNoteUpdated('')),
        verify: (b) async {
          expect(b.state.data.hasUnsavedChanges, isFalse);
          expect(await unfinishedLines.read(), isNull);
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'opens a change that matches its saved line as not changed',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(
            MaterialCostFormResumed(
              UnfinishedCostLine(
                category: CostItemType.material,
                estimateId: 'estimate-1',
                costItemId: 'line-7',
                itemName: 'Interior paint',
                quantity: 12,
                unit: Unit.gallons,
                rate: 52,
                rateStatus: RateStatus.ownRateConfirmed,
                updatedAt: Modular.get<Clock>().now(),
              ),
              savedItem: savedLine,
            ),
          ),
        verify: (b) => expect(b.state.data.hasUnsavedChanges, isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps the unit of the line when the name changes before a number '
        'is typed',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(
            MaterialCostFormResumed(
              UnfinishedCostLine(
                category: CostItemType.material,
                estimateId: 'estimate-1',
                itemName: 'Interior paint',
                unit: Unit.gallons,
                updatedAt: Modular.get<Clock>().now(),
              ),
            ),
          )
          ..add(const MaterialCostItemTypeChanged('Exterior paint')),
        verify: (b) => expect(b.state.data.unit, Unit.gallons),
      );

      UnfinishedCostLine sampleLine({
        String itemName = 'Interior paint · ProClassic',
        RateStatus rateStatus = RateStatus.sampleRateUnverified,
        bool isFromSampleFile = true,
        String? typedSearchName = 'Interior paint',
      }) => UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: 'estimate-1',
        itemName: itemName,
        quantity: 3,
        unit: Unit.gallons,
        rate: 52,
        rateStatus: rateStatus,
        isFromSampleFile: isFromSampleFile,
        typedSearchName: typedSearchName,
        updatedAt: Modular.get<Clock>().now(),
      );

      for (final (how, rateStatus) in [
        ('picked as it is', RateStatus.sampleRateUnverified),
        ('typed over', RateStatus.ownRateUnconfirmed),
      ]) {
        blocTest<MaterialCostFormBloc, MaterialCostFormState>(
          'offers Save as my default on a resumed sample rate $how, found by '
          'the name typed before the pick',
          build: () => bloc,
          act: (b) => b
            ..add(_started)
            ..add(MaterialCostFormResumed(sampleLine(rateStatus: rateStatus))),
          verify: (b) {
            expect(b.state.data.offersSaveAsDefault, isTrue);
            expect(b.state.data.nameToFindRateBy, 'Interior paint');
          },
        );
      }

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'finds a resumed sample rate by the whole name when no name was typed '
        'before the pick',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(
            MaterialCostFormResumed(
              sampleLine(itemName: 'ProClassic', typedSearchName: null),
            ),
          ),
        verify: (b) {
          expect(b.state.data.offersSaveAsDefault, isTrue);
          expect(b.state.data.nameToFindRateBy, 'ProClassic');
        },
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'offers no Save as my default on a resumed rate already saved as the '
        'default',
        build: () => bloc,
        act: (b) => b
          ..add(_started)
          ..add(
            MaterialCostFormResumed(
              sampleLine(
                rateStatus: RateStatus.ownRateConfirmed,
                isFromSampleFile: false,
              ),
            ),
          ),
        verify: (b) => expect(b.state.data.offersSaveAsDefault, isFalse),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps a picked sample rate as from the sample file, with the name '
        'typed before the pick',
        build: () => bloc,
        act: (b) async {
          b.add(_started);
          await b.startFinished;
          b.add(
            const MaterialSampleRatePicked(
              itemName: 'Interior paint · ProClassic',
              rate: 52,
              unit: Unit.gallons,
              typedName: 'Interior paint',
            ),
          );
        },
        verify: (_) async => expect(
          await unfinishedLines.read(),
          isA<UnfinishedCostLine>()
              .having((l) => l.isFromSampleFile, 'isFromSampleFile', isTrue)
              .having(
                (l) => l.typedSearchName,
                'typedSearchName',
                'Interior paint',
              ),
        ),
      );

      blocTest<MaterialCostFormBloc, MaterialCostFormState>(
        'keeps a resumed sample rate as from the sample file once the name '
        'changes, and finds it by the new name',
        build: () => bloc,
        act: (b) async {
          b
            ..add(_started)
            ..add(MaterialCostFormResumed(sampleLine()));
          await b.startFinished;
          b.add(const MaterialCostItemTypeChanged('Exterior paint'));
        },
        verify: (b) async {
          expect(b.state.data.nameToFindRateBy, 'Exterior paint');
          expect(
            await unfinishedLines.read(),
            isA<UnfinishedCostLine>()
                .having((l) => l.isFromSampleFile, 'isFromSampleFile', isTrue)
                .having((l) => l.typedSearchName, 'typedSearchName', isNull),
          );
        },
      );
    });

    // TODO(CA-294): add submit event tests covering happy path, validation guard, and server errors
  });
}
