import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_lines_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/testing/fake_preview_lines_repository.dart';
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
  const markupLine = MarkupLine(
    id: 'line-1',
    category: MarkupCategory.labor,
    quantity: 16,
    unitPriceCents: 5200,
    costCents: 83200,
  );
  late FakePreviewLinesRepository fake;

  setUp(() => fake = FakePreviewLinesRepository());

  test('reads the lines set for an estimate', () async {
    fake.setLines('e1', markupLines: [markupLine], quantityLines: [line]);

    expect(
      (await fake.getPreviewLines('e1')).getRightOrNull(),
      const PreviewLines(markupLines: [markupLine], quantityLines: [line]),
    );
  });

  test('reads no line for an estimate it does not know', () async {
    expect(
      (await fake.getPreviewLines('e2')).getRightOrNull(),
      const PreviewLines(markupLines: [], quantityLines: []),
    );
  });

  test('returns the failure it was given', () async {
    final failure = ServerFailure();
    fake.failure = failure;

    expect((await fake.getPreviewLines('e1')).getLeftOrNull(), failure);
  });

  test('reset forgets the lines and the failure', () async {
    fake
      ..setLines('e1', markupLines: [markupLine], quantityLines: [line])
      ..failure = ServerFailure()
      ..reset();

    expect(
      (await fake.getPreviewLines('e1')).getRightOrNull(),
      const PreviewLines(markupLines: [], quantityLines: []),
    );
  });
}
