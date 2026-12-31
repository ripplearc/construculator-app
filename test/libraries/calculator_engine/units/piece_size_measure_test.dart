import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PieceSize inches(int width, int height) => PieceSize(
    width: Length(width * Length.ticksPerInch, unit: Unit.inch),
    height: Length(height * Length.ticksPerInch, unit: Unit.inch),
  );

  test('two pieces have the same sides whatever unit each side was typed in '
      'and whichever row they are; turned round they are two sizes (rows 434 '
      'and 496)', () {
    const fourByEightFeet = PieceSize(
      width: Length(48 * Length.ticksPerInch, unit: Unit.foot),
      height: Length(96 * Length.ticksPerInch, unit: Unit.foot),
      id: 'added',
    );
    expect(inches(48, 96).hasTheSidesOf(fourByEightFeet), isTrue);
    expect(fourByEightFeet.hasTheSidesOf(inches(48, 96)), isTrue);
    expect(inches(96, 48).hasTheSidesOf(fourByEightFeet), isFalse);
    expect(inches(48, 108).hasTheSidesOf(fourByEightFeet), isFalse);
    expect(inches(54, 96).hasTheSidesOf(fourByEightFeet), isFalse);
  });
}
