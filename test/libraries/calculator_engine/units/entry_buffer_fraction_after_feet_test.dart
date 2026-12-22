import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  EntryBuffer changed(EntryOutcome outcome) {
    if (outcome case EntryChanged(:final buffer)) return buffer;
    throw StateError('expected the buffer to change, got $outcome');
  }

  EntryBuffer type(String keys, [EntryBuffer start = const EntryBuffer()]) {
    var buffer = start;
    for (final key in keys.split('')) {
      buffer = changed(
        key == '/' ? buffer.typeFraction() : buffer.typeDigit(key),
      );
    }
    return buffer;
  }

  test('a fraction right after feet waits for the Inch key, which makes '
      '5ft 1/2in; no other fraction with no unit does (decision tree rows '
      '186 and 102)', () {
    final feet = changed(type('5').closeWith(Unit.foot));
    final half = type('1/2', feet);
    expect(half.endsWithFractionAfterFeet, isTrue);
    expect(changed(half.closeWith(Unit.inch)).text, '5ft 1/2in');
    expect(
      type(
        '3/4',
        changed(type('5.5').closeWith(Unit.foot)),
      ).endsWithFractionAfterFeet,
      isTrue,
      reason: 'decimal feet',
    );
    for (final other in [
      const EntryBuffer(),
      feet,
      type('1', feet),
      type('1/', feet),
      changed(half.closeWith(Unit.inch)),
      type('1/2'),
      type('1/2', changed(type('5').closeWith(Unit.inch))),
      type('1/2', changed(type('7.5').closeWith(Unit.inch))),
      type('1/2', changed(type('3').closeWith(Unit.yard))),
      type('1/2', changed(type('1').closeWith(Unit.metre))),
      type(
        '1/2',
        const EntryBuffer([Token(digits: '5', unit: Unit.foot, power: 2)]),
      ),
    ]) {
      expect(other.endsWithFractionAfterFeet, isFalse, reason: other.text);
    }
  });
}
