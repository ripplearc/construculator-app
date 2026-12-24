import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a large result that an operator joins to a small one does not bring '
      'the rounding noise of the small one, so taking it away again leaves '
      'the small one and not zero (CA-1640)', () {
    final total = const ChainEvaluator().fold(const [
      ResultChip(key: Tape.calcKey, value: Scalar(1e-6 / 3)),
      ResultChip(
        key: Tape.calcKey,
        value: Scalar(1000000),
        operator: Operator.add,
      ),
      ValueChip(
        operator: Operator.subtract,
        entry: EntryBuffer([Token(digits: '1000000')]),
      ),
    ]);
    expect(
      total,
      isA<ChainValue>().having(
        (total) => (total.value as Scalar).value,
        'value',
        closeTo(1e-6 / 3, 1e-9),
      ),
    );
  });
}
