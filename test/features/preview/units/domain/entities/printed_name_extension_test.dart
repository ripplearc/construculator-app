import 'package:construculator/features/preview/domain/entities/printed_name_extension.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('firstWord', () {
    test('is the first word of a full name', () {
      expect('Judy Smith'.firstWord, 'Judy');
    });

    test('is the whole of a one-word name', () {
      expect('Judy'.firstWord, 'Judy');
    });

    test('ignores spaces around and between words', () {
      expect('  Judy   Smith '.firstWord, 'Judy');
    });

    test('is null for a missing name', () {
      const String? missing = null;

      expect(missing.firstWord, isNull);
    });

    test('is null for a blank name', () {
      expect('   '.firstWord, isNull);
      expect(''.firstWord, isNull);
    });
  });
}
