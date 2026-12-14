import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/testing/fake_quantity_lines_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const line = QuantityLine(
    id: 'line-1',
    category: MarkupCategory.labor,
    name: 'Crew',
    quantity: 16,
    unit: QuantityUnit.hours,
  );
  late FakeQuantityLinesRepository fake;

  setUp(() => fake = FakeQuantityLinesRepository());

  test('reads the lines set for an estimate', () async {
    fake.setLines('e1', [line]);

    expect((await fake.getQuantityLines('e1')).getRightOrNull(), [line]);
  });

  test('reads no line for an estimate it does not know', () async {
    expect((await fake.getQuantityLines('e2')).getRightOrNull(), isEmpty);
  });

  test('returns the failure it was given', () async {
    final failure = ServerFailure();
    fake.failure = failure;

    expect((await fake.getQuantityLines('e1')).getLeftOrNull(), failure);
  });

  test('reset forgets the lines and the failure', () async {
    fake
      ..setLines('e1', [line])
      ..failure = ServerFailure()
      ..reset();

    expect((await fake.getQuantityLines('e1')).getRightOrNull(), isEmpty);
  });
}
