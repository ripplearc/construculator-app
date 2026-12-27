import 'package:construculator/libraries/storage/models/count_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CountRange.of', () {
    const expectedRanges = {
      -1: CountRange.none,
      0: CountRange.none,
      1: CountRange.one,
      2: CountRange.fewTimes,
      5: CountRange.fewTimes,
      6: CountRange.manyTimes,
      20: CountRange.manyTimes,
      21: CountRange.veryManyTimes,
      1000: CountRange.veryManyTimes,
    };

    expectedRanges.forEach((count, range) {
      test('puts $count in ${range.name}', () {
        expect(CountRange.of(count), range);
      });
    });
  });

  test('the labels analytics receives are the agreed ranges', () {
    expect(CountRange.values.map((range) => range.label), [
      '0',
      '1',
      '2-5',
      '6-20',
      '21+',
    ]);
  });
}
