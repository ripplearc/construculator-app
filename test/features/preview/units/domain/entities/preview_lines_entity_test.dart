import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_lines_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const markupLine = MarkupLine(
    id: 'crew',
    category: MarkupCategory.labor,
    quantity: 16,
    unitPriceCents: 5200,
    costCents: 83200,
  );
  const quantityLine = QuantityLine(
    id: 'crew',
    category: MarkupCategory.labor,
    name: 'Crew',
    quantity: 16,
    unit: QuantityUnit.hours,
  );
  const none = PreviewLines(markupLines: [], quantityLines: []);

  test('PreviewLines are equal when both lists are equal', () {
    expect(
      const PreviewLines(
        markupLines: [markupLine],
        quantityLines: [quantityLine],
      ),
      const PreviewLines(
        markupLines: [markupLine],
        quantityLines: [quantityLine],
      ),
    );
    expect(
      const PreviewLines(markupLines: [markupLine], quantityLines: []),
      isNot(none),
    );
    expect(
      const PreviewLines(markupLines: [], quantityLines: [quantityLine]),
      isNot(none),
    );
  });
}
