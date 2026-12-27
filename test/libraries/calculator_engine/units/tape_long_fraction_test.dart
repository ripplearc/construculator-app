import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Tape type(Tape tape, String number) {
    var current = tape;
    for (final digit in number.split('')) {
      current = changed(current.typeDigit(digit));
    }
    return current;
  }

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = switch (key) {
        'ft' => changed(current.pressUnit(Unit.foot)),
        'in' => changed(current.pressUnit(Unit.inch)),
        'yd' => changed(current.pressUnit(Unit.yard)),
        'm' => changed(current.pressUnit(Unit.metre)),
        'cm' => changed(current.pressUnit(Unit.centimetre)),
        '+' => changed(current.pressOperator(Operator.add)),
        '−' => changed(current.pressOperator(Operator.subtract)),
        '×' => changed(current.pressOperator(Operator.multiply)),
        '÷' => changed(current.pressOperator(Operator.divide)),
        '%' => changed(current.pressPercent()),
        '/' => changed(current.typeFraction()),
        '=' => changed(current.pressEquals()),
        '()' => changed(current.pressBracket()),
        '⌫' => changed(current.backspace()),
        'COS' => changed(current.pressTrigKey(TrigFunction.cosine)),
        _ when key.startsWith('tap:') => changed(
          current.tapChip(int.parse(key.substring(4))),
        ),
        _ when key.startsWith('[') => changed(
          current.pressFunctionKey(key.substring(1, key.length - 1)),
        ),
        _ => type(current, key),
      };
    }
    return current;
  }

  String lastOf(Tape tape) => switch (tape.chips.last) {
    ResultChip(:final key, :final value) => '$key ${formatter.format(value)}',
    ErrorChip(:final error) => error.name,
    final chip => throw StateError('the tape ends on $chip'),
  };

  void expectAnswers(Map<String, String> answers) {
    for (final MapEntry(key: keys, value: answer) in answers.entries) {
      expect(lastOf(press(const Tape(), keys)), answer, reason: keys);
    }
  }

  group('Tape — a length whose exact fraction is too long to keep is rounded '
      'and kept, not Too large (Section 6, "Precision and storage")', () {
    test('the next step after a trig step answers in its own size', () {
      expectAnswers({
        '10 ft × COS 37 × 1.15 =': 'Calc 9ft 2-3/16in',
        '10 ft × COS 37 + 10 % =': 'Calc 8ft 9-7/16in',
        '8 ft × COS 18.4 + 27 ft =': 'Calc 34ft 7-1/16in',
        '3 ft × COS 30 + 3 m =': 'Calc 12ft 5-5/16in',
      });
    });

    test('typed numbers alone outgrow the fraction the same way, times, '
        'divided by, plus and minus', () {
      expectAnswers({
        '307.19 ÷ 8.62 × 3.14159265 × 96.36 ft =': 'Calc 10788ft 1-5/8in',
        '2.8439916 yd × 2652.892517 =': 'Calc 22634ft 4-15/16in',
        '12.03621 ft ÷ 8.5238084798 ÷ 7.819444 =': 'Calc 0ft 2-3/16in',
        '5 in 1 / 9999999 in + 1.2345678901 m =': 'Calc 4ft 5-5/8in',
        '5 in 1 / 9999999 in − 1.2345678901 m =': 'Calc -3ft 7-5/8in',
        '10 m ÷ 7.7777777 − 3.1234567 ft =': 'Calc 1ft 1-1/8in',
      });
    });

    test('a difference keeps its sign whichever side the long fraction is '
        'on', () {
      expectAnswers({
        '3 ft × COS 30 − 3 m =': 'Calc -7ft 2-15/16in',
        '1 ft × COS 30 × 1.15 − 3 m =': 'Calc -8ft 10-3/16in',
        '10 ft × COS 37 × 1.15 − 100 ft =': 'Calc -90ft 9-13/16in',
        '10 ft × COS 37 − 10 % =': 'Calc 7ft 2-1/4in',
      });
    });

    test('a sum and a difference whose fraction still fits stay as they '
        'were', () {
      expectAnswers({
        '10 ft ÷ 7.7777777 + 3.1234567 m =': 'Calc 11ft 6-3/8in',
        '10 ft ÷ 7.7777777 − 3.1234567 m =': 'Calc -8ft 11-9/16in',
      });
    });

    test('a metric length keeps its unit', () {
      expectAnswers({
        '10 m × COS 37 × 1.15 =': 'Calc 9.18m',
        '12.03621 m ÷ 8.5238084798 ÷ 7.819444 =': 'Calc 0.18m',
      });
    });

    test('a bracket is worth the kept length on either side of a step', () {
      expectAnswers({
        '() 5 in 1 / 9999999 in + 1.2345678901 m () × 2 =':
            'Calc 8ft 11-3/16in',
        '2 × () 5 in 1 / 9999999 in + 1.2345678901 m () =':
            'Calc 8ft 11-3/16in',
      });
    });

    test('the step after it goes on from the unrounded length: taking the '
        'same length away leaves 0, and a second length makes an area', () {
      expectAnswers({
        '5 in 1 / 9999999 in + 1.2345678901 m − 1.2345678901 m '
                '− 5 in 1 / 9999999 in =':
            'Calc 0ft 0in',
        '10 ft × COS 37 × 1.15 ÷ 1.15 =': 'Calc 7ft 11-13/16in',
        '10 ft × COS 37 × 1.15 × 2 ft =': 'Calc 18.37ft²',
      });
    });

    test('a unit key writes the answer in that unit', () {
      const keys = '307.19 ÷ 8.62 × 3.14159265 × 96.36 ft =';
      expect(lastOf(press(const Tape(), '$keys m')), 'Calc 3,288.22m');
      expect(lastOf(press(const Tape(), '$keys yd')), 'Calc 3,596.05yd');
    });

    test('⌫ takes the answer off and = lands it again', () {
      final landed = press(const Tape(), '10 ft × COS 37 × 1.15 =');
      final reopened = press(landed, '⌫');
      expect(reopened.chips.last, isA<ValueChip>());
      expect(lastOf(press(reopened, '=')), 'Calc 9ft 2-3/16in');
    });

    test('an edit of an earlier chip recomputes to the kept length', () {
      final edited = press(
        const Tape(),
        '10 ft × COS 37 × 1.15 = tap:0 ⌫ ⌫ 2 ft =',
      );
      expect(lastOf(edited), 'Calc 11ft 0-1/4in');
    });

    test('the perimeter of an inch side and a metre side is offered, and the '
        'wall area once there is a height', () {
      const sides = '[Length] 5 in 1 / 9999999 in [Width] 1.2345678901 m';
      String offered(String keys, String key) => formatter.format(
        const DeterministicRules()
            .answersFor(press(const Tape(), keys).namedValues)
            .firstWhere((answer) => answer.key == key)
            .value,
      );
      expect(offered(sides, DeterministicRules.perimeterKey), '8.93ft');
      expect(
        offered('$sides [Height] 8 ft', DeterministicRules.wallAreaKey),
        '71.47ft²',
      );
    });

    test('a compound typed to the last digit is a value the tape works '
        'with', () {
      expectAnswers({
        '8 ft 1.23456789012341 in + 1 ft =': 'Calc 9ft 1-1/4in',
        '8 ft 1.23456789012341 in × 2 =': 'Calc 16ft 2-1/2in',
      });
    });

    test('a length that shrinks step by step is Too small and never Too '
        'large: 1in ÷ 9999999 four times (Section 5.3, "Too small")', () {
      expectAnswers({
        '1 in ÷ 9999999 ÷ 9999999 ÷ 9999999 ÷ 9999999 =':
            CalculationError.tooSmall.name,
      });
    });
  });

  group('Tape — a length really above 19,999,999.99 in feet moves to yards, '
      'and one above it in yards is Too large (CA-1571; Section 5.3)', () {
    test('and just under it the same steps answer in feet, by ×, + and −', () {
      final tooLarge = CalculationError.outOfRange.name;
      expectAnswers({
        '19999999.99 ft ÷ 7.7777777 × 7.654321 =': 'Calc 19682539ft 10-13/16in',
        '19999999.99 ft ÷ 7.7777777 × 7.854321 =': 'Calc 6,732,275.21yd',
        '19999999.99 yd ÷ 7.7777777 × 7.854321 =': tooLarge,
        '19999999.99 ft ÷ 7.7777777 + 1.12345678 m =': 'Calc 2571432ft 3-3/8in',
        '19999999.99 ft ÷ 7.7777777 + 17654321.12 ft =': 'Calc 6,741,916.57yd',
        '19999999.99 yd ÷ 7.7777777 + 17654321.12 yd =': tooLarge,
        '0.1 in ÷ 7.7777777 − 6095999.12 m =': 'Calc -19999997ft 1-5/16in',
        '0.1 in ÷ 7.7777777 − 6096012.12 m =': 'Calc -6,666,679.92yd',
        '0.1 in ÷ 7.7777777 − 19999999 m =': tooLarge,
      });
    });

    test('after a trig step too, by × and ÷', () {
      final tooLarge = CalculationError.outOfRange.name;
      expectAnswers({
        '19999999 ft × COS 1 × 1.15 =': 'Calc 7,665,498.61yd',
        '19999999 yd × COS 1 × 1.15 =': tooLarge,
        '19999999.99 ft ÷ COS 1.23456789 ÷ 0.87654321 =': 'Calc 7,607,399.73yd',
        '19999999.99 yd ÷ COS 1.23456789 ÷ 0.87654321 =': tooLarge,
      });
    });
  });
}
