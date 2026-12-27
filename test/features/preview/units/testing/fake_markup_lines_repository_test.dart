import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const line = MarkupLine(
    id: 'line-1',
    category: MarkupCategory.material,
    quantity: 1,
    unitPriceCents: 100,
    costCents: 100,
  );
  late FakeMarkupLinesRepository fake;

  setUp(() => fake = FakeMarkupLinesRepository());

  test('reads the lines set for an estimate', () async {
    fake.setLines('a', [line]);

    final result = await fake.getMarkupLines('a');

    expect(result.getRightOrNull(), [line]);
  });

  test('reads no lines for an estimate it was not given', () async {
    final result = await fake.getMarkupLines('other');

    expect(result.getRightOrNull(), isEmpty);
  });

  test('returns the failure it was given', () async {
    final failure = ServerFailure();
    fake.failure = failure;

    final result = await fake.getMarkupLines('a');

    expect(result.getLeftOrNull(), failure);
  });

  test('forgets its lines and failure on reset', () async {
    fake
      ..setLines('a', [line])
      ..failure = ServerFailure()
      ..reset();

    final result = await fake.getMarkupLines('a');

    expect(result.getRightOrNull(), isEmpty);
  });
}
