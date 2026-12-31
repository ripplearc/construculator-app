import 'package:async/async.dart';
import 'package:construculator/features/calculator/data/repositories/calculator_rates_repository_impl.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late CalculatorRatesRepositoryImpl repository;

  setUp(() {
    // ignore: no_direct_instantiation
    repository = CalculatorRatesRepositoryImpl();
  });

  tearDown(() => repository.dispose());

  group('CalculatorRatesRepositoryImpl', () {
    test('holds no rate for a new account: the app never shows a made-up '
        'price (row 593)', () async {
      expect(await repository.watchRates().first, isEmpty);
    });

    test('a saved price is stored, and Update rewrites it in place; each '
        'next emission carries it (rows 234, 593 and 627)', () async {
      // ignore: no_direct_instantiation
      final rates = StreamQueue(repository.watchRates());
      expect(await rates.next, isEmpty);

      const saved = StoredRate(unit: RateUnit.squareFoot, dollars: 12.3);
      final answer = await repository.updateRate(saved);
      expect(await rates.next, [saved]);
      expect(answer.fold((_) => null, (stored) => stored), saved);

      const repriced = StoredRate(unit: RateUnit.squareFoot, dollars: 15);
      await repository.updateRate(repriced);
      expect(await rates.next, [repriced]);
      await rates.cancel();
    });

    test('the rates come in the unit\'s order, whichever was saved first, '
        'and a price of \$0 is one of them (row 529)', () async {
      for (final (unit, dollars) in const [
        (RateUnit.sheet, 14.5),
        (RateUnit.cubicYard, 0.0),
        (RateUnit.squareFoot, 12.3),
      ]) {
        await repository.updateRate(StoredRate(unit: unit, dollars: dollars));
      }

      expect(await repository.watchRates().first, const [
        StoredRate(unit: RateUnit.squareFoot, dollars: 12.3),
        StoredRate(unit: RateUnit.cubicYard, dollars: 0),
        StoredRate(unit: RateUnit.sheet, dollars: 14.5),
      ]);
    });

    test('a price saved as the user signs out answers as stored and throws '
        'nothing', () async {
      repository.dispose();

      final answer = await repository.updateRate(
        const StoredRate(unit: RateUnit.squareFoot, dollars: 15),
      );

      expect(
        answer.fold((_) => null, (stored) => stored),
        const StoredRate(unit: RateUnit.squareFoot, dollars: 15),
      );
    });

    test('a watch opened after a change shows the changed rate, and dispose '
        'ends every watch', () async {
      await repository.updateRate(
        const StoredRate(unit: RateUnit.sheet, dollars: 10),
      );

      final rates = repository.watchRates();
      final ended = expectLater(
        rates,
        emitsInOrder([
          contains(const StoredRate(unit: RateUnit.sheet, dollars: 10)),
          emitsDone,
        ]),
      );
      await expectLater(rates, emits(isA<List<StoredRate>>()));

      repository.dispose();
      await ended;
    });
  });
}
