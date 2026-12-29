import 'package:construculator/features/calculator/data/repositories/calculator_rates_repository_impl.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/usecases/update_cost_rate_usecase.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late CalculatorRatesRepositoryImpl repository;
  late UpdateCostRateUseCase useCase;

  setUp(() async {
    // The real store under test; it holds the rates in memory.
    // ignore: no_direct_instantiation
    repository = CalculatorRatesRepositoryImpl();
    // ignore: no_direct_instantiation
    useCase = UpdateCostRateUseCase(repository: repository);
    for (final (unit, dollars) in const [
      (RateUnit.squareFoot, 12.3),
      (RateUnit.cubicYard, 150.0),
      (RateUnit.sheet, 14.5),
    ]) {
      await repository.updateRate(StoredRate(unit: unit, dollars: dollars));
    }
  });

  tearDown(() => repository.dispose());

  group('UpdateCostRateUseCase', () {
    test('rewrites the rate of the unit in the store and answers it as '
        'stored; the other units keep theirs (rule 4.7; '
        'row 234)', () async {
      final answer = await useCase(unit: RateUnit.squareFoot, dollars: 15);

      expect(
        answer.fold((_) => null, (stored) => stored),
        const StoredRate(unit: RateUnit.squareFoot, dollars: 15),
      );
      final rates = await repository.watchRates().first;
      expect(
        rates.firstWhere((r) => r.unit == RateUnit.squareFoot).dollars,
        15,
      );
      expect(
        rates.firstWhere((r) => r.unit == RateUnit.cubicYard).dollars,
        150,
      );
    });

    test('a rate of zero is stored as any other, and the unit named is the '
        'one rewritten', () async {
      await useCase(unit: RateUnit.sheet, dollars: 0);

      final rates = await repository.watchRates().first;
      expect(rates.firstWhere((r) => r.unit == RateUnit.sheet).dollars, 0);
      expect(
        rates.firstWhere((r) => r.unit == RateUnit.squareFoot).dollars,
        12.3,
      );
    });
  });
}
