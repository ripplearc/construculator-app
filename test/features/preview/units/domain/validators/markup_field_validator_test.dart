import 'package:construculator/features/preview/domain/validators/markup_field_validator.dart';
import 'package:flutter_test/flutter_test.dart';

MarkupFieldEdit type(
  String keys,
  MarkupFieldKind kind, {
  String start = '',
  bool replacesAll = false,
}) {
  var edit = MarkupFieldEdit(start);
  var replace = replacesAll;
  for (final key in keys.split('')) {
    edit = MarkupFieldValidator.insert(
      current: edit.text,
      key: key,
      kind: kind,
      replacesAll: replace,
    );
    replace = false;
  }
  return edit;
}

void main() {
  group('rate field', () {
    test('takes 999 and refuses the key that would make 9990', () {
      expect(type('999', MarkupFieldKind.percent).text, '999');
      final edit = type('9990', MarkupFieldKind.percent);
      expect(edit.text, '999');
      expect(edit.hint, MarkupFieldHint.rateTooLarge);
    });

    test('takes 999.0 and refuses 999.1 as past the limit', () {
      expect(type('999.0', MarkupFieldKind.percent).isAccepted, isTrue);
      final edit = type('999.1', MarkupFieldKind.percent);
      expect(edit.text, '999.');
      expect(edit.hint, MarkupFieldHint.rateTooLarge);
    });

    test('takes one decimal and refuses a second one', () {
      expect(type('12.5', MarkupFieldKind.percent).text, '12.5');
      final edit = type('12.55', MarkupFieldKind.percent);
      expect(edit.text, '12.5');
      expect(edit.hint, MarkupFieldHint.rateTooManyDecimals);
    });

    test('refuses a second dot', () {
      final edit = type('1..', MarkupFieldKind.percent);
      expect(edit.text, '1.');
      expect(edit.hint, MarkupFieldHint.rateTooManyDecimals);
    });

    test('takes 99.9 even though one more digit would pass 999', () {
      expect(type('99.9', MarkupFieldKind.percent).text, '99.9');
    });
  });

  group('amount field', () {
    test('takes 999999.99 and refuses the next digit', () {
      expect(type('999999.99', MarkupFieldKind.amount).text, '999999.99');
      final edit = type('9999999', MarkupFieldKind.amount);
      expect(edit.text, '999999');
      expect(edit.hint, MarkupFieldHint.amountTooLarge);
    });

    test('refuses 1000000 after 100000 and 0', () {
      final edit = type('1000000', MarkupFieldKind.amount);
      expect(edit.text, '100000');
      expect(edit.hint, MarkupFieldHint.amountTooLarge);
    });

    test('takes two decimals and refuses a third', () {
      expect(type('500.25', MarkupFieldKind.amount).text, '500.25');
      final edit = type('500.255', MarkupFieldKind.amount);
      expect(edit.text, '500.25');
      expect(edit.hint, MarkupFieldHint.amountTooManyDecimals);
    });

    test('refuses a second dot', () {
      final edit = type('5..', MarkupFieldKind.amount);
      expect(edit.hint, MarkupFieldHint.amountTooManyDecimals);
    });
  });

  group('first keys', () {
    test('a dot first gives 0.', () {
      expect(type('.', MarkupFieldKind.percent).text, '0.');
    });

    test('0 then 5 gives 5', () {
      expect(type('05', MarkupFieldKind.percent).text, '5');
    });

    test('0 then 0 stays 0', () {
      expect(type('00', MarkupFieldKind.amount).text, '0');
    });

    test('0.5 keeps its zero', () {
      expect(type('0.5', MarkupFieldKind.percent).text, '0.5');
    });

    test('a key on a selected value starts a new value', () {
      expect(
        type('8', MarkupFieldKind.percent, start: '15', replacesAll: true).text,
        '8',
      );
    });
  });

  group('delete and values', () {
    test('delete removes the last key and leaves an empty field empty', () {
      expect(MarkupFieldValidator.deleteLast('12.5'), '12.');
      expect(MarkupFieldValidator.deleteLast('7'), '');
      expect(MarkupFieldValidator.deleteLast(''), '');
    });

    test('percent tenths reads 15, 12.5 and 0.', () {
      expect(MarkupFieldValidator.percentTenths('15'), 150);
      expect(MarkupFieldValidator.percentTenths('12.5'), 125);
      expect(MarkupFieldValidator.percentTenths('0.'), 0);
      expect(MarkupFieldValidator.percentTenths(''), isNull);
    });

    test('amount cents reads 500, 500.2 and 500.25', () {
      expect(MarkupFieldValidator.amountCents('500'), 50000);
      expect(MarkupFieldValidator.amountCents('500.2'), 50020);
      expect(MarkupFieldValidator.amountCents('500.25'), 50025);
      expect(MarkupFieldValidator.amountCents(''), isNull);
    });
  });
}
