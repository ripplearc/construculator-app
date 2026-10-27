import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = QuantityParser();

  group('QuantityParser', () {
    group('parse', () {
      test('reads Length 22ft as 16,896 ticks in feet', () {
        final quantity = parser.parse(const [
          Token(digits: '22', unit: Unit.foot),
        ]);
        expect(quantity, const Length(16896, unit: Unit.foot));
      });

      test('reads Width 18ft 8in as 14,336 ticks spelled as ft-in', () {
        final quantity = parser.parse(const [
          Token(digits: '18', unit: Unit.foot),
          Token(digits: '8', unit: Unit.inch),
        ]);
        expect(quantity, const Length(14336, unit: Unit.footInch));
      });

      test('reads 1ft 1/16in as exactly 772 ticks', () {
        final quantity = parser.parse(const [
          Token(digits: '1', unit: Unit.foot),
          Token(digits: '1', denominator: '16', unit: Unit.inch),
        ]);
        expect(quantity, const Length(772, unit: Unit.footInch));
      });

      test('reads a bare fraction 7/16in as 28 ticks', () {
        final quantity = parser.parse(const [
          Token(digits: '7', denominator: '16', unit: Unit.inch),
        ]);
        expect(quantity, const Length(28, unit: Unit.inch));
      });

      test('keeps a metre exactly: 5000/127 in, 2,520 ticks to view', () {
        final quantity = parser.parse(const [
          Token(digits: '1', unit: Unit.metre),
        ]);
        expect(
          quantity,
          const Length.exact(Rational(5000, 127), unit: Unit.metre),
        );
        expect((quantity! as Length).ticks, 2520);
      });

      test('keeps a decimal foot exactly: 17.32 ft is 5196/25 in', () {
        final quantity = parser.parse(const [
          Token(digits: '17.32', unit: Unit.foot),
        ]);
        expect(
          quantity,
          const Length.exact(Rational(5196, 25), unit: Unit.foot),
        );
        expect((quantity! as Length).ticks, 13302);
      });

      test('adds the tokens of a compound exactly', () {
        // 0.3 m + 3 cm is 33 cm: 1650/127 in, where ticks rounded apart would
        // have added to 832 and the exact sum rounds to 831.
        final quantity = parser.parse(const [
          Token(digits: '0.3', unit: Unit.metre),
          Token(digits: '3', unit: Unit.centimetre),
        ]);
        expect(
          quantity,
          const Length.exact(Rational(1650, 127), unit: Unit.metre),
        );
        expect((quantity! as Length).ticks, 831);
      });

      test('adds a metric token to an imperial one exactly', () {
        // The entry buffer keeps a compound in one system, so this only pins
        // the sum: 12 in for the foot, 1000/127 in for the 20 cm.
        final quantity = parser.parse(const [
          Token(digits: '1', unit: Unit.foot),
          Token(digits: '20', unit: Unit.centimetre),
        ]);
        expect(
          quantity,
          const Length.exact(Rational(2524, 127), unit: Unit.footInch),
        );
      });

      test('reads a fraction over zero as no value at all', () {
        expect(
          parser.parse(const [
            Token(digits: '7', denominator: '0', unit: Unit.inch),
          ]),
          isNull,
        );
        expect(
          parser.parse(const [
            Token(digits: '1', unit: Unit.foot),
            Token(digits: '7', denominator: '0', unit: Unit.inch),
          ]),
          isNull,
        );
        expect(
          parser.parse(const [
            Token(digits: '7', denominator: '0', unit: Unit.pound),
          ]),
          isNull,
        );
      });

      test('raises a unit pressed twice to an area in that unit', () {
        final quantity = parser.parse(const [
          Token(digits: '2', unit: Unit.inch, power: 2),
        ]);
        expect(quantity, const Area(2 * 4096, unit: Unit.inch));
      });

      test('raises a unit pressed three times to a volume in cubic feet', () {
        final quantity = parser.parse(const [
          Token(digits: '78', unit: Unit.yard, power: 3),
        ]);
        expect(quantity, isA<Volume>());
        final volume = quantity as Volume;
        expect(volume.cubicFeet, closeTo(2106, 1e-9));
        expect(volume.unit, Unit.yard);
      });

      test('reads 0.1184m³ as the 50.1751 board feet of walkthrough 20.5', () {
        final quantity = parser.parse(const [
          Token(digits: '0.1184', unit: Unit.metre, power: 3),
        ]);
        final volume = quantity as Volume;
        expect(volume.boardFeet, closeTo(50.1751, 0.00005));
      });

      test('reads a board-foot token as a twelfth of a cubic foot', () {
        final quantity = parser.parse(const [
          Token(digits: '500', unit: Unit.boardFoot),
        ]);
        expect(quantity, const Volume(500 / 12, unit: Unit.boardFoot));
      });

      test('reads 78lbs as 7,800 hundredths of a pound', () {
        final quantity = parser.parse(const [
          Token(digits: '78', unit: Unit.pound),
        ]);
        expect(quantity, const Weight(7800, unit: Unit.pound));
      });

      test('weighs a typed ton by the Pounds-per-ton setting', () {
        const tokens = [Token(digits: '78', unit: Unit.ton)];
        expect(
          parser.parse(tokens),
          const Weight(78 * 2000 * 100, unit: Unit.ton),
        );
        expect(
          const QuantityParser(poundsPerTon: 2240).parse(tokens),
          const Weight(78 * 2240 * 100, unit: Unit.ton),
        );
      });

      test('adds the tokens of a compound weight', () {
        final quantity = parser.parse(const [
          Token(digits: '5', unit: Unit.pound),
          Token(digits: '3', unit: Unit.kilogram),
        ]);
        expect(quantity, const Weight(500 + 3 * 220.462262, unit: Unit.pound));
      });

      test('keeps a typed area, volume and weight exactly beside the double '
          '(CA-1236): 99.9m² in square inches, 0.1m³ and 500 board feet '
          'in cubic feet, 5lbs 3kg in hundredths of a pound', () {
        final area =
            parser.parse(const [
                  Token(digits: '99.9', unit: Unit.metre, power: 2),
                ])
                as Area;
        expect(area.exactSquareInches, const Rational(2497500000, 16129));
        final volume =
            parser.parse(const [
                  Token(digits: '0.1', unit: Unit.metre, power: 3),
                ])
                as Volume;
        expect(volume.exactCubicFeet, const Rational(195312500, 55306341));
        final boardFeet =
            parser.parse(const [Token(digits: '500', unit: Unit.boardFoot)])
                as Volume;
        expect(boardFeet.exactCubicFeet, const Rational(125, 3));
        final weight =
            parser.parse(const [
                  Token(digits: '5', unit: Unit.pound),
                  Token(digits: '3', unit: Unit.kilogram),
                ])
                as Weight;
        expect(
          weight.exactHundredthsOfPound,
          const Rational(500) + const Rational(330693393, 500000),
        );
      });

      test('a typed weight too long for an exact value is still a weight, '
          'kept as a double only (CA-1236)', () {
        final weight =
            parser.parse(const [
                  Token(digits: '9999998.99999999', unit: Unit.metricTon),
                ])
                as Weight;
        expect(weight.exactHundredthsOfPound, isNull);
        expect(
          weight.hundredthsOfPound,
          closeTo(9999998.99999999 * 220462.262, 1),
        );
      });

      test('is null while nothing has been typed', () {
        expect(parser.parse(const []), isNull);
      });

      test('is null while a token is still open', () {
        expect(parser.parse(const [Token(digits: '22')]), isNull);
        expect(
          parser.parse(const [
            Token(digits: '7', denominator: '', unit: Unit.pound),
          ]),
          isNull,
        );
        expect(
          parser.parse(const [
            Token(digits: '1', unit: Unit.foot),
            Token(digits: '7', denominator: '', unit: Unit.inch),
          ]),
          isNull,
        );
      });

      test('is null when a raised unit sits inside a compound', () {
        expect(
          parser.parse(const [
            Token(digits: '2511', unit: Unit.foot, power: 3),
            Token(digits: '45', unit: Unit.inch),
          ]),
          isNull,
        );
      });

      test('is null when the tokens measure different things', () {
        expect(
          parser.parse(const [
            Token(digits: '5', unit: Unit.pound),
            Token(digits: '3', unit: Unit.foot),
          ]),
          isNull,
        );
      });

      test('is null for two board-foot tokens, which never compound', () {
        expect(
          parser.parse(const [
            Token(digits: '500', unit: Unit.boardFoot),
            Token(digits: '3', unit: Unit.boardFoot),
          ]),
          isNull,
        );
      });

      test('is null for a raised weight, which the ladder never makes', () {
        expect(
          parser.parse(const [Token(digits: '5', unit: Unit.pound, power: 2)]),
          isNull,
        );
      });
    });

    group('CA-1339: a length with more digits than a Rational keeps', () {
      test('is kept to 1/512 of a tick, alone and inside a compound', () {
        final length =
            parser.parse(const [
                  Token(digits: '1.123456789012345678', unit: Unit.foot),
                ])
                as Length;
        expect(length.unit, Unit.foot);
        expect(
          length.preciseTicks,
          closeTo(
            1.123456789012345678 * Length.ticksPerFoot,
            1 / Length.partsPerTick,
          ),
        );
        expect(
          length.inches.denominator,
          lessThanOrEqualTo(Length.ticksPerInch * Length.partsPerTick),
        );
        final compound =
            parser.parse(const [
                  Token(digits: '1', unit: Unit.foot),
                  Token(digits: '0.1234567890123456789', unit: Unit.inch),
                ])
                as Length;
        expect(compound.unit, Unit.footInch);
        expect(
          compound.preciseTicks,
          closeTo(
            Length.ticksPerFoot + 0.1234567890123456789 * Length.ticksPerInch,
            1 / Length.partsPerTick,
          ),
        );
      });

      test('below 1/512 of a tick, or past the tick limit, it is no value', () {
        expect(
          parser.parse(const [
            Token(digits: '0.000000000000000001', unit: Unit.foot),
          ]),
          isNull,
        );
        expect(
          parser.parse(const [
            Token(digits: '12345678901234567890', unit: Unit.foot),
          ]),
          isNull,
        );
      });
    });

    group('inchesOf', () {
      test('is the exact inches of a length token', () {
        expect(
          parser.inchesOf(const Token(digits: '22', unit: Unit.foot)),
          const Rational(264),
        );
        expect(
          parser.inchesOf(const Token(digits: '1', unit: Unit.metre)),
          const Rational(5000, 127),
        );
        expect(
          parser.inchesOf(
            const Token(digits: '7', denominator: '16', unit: Unit.inch),
          ),
          const Rational(7, 16),
        );
      });

      test('is a programming error on a token that is not a length', () {
        expect(
          () => parser.inchesOf(const Token(digits: '5', unit: Unit.pound)),
          throwsArgumentError,
        );
        expect(
          () => parser.inchesOf(const Token(digits: '5')),
          throwsArgumentError,
        );
      });

      test('is a programming error on a fraction over zero', () {
        expect(
          () => parser.inchesOf(
            const Token(digits: '7', denominator: '0', unit: Unit.inch),
          ),
          throwsArgumentError,
        );
      });

      test('a number too long to keep exactly is no value at all', () {
        expect(
          parser.parse(const [
            Token(digits: '10000000000000000', unit: Unit.foot),
          ]),
          isNull,
        );
      });

      test('a number whose inches outgrow a Rational is no value at all', () {
        const sixteenDigitFeet = Token(
          digits: '1844674407370955',
          unit: Unit.foot,
        );
        const sixteenDigitMetres = Token(
          digits: '3689348814741910',
          unit: Unit.metre,
        );
        expect(parser.parse(const [sixteenDigitFeet]), isNull);
        expect(parser.parse(const [sixteenDigitMetres]), isNull);
        expect(
          () => parser.inchesOf(sixteenDigitMetres),
          throwsA(isA<RationalOverflow>()),
        );
      });

      test('keeps a compound whose exact sum is too long for a Rational to '
          '1/512 of a tick, in the unit any compound has', () {
        final feetAndInches =
            parser.parse(const [
                  Token(digits: '8', unit: Unit.foot),
                  Token(digits: '1.23456789012341', unit: Unit.inch),
                ])
                as Length;
        expect(feetAndInches.unit, Unit.footInch);
        expect(feetAndInches.isKeptToPartOfATick, isTrue);
        expect(
          feetAndInches.preciseTicks,
          closeTo((96 + 1.23456789012341) * Length.ticksPerInch, 1 / 1024),
        );
        final metric =
            parser.parse(const [
                  Token(digits: '9999', unit: Unit.metre),
                  Token(digits: '1.23456789012345', unit: Unit.centimetre),
                ])
                as Length;
        expect(metric.unit, Unit.metre);
        expect(metric.amountIn(Unit.metre), closeTo(9999.0123456789, 1e-6));
      });

      test('a long decimal over a fraction line, which only a damaged saved '
          'tape holds, has no exact value and never throws', () {
        Token token(Unit unit, {int power = 1}) => Token(
          digits: '1.23456789012341',
          denominator: '9999999',
          unit: unit,
          power: power,
        );
        expect(parser.exactValueOf(token(Unit.inch)), isNull);
        expect(parser.parse([token(Unit.inch)]), isNull);
        expect(
          parser.parse([token(Unit.foot, power: 2)]),
          isA<Area>().having((a) => a.exactSquareInches, 'exact', isNull),
        );
        expect(
          parser.parse([token(Unit.boardFoot)]),
          isA<Volume>().having((v) => v.exactCubicFeet, 'exact', isNull),
        );
      });

      test('is null for such a compound past the tick limit', () {
        expect(
          parser.parse(const [
            Token(digits: '20000000000000', unit: Unit.foot),
            Token(digits: '0.01', unit: Unit.inch),
          ]),
          isNull,
        );
      });

      test('keeps a weight, an area and a volume too long for a Rational, '
          'in double math', () {
        const seventeenDigits = '12345678901234567';
        final value = double.parse(seventeenDigits);
        expect(
          parser.parse(const [
            Token(digits: seventeenDigits, unit: Unit.pound),
          ]),
          Weight(value * 100, unit: Unit.pound),
        );
        expect(
          parser.parse(const [
            Token(digits: seventeenDigits, unit: Unit.foot, power: 2),
          ]),
          Area(value * Length.ticksPerFoot * Length.ticksPerFoot),
        );
        expect(
          parser.parse(const [
            Token(digits: seventeenDigits, unit: Unit.boardFoot),
          ]),
          Volume(value / Volume.boardFeetPerCubicFoot, unit: Unit.boardFoot),
        );
      });
    });

    test('is equal to another parser with the same ton definition', () {
      final poundsPerTon = int.parse('2000');
      expect(QuantityParser(poundsPerTon: poundsPerTon), parser);
      expect(const QuantityParser(poundsPerTon: 2240), isNot(equals(parser)));
    });
  });
}
