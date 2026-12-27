import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PreviewReference', () {
    PreviewReference reference({
      int number = 1042,
      PreviewReferenceKind kind = PreviewReferenceKind.estimate,
    }) => PreviewReference(
      number: number,
      sentAt: DateTime.utc(2026, 12, 1),
      kind: kind,
    );

    test('is equal to a reference with the same number, date and kind', () {
      expect(reference(), reference());
    });

    test('differs by number and by kind', () {
      expect(reference(), isNot(reference(number: 1043)));
      expect(reference(), isNot(reference(kind: PreviewReferenceKind.scope)));
    });
  });

  group('PreviewPhoto', () {
    PreviewPhoto photo(String id) => PreviewPhoto(id: id);

    test('is told apart by its id', () {
      expect(photo('a'), photo('a'));
      expect(photo('a'), isNot(photo('b')));
    });
  });

  group('PreviewDocument', () {
    PreviewDocument document({String estimateName = 'Subfloor'}) =>
        PreviewDocument(
          estimateName: estimateName,
          showsValidUntil: true,
          showsTerms: true,
          priceList: null,
        );

    test('is equal to a document with the same content', () {
      expect(document(), document());
    });

    test('differs when the estimate name differs', () {
      expect(document(), isNot(document(estimateName: 'Roof')));
    });
  });
}
