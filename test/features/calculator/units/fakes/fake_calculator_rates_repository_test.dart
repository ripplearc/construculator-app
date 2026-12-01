import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/testing/fake_calculator_rates_repository.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeCalculatorRatesRepository repository;

  setUp(() {
    repository = FakeCalculatorRatesRepository.withEveryPriceSaved();
  });

  tearDown(() => repository.dispose());

  group('FakeCalculatorRatesRepository', () {
    test('starts empty, as the real store of a new account does, and keeps a '
        'saved price', () async {
      final fresh = FakeCalculatorRatesRepository();
      addTearDown(fresh.dispose);
      expect(await fresh.watchRates().first, isEmpty);

      const saved = StoredRate(unit: RateUnit.sheet, dollars: 14.5);
      await fresh.updateRate(saved);

      expect(await fresh.watchRates().first, [saved]);
    });

    test('with every price saved it holds one for each unit, in the unit\'s '
        'order, and Update rewrites one in place', () async {
      expect(
        await repository.watchRates().first,
        FakeCalculatorRatesRepository.everyPrice,
      );

      const repriced = StoredRate(unit: RateUnit.cubicYard, dollars: 160);
      final answer = await repository.updateRate(repriced);

      expect(answer.fold((_) => null, (stored) => stored), repriced);
      expect(repository.rates.map((r) => r.unit), RateUnit.values);
      expect(repository.rates, contains(repriced));
    });

    test('a set failure answers every write, and signed out a write is '
        'refused as nobody signed in', () async {
      const rate = StoredRate(unit: RateUnit.sheet, dollars: 1);
      const failure = CalculatorFailure(
        errorType: CalculatorErrorType.storageError,
      );
      repository.writeFailure = failure;
      final failed = await repository.updateRate(rate);
      expect(failed.fold((f) => f, (_) => null), failure);

      repository
        ..writeFailure = null
        ..signedIn = false;
      final refused = await repository.updateRate(rate);
      expect(
        refused.fold((f) => f, (_) => null),
        const CalculatorFailure(errorType: CalculatorErrorType.notSignedIn),
      );
      expect(repository.rates, FakeCalculatorRatesRepository.everyPrice);
    });

    test('dispose ends the watches', () async {
      final rates = repository.watchRates();
      final ended = expectLater(
        rates,
        emitsInOrder([FakeCalculatorRatesRepository.everyPrice, emitsDone]),
      );
      await expectLater(rates, emits(isNotEmpty));

      repository.dispose();

      await ended;
    });
  });
}
