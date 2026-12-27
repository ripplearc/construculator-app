import 'package:construculator/features/preview/data/repositories/markup_lines_repository_impl.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/testing/fake_preview_lines_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const line = MarkupLine(
    id: 'drywall',
    category: MarkupCategory.material,
    quantity: 14.575,
    unitPriceCents: 1450,
    costCents: 21134,
  );
  late FakePreviewLinesRepository previewLines;
  late MarkupLinesRepositoryImpl repository;

  setUp(() {
    previewLines = FakePreviewLinesRepository();
    repository = MarkupLinesRepositoryImpl(previewLines);
  });

  group('MarkupLinesRepositoryImpl', () {
    test('reads the markup lines Preview prices', () async {
      previewLines.setLines('estimate-1', markupLines: const [line]);

      final result = await repository.getMarkupLines('estimate-1');

      expect(result.getRightOrNull(), const [line]);
    });

    test('returns the failure of the read', () async {
      final failure = ServerFailure();
      previewLines.failure = failure;

      final result = await repository.getMarkupLines('estimate-1');

      expect(result.getLeftOrNull(), failure);
    });
  });
}
