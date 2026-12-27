import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/testing/fake_estimate_cost_lines_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const line = EstimateCostLine(
    id: 'line-1',
    category: CostLineCategory.material,
    name: 'Line',
    quantity: 1,
    unit: CostLineUnit.pieces,
    unitPriceCents: 100,
    costCents: 100,
  );
  late FakeEstimateCostLinesRepository fake;

  setUp(() => fake = FakeEstimateCostLinesRepository());

  test('reads the lines set for an estimate', () async {
    fake.setLines('a', [line]);

    final result = await fake.getCostLines('a');

    expect(result.getRightOrNull(), [line]);
  });

  test('reads no lines for an estimate it was not given', () async {
    final result = await fake.getCostLines('other');

    expect(result.getRightOrNull(), isEmpty);
  });

  test('returns the failure it was given', () async {
    final failure = ServerFailure();
    fake.failure = failure;

    final result = await fake.getCostLines('a');

    expect(result.getLeftOrNull(), failure);
  });

  test('counts the reads until it is reset', () async {
    await fake.getCostLines('a');
    await fake.getCostLines('b');
    expect(fake.readCount, 2);

    fake.reset();
    expect(fake.readCount, 0);
  });

  test('forgets its lines and failure on reset', () async {
    fake
      ..setLines('a', [line])
      ..failure = ServerFailure()
      ..reset();

    final result = await fake.getCostLines('a');

    expect(result.getRightOrNull(), isEmpty);
  });
}
