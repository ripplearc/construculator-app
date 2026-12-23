import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeMarkupLinesRepository', () {
    late FakeMarkupLinesRepository repository;

    setUp(() => repository = FakeMarkupLinesRepository());

    Future<List<MarkupLine>> readLines() async {
      final result = await repository.getMarkupLines('estimate-1');
      return result.fold(
        (failure) => fail('expected lines, got $failure'),
        (lines) => lines,
      );
    }

    test('returns no lines before a test sets any', () async {
      expect(await readLines(), isEmpty);
    });

    test('returns the lines the test set', () async {
      final line = MarkupLine(
        id: 'line-1',
        category: MarkupCategory.values.first,
        quantity: 2.5,
        unitPriceCents: 3333,
      );
      repository.lines = [line];

      expect(await readLines(), [line]);
    });

    test('returns the set failure instead of the lines', () async {
      repository.failure = UnexpectedFailure();

      final result = await repository.getMarkupLines('estimate-1');

      expect(
        result.fold<Failure?>((failure) => failure, (_) => null),
        repository.failure,
      );
    });
  });
}
