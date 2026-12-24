import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  TapeOutcome pressKey(Tape tape, String key) => switch (key) {
    'SIN' => tape.pressTrigKey(TrigFunction.sine),
    'COS' => tape.pressTrigKey(TrigFunction.cosine),
    'TAN' => tape.pressTrigKey(TrigFunction.tangent),
    'ASIN' => tape.pressTrigKey(TrigFunction.arcsine),
    'ACOS' => tape.pressTrigKey(TrigFunction.arccosine),
    'ATAN' => tape.pressTrigKey(TrigFunction.arctangent),
    'ft' => tape.pressUnit(Unit.foot),
    'in' => tape.pressUnit(Unit.inch),
    'm' => tape.pressUnit(Unit.metre),
    'mm' => tape.pressUnit(Unit.millimetre),
    'kg' => tape.pressUnit(Unit.kilogram),
    '×' => tape.pressOperator(Operator.multiply),
    '−' => tape.pressOperator(Operator.subtract),
    '+' => tape.pressOperator(Operator.add),
    '÷' => tape.pressOperator(Operator.divide),
    '/' => tape.typeFraction(),
    '=' => tape.pressEquals(),
    '(' => tape.pressBracket(),
    _ when key.startsWith('[') => tape.pressFunctionKey(
      key.substring(1, key.length - 1),
      keyWantsUnit: !PlainNumberKeys.all.contains(
        key.substring(1, key.length - 1),
      ),
      readsDegrees: key == '[${PlainNumberKeys.pitch}]',
    ),
    _ => tape.typeDigit(key),
  };

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = changed(pressKey(current, key));
    }
    return current;
  }

  String result(TapeChip chip) {
    if (chip case ResultChip(:final key, :final value)) {
      return '$key ${formatter.format(value)}';
    }
    throw StateError('not a result: $chip');
  }

  String lastResult(Tape tape) => result(tape.chips.last);

  test('an angle too small for six decimals reads in words, and a true '
      'zero is 0.00° (rows 149 and 150)', () {
    final texts = {
      0.0000005: '0.000001°',
      0.0000004999: 'Under 0.000001°',
      0.0000003: 'Under 0.000001°',
      5.7e-10: 'Under 0.000001°',
      0.0: '0.00°',
      -0.0: '0.00°',
      -0.0000003: 'Below zero',
    };
    for (final MapEntry(key: degrees, value: text) in texts.entries) {
      expect(formatter.format(Angle(degrees)), text, reason: '$degrees');
    }
  });

  test('an angle that still reads 90.00° at six decimals reads "Over '
      '89.999999°", and 90° itself does not, with the noise of float math '
      'or without it', () {
    final texts = {
      89.9999994: '89.999999°',
      89.9999999: 'Over 89.999999°',
      90.0000001: 'Over 89.999999°',
      90.0: '90.00°',
      89.99999999999999: '90.00°',
      90.00000000000001: '90.00°',
      -90.0: '-90.00°',
      -89.9999999: '-90.00°',
    };
    for (final MapEntry(key: degrees, value: text) in texts.entries) {
      expect(formatter.format(Angle(degrees)), text, reason: '$degrees');
    }
  });

  test('typed decimals do not change the words of an angle', () {
    final six = TypedDecimals(6);
    expect(
      formatter.format(const Angle(0.0000003), typed: six),
      'Under 0.000001°',
    );
    expect(
      formatter.format(const Angle(89.9999999), typed: six),
      'Over 89.999999°',
    );
  });

  test('the number of an angle has no words, and is the text of every '
      'other angle', () {
    expect(formatter.formatAngleNumber(const Angle(0.0000003)), '0.00°');
    expect(formatter.formatAngleNumber(const Angle(89.9999999)), '90.00°');
    expect(formatter.formatAngleNumber(const Angle(89.99993)), '89.9999°');
    expect(formatter.formatAngleNumber(const Angle(1234.5)), '1234.50°');
    for (final (spelling, text) in [
      (AngleSpelling.degrees, '30.125°'),
      (AngleSpelling.grade, '30.13°'),
    ]) {
      expect(
        formatter.formatAngleNumber(
          const Angle(30.125),
          typed: TypedDecimals(3, spelling: spelling),
        ),
        text,
      );
    }
    expect(
      formatter.formatAngleNumber(
        const Angle(30.1254),
        typed: TypedDecimals(3),
      ),
      '30.125°',
    );
    expect(
      formatter.formatAngleNumber(
        const Angle(1000.5, spelling: AngleSpelling.degreesMinutesSeconds),
      ),
      '1000°30\'00"',
    );
  });

  test('a count too small for four decimals reads in words, and no count '
      'at all is 0.00 (row 106)', () {
    String count(double value) =>
        formatter.format(Scalar(value, padsDecimals: true));
    expect(count(0.00005), '0.0001');
    expect(count(0.00003), 'Under 0.0001');
    expect(count(0), '0.00');
  });

  test('a trig ratio too small for six decimals reads in words, and a '
      'true zero is 0 (row 99)', () {
    String ratio(double value) =>
        formatter.format(Scalar(value, decimals: TrigFunction.ratioDecimals));
    expect(ratio(0.0000005), '0.000001');
    expect(ratio(0.0000001745), 'Under 0.000001');
    expect(ratio(-0.0000001745), 'Below zero');
    expect(ratio(0), '0');
  });

  test('the thousands of a count are grouped, and those of an echoed one '
      'are not', () {
    const count = Scalar(12345.5, padsDecimals: true);
    expect(formatter.format(count), '12,345.50');
    expect(formatter.format(count, groupThousands: false), '12345.50');
  });

  test('row 99: a sine, an arcsine and an arccosine too close to 0 or 90° '
      'for six decimals read in words, and a true zero reads 0', () {
    for (final (keys, text) in const [
      ('0 . 0 0 0 0 1 SIN', 'Sine Under 0.000001'),
      ('1 8 0 SIN', 'Sine 0'),
      ('9 0 COS', 'Cosine 0'),
      ('0 . 0 0 0 0 0 0 0 0 1 ASIN', 'Arcsine Under 0.000001°'),
      ('0 . 0 0 0 0 0 0 0 0 1 ACOS', 'Arccosine Over 89.999999°'),
      ('0 ACOS', 'Arccosine 90.00°'),
      ('0 ASIN', 'Arcsine 0.00°'),
    ]) {
      expect(lastResult(press(const Tape(), keys)), text, reason: keys);
    }
  });
}
