import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const ladder = UnitLadder();
  const parser = QuantityParser();

  UnitKeyOutcome press(
    List<Token> tokens,
    Unit key, {
    bool lengthOnly = false,
  }) {
    final value = parser.parse(tokens);
    if (value == null) throw StateError('test tokens must be finished');
    return ladder.press(
      tokens: tokens,
      value: value,
      key: key,
      holdsLengthOnly: lengthOnly,
    );
  }

  group('UnitLadder', () {
    test('[Feet] takes a length whose exact fraction is near the limit', () {
      const lastExact = Rational.maxMagnitude - 1;
      UnitKeyOutcome feetOf(Rational inches) => ladder.press(
        tokens: const [Token(digits: '1', unit: Unit.yard)],
        value: Length.exact(inches, unit: Unit.yard),
        key: Unit.foot,
      );
      Unit unitOf(UnitKeyOutcome outcome) => switch (outcome) {
        UnitKeyConverted(value: Length(:final unit)) => unit,
        _ => throw StateError('not converted: $outcome'),
      };
      expect(
        unitOf(feetOf(const Rational(lastExact, lastExact - 2))),
        Unit.foot,
      );
      expect(
        unitOf(feetOf(const Rational(lastExact, lastExact ~/ 13))),
        Unit.footInch,
      );
      expect(unitOf(feetOf(const Rational(12))), Unit.foot);
      expect(unitOf(feetOf(const Rational(25, 2))), Unit.footInch);
      expect(unitOf(feetOf(const Rational(13))), Unit.footInch);
      expect(unitOf(feetOf(const Rational(119, 10))), Unit.foot);
    });

    group('a unit key converts a finished value in place', () {
      test('Length 22ft then [Inch] reads 264in', () {
        expect(
          press(const [Token(digits: '22', unit: Unit.foot)], Unit.inch),
          const UnitKeyConverted(Length(16896, unit: Unit.inch), [
            Token(digits: '264', unit: Unit.inch),
          ]),
        );
      });

      test('Width 18ft 8in then [Inch] collapses to 224in', () {
        expect(
          press(const [
            Token(digits: '18', unit: Unit.foot),
            Token(digits: '8', unit: Unit.inch),
          ], Unit.inch),
          const UnitKeyConverted(Length(14336, unit: Unit.inch), [
            Token(digits: '224', unit: Unit.inch),
          ]),
        );
      });

      test('[Feet] on 224in brings back the trade compound 18ft 8in', () {
        expect(
          press(const [Token(digits: '224', unit: Unit.inch)], Unit.foot),
          const UnitKeyConverted(Length(14336, unit: Unit.footInch), [
            Token(digits: '18', unit: Unit.foot),
            Token(digits: '8', unit: Unit.inch),
          ]),
        );
      });

      test('[Feet] on a compound toggles back to decimal feet', () {
        final outcome = press(const [
          Token(digits: '18', unit: Unit.foot),
          Token(digits: '8', unit: Unit.inch),
        ], Unit.foot);
        expect(
          outcome,
          const UnitKeyConverted(Length(14336, unit: Unit.foot), [
            Token(digits: '18.667', unit: Unit.foot),
          ]),
        );
      });

      test('[Yards], which has no compound, shows 6.222yd', () {
        expect(
          press(const [
            Token(digits: '18', unit: Unit.foot),
            Token(digits: '8', unit: Unit.inch),
          ], Unit.yard),
          const UnitKeyConverted(Length(14336, unit: Unit.yard), [
            Token(digits: '6.222', unit: Unit.yard),
          ]),
        );
      });

      test('a value under a foot converts to decimal feet, never 0ft 4in', () {
        expect(
          press(const [Token(digits: '4', unit: Unit.inch)], Unit.foot),
          const UnitKeyConverted(Length(256, unit: Unit.foot), [
            Token(digits: '0.333', unit: Unit.foot),
          ]),
        );
      });

      test('[Feet] on a whole number of inches stays decimal feet', () {
        expect(
          press(const [Token(digits: '24', unit: Unit.inch)], Unit.foot),
          const UnitKeyConverted(Length(1536, unit: Unit.foot), [
            Token(digits: '2', unit: Unit.foot),
          ]),
        );
      });

      test('[Feet] on 71.9999988in shows 6ft 0in, never 5ft 12in, and the '
          'value is still 5.9999999ft (CA-1364)', () {
        expect(
          press(const [
            Token(digits: '71.9999988', unit: Unit.inch),
          ], Unit.foot),
          const UnitKeyConverted(
            Length.exact(Rational(719999988, 10000000), unit: Unit.footInch),
            [
              Token(digits: '6', unit: Unit.foot),
              Token(digits: '0', unit: Unit.inch),
            ],
          ),
        );
      });

      test('[Feet] on 224.04in shows the compound, 18ft 8.04in', () {
        expect(
          press(const [Token(digits: '224.04', unit: Unit.inch)], Unit.foot),
          const UnitKeyConverted(
            Length.exact(Rational(5601, 25), unit: Unit.footInch),
            [
              Token(digits: '18', unit: Unit.foot),
              Token(digits: '8.04', unit: Unit.inch),
            ],
          ),
        );
      });

      test('the same key on a fraction re-spells it: 7/16in reads 0.438in', () {
        expect(
          press(const [
            Token(digits: '7', denominator: '16', unit: Unit.inch),
          ], Unit.inch),
          const UnitKeyConverted(Length(28, unit: Unit.inch), [
            Token(digits: '0.438', unit: Unit.inch),
          ]),
        );
      });

      test('inches convert to millimetres like every other pair', () {
        expect(
          press(const [Token(digits: '264', unit: Unit.inch)], Unit.millimetre),
          const UnitKeyConverted(Length(16896, unit: Unit.millimetre), [
            Token(digits: '6705.6', unit: Unit.millimetre),
          ]),
        );
      });

      test(
        'a different length key converts a raised value: 78yd³ → 2106ft³',
        () {
          final outcome = press(const [
            Token(digits: '78', unit: Unit.yard, power: 3),
          ], Unit.foot);
          expect(outcome, isA<UnitKeyConverted>());
          final converted = outcome as UnitKeyConverted;
          expect(converted.tokens, const [
            Token(digits: '2106', unit: Unit.foot, power: 3),
          ]);
          expect((converted.value as Volume).unit, Unit.foot);
        },
      );

      test('a different length key converts a raised area', () {
        final outcome = press(const [
          Token(digits: '180', unit: Unit.foot, power: 2),
        ], Unit.yard);
        expect((outcome as UnitKeyConverted).tokens, const [
          Token(digits: '20', unit: Unit.yard, power: 2),
        ]);
      });

      test('[Bd Ft] on a volume converts it: 2106ft³ reads 25272bf', () {
        expect(
          press(const [
            Token(digits: '2106', unit: Unit.foot, power: 3),
          ], Unit.boardFoot),
          const UnitKeyConverted(
            Volume(
              2106,
              unit: Unit.boardFoot,
              firstMadeIn: Unit.foot,
              firstShownIn: Unit.foot,
            ),
            [Token(digits: '25272', unit: Unit.boardFoot)],
          ),
        );
      });

      test('[Feet] on board feet converts back to cubic feet', () {
        expect(
          press(const [
            Token(digits: '25272', unit: Unit.boardFoot),
          ], Unit.foot),
          const UnitKeyConverted(
            Volume(
              2106,
              unit: Unit.foot,
              firstMadeIn: Unit.boardFoot,
              firstShownIn: Unit.boardFoot,
            ),
            [Token(digits: '2106', unit: Unit.foot, power: 3)],
          ),
        );
      });

      test('a weight key converts a weight: [Kg] on 78lbs', () {
        expect(
          press(const [Token(digits: '78', unit: Unit.pound)], Unit.kilogram),
          const UnitKeyConverted(Weight(7800, unit: Unit.kilogram), [
            Token(digits: '35.38', unit: Unit.kilogram),
          ]),
        );
      });
    });

    group('an area converts to and from acres (walkthrough 14.5)', () {
      const lot = Area(16000.0 * 64 * 64 * 144, unit: Unit.foot);

      test('[Acre] on 16,000ft² reads 0.3673acre', () {
        expect(
          press(const [
            Token(digits: '16000', unit: Unit.foot, power: 2),
          ], Unit.acre),
          UnitKeyConverted(lot.spelledIn(Unit.acre), const [
            Token(digits: '0.3673', unit: Unit.acre),
          ]),
        );
      });
    });

    group('the same key pressed again raises the dimension', () {
      test('2in then [Inch] reads 2in², then 2in³', () {
        const inch = Token(digits: '2', unit: Unit.inch);
        expect(
          press(const [inch], Unit.inch),
          const UnitKeyRaised(Area(2 * 4096, unit: Unit.inch), [
            Token(digits: '2', unit: Unit.inch, power: 2),
          ]),
        );
        final cubed = press(const [
          Token(digits: '2', unit: Unit.inch, power: 2),
        ], Unit.inch);
        expect(cubed, isA<UnitKeyRaised>());
        expect((cubed as UnitKeyRaised).tokens, const [
          Token(digits: '2', unit: Unit.inch, power: 3),
        ]);
        expect((cubed.value as Volume).cubicFeet, closeTo(2 / 1728, 1e-12));
      });

      test('decimal feet raise like any other number: 616.5 [Feet] [Feet] '
          'is 616.5ft², then 616.5ft³ (decision tree row 62)', () {
        final squared = press(const [
          Token(digits: '616.5', unit: Unit.foot),
        ], Unit.foot);
        expect(squared, isA<UnitKeyRaised>());
        expect((squared as UnitKeyRaised).tokens, const [
          Token(digits: '616.5', unit: Unit.foot, power: 2),
        ]);
        expect((squared.value as Area).squareFeet, 616.5);

        final cubed = press(squared.tokens, Unit.foot);
        expect((cubed as UnitKeyRaised).tokens, const [
          Token(digits: '616.5', unit: Unit.foot, power: 3),
        ]);
        expect((cubed.value as Volume).cubicFeet, 616.5);
      });

      group('from the stored value and not from the text (rule 4.15)', () {
        Quantity raised(Quantity value, int power, {Unit unit = Unit.foot}) {
          final outcome = ladder.press(
            tokens: [Token(digits: '0.333', unit: unit, power: power)],
            value: value,
            key: unit,
          );
          if (outcome case UnitKeyRaised(:final value, :final tokens)) {
            expect(tokens.single.digits, '0.333');
            expect(tokens.single.power, power + 1);
            return value;
          }
          throw StateError('not raised: $outcome');
        }

        test('4in, read as 0.333ft, is exactly a third of a ft² and then of a '
            'ft³', () {
          final area =
              raised(const Length.exact(Rational(4), unit: Unit.foot), 1)
                  as Area;
          expect(area.exactSquareInches, const Rational(48));
          expect(area.squareFeet, closeTo(1 / 3, 1e-12));
          final volume = raised(area, 2) as Volume;
          expect(volume.exactCubicFeet, const Rational(1, 3));
          expect(volume.cubicFeet, closeTo(1 / 3, 1e-12));
        });

        test('a length that came through double math gives an area that is '
            'not exact, and so does one too long to keep', () {
          for (final length in [
            const Length.exact(
              Rational(4),
              unit: Unit.yard,
              cameThroughDoubleMath: true,
            ),
            const Length.exact(
              Rational(Rational.maxMagnitude, 7),
              unit: Unit.yard,
            ),
          ]) {
            final area = raised(length, 1, unit: Unit.yard) as Area;
            expect(area.exactSquareInches, isNull);
          }
        });
      });

      test('decimal feet under a key that only holds a length are kept: '
          'Width 18.67 [Feet] [Feet]', () {
        expect(
          press(
            const [Token(digits: '18.67', unit: Unit.foot)],
            Unit.foot,
            lengthOnly: true,
          ),
          const UnitKeyRefused(UnitKeyRefusal.keepsLength),
        );
      });

      test('a fourth press stops at cubic and points at the other key', () {
        final outcome = press(const [
          Token(digits: '78', unit: Unit.yard, power: 3),
        ], Unit.yard);
        expect(outcome, isA<UnitKeyRefused>());
        final refused = outcome as UnitKeyRefused;
        expect(refused.reason, UnitKeyRefusal.stopsAtCubic);
        expect(refused.alternative, isA<Volume>());
        final alternative = refused.alternative as Volume;
        expect(alternative.unit, Unit.foot);
        expect(alternative.cubicFeet, closeTo(2106, 1e-9));
      });

      test('a fourth [Feet] points at yards', () {
        expect(
          press(const [
            Token(digits: '2106', unit: Unit.foot, power: 3),
          ], Unit.foot),
          const UnitKeyRefused(
            UnitKeyRefusal.stopsAtCubic,
            alternative: Volume(
              2106,
              unit: Unit.yard,
              firstMadeIn: Unit.foot,
              firstShownIn: Unit.foot,
            ),
          ),
        );
      });

      test('a fourth press of any other length key points at feet', () {
        final outcome = press(const [
          Token(digits: '1728', unit: Unit.inch, power: 3),
        ], Unit.inch);
        final refused = outcome as UnitKeyRefused;
        expect(refused.reason, UnitKeyRefusal.stopsAtCubic);
        final alternative = refused.alternative as Volume;
        expect(alternative.unit, Unit.foot);
        expect(alternative.cubicFeet, closeTo(1, 1e-9));
      });

      test('a key that can only hold a length refuses the raise', () {
        expect(
          press(
            const [Token(digits: '22', unit: Unit.foot)],
            Unit.foot,
            lengthOnly: true,
          ),
          const UnitKeyRefused(UnitKeyRefusal.keepsLength),
        );
      });

      test('the raise is refused, not silently converted, on cubic under a '
          'length-only key', () {
        final outcome = press(
          const [Token(digits: '2', unit: Unit.inch, power: 3)],
          Unit.inch,
          lengthOnly: true,
        );
        expect((outcome as UnitKeyRefused).reason, UnitKeyRefusal.stopsAtCubic);
      });
    });

    group('a key that cannot apply says why', () {
      test('a weight key on a length cannot convert', () {
        expect(
          press(const [Token(digits: '22', unit: Unit.foot)], Unit.kilogram),
          const UnitKeyRefused(UnitKeyRefusal.cannotConvert),
        );
      });

      test('a weight key on an area cannot convert', () {
        expect(
          press(const [
            Token(digits: '4', unit: Unit.inch, power: 2),
          ], Unit.kilogram),
          const UnitKeyRefused(UnitKeyRefusal.cannotConvert),
        );
      });

      test('the same weight key again is already in that unit', () {
        expect(
          press(const [Token(digits: '78', unit: Unit.pound)], Unit.pound),
          const UnitKeyRefused(UnitKeyRefusal.alreadyInUnit),
        );
      });

      test('[Bd Ft] on board feet is already in that unit', () {
        expect(
          press(const [
            Token(digits: '25272', unit: Unit.boardFoot),
          ], Unit.boardFoot),
          const UnitKeyRefused(UnitKeyRefusal.alreadyInUnit),
        );
      });

      test('[Inch] on a raised volume converts with its power', () {
        expect(
          press(const [
            Token(digits: '78', unit: Unit.yard, power: 3),
          ], Unit.inch),
          const UnitKeyConverted(
            Volume(
              2106,
              unit: Unit.inch,
              firstMadeIn: Unit.yard,
              firstShownIn: Unit.yard,
            ),
            [Token(digits: '3639168', unit: Unit.inch, power: 3)],
          ),
        );
      });

      test('[Inch] on board feet cannot convert: in³ is not offered', () {
        expect(
          press(const [Token(digits: '500', unit: Unit.boardFoot)], Unit.inch),
          const UnitKeyRefused(UnitKeyRefusal.cannotConvert),
        );
      });

      test('[Bd Ft] on a length cannot convert', () {
        expect(
          press(const [Token(digits: '22', unit: Unit.foot)], Unit.boardFoot),
          const UnitKeyRefused(UnitKeyRefusal.cannotConvert),
        );
      });

      test('nothing finished cannot convert', () {
        expect(
          ladder.press(
            tokens: const [],
            value: const Scalar(1),
            key: Unit.foot,
          ),
          const UnitKeyRefused(UnitKeyRefusal.cannotConvert),
        );
      });
    });

    group('a unit key on a result converts it and never raises it (rule '
        '4.15; decision tree row 653)', () {
      const squareTicksPerSquareFoot = 144.0 * 64 * 64;

      test('the length key an area is already in is refused, whatever the '
          'unit: 120ft² [Feet], 6m² [m], 50in² [Inch]', () {
        for (final unit in const [
          Unit.foot,
          Unit.inch,
          Unit.yard,
          Unit.metre,
          Unit.centimetre,
          Unit.millimetre,
        ]) {
          expect(
            ladder.pressOnResult(
              Area(120 * squareTicksPerSquareFoot, unit: unit),
              unit,
            ),
            const UnitKeyRefused(UnitKeyRefusal.alreadyInUnit),
            reason: unit.name,
          );
        }
      });

      test('the length key a volume is already in is refused, and points at '
          'yards from feet and at feet from any other unit', () {
        for (final (unit, other) in const [
          (Unit.foot, Unit.yard),
          (Unit.yard, Unit.foot),
          (Unit.metre, Unit.foot),
          (Unit.inch, Unit.foot),
        ]) {
          expect(
            ladder.pressOnResult(Volume(450, unit: unit), unit),
            UnitKeyRefused(
              UnitKeyRefusal.alreadyInUnit,
              alternative: Volume(450, unit: unit).spelledIn(other),
            ),
            reason: unit.name,
          );
        }
      });

      test('[Feet] on a length in feet, or in feet and inches, is refused and '
          'points at the inches: 12ft 6in, 15ft 0in, -0ft 2in, 0ft 0in, 0.17ft '
          '(rows 48, 59 and 141)', () {
        for (final (inches, unit) in const [
          (150, Unit.footInch),
          (180, Unit.footInch),
          (-2, Unit.footInch),
          (0, Unit.footInch),
          (2, Unit.foot),
        ]) {
          final length = Length.exact(Rational(inches), unit: unit);
          expect(
            ladder.pressOnResult(length, Unit.foot),
            UnitKeyRefused(
              UnitKeyRefusal.alreadyInUnit,
              alternative: length.spelledIn(Unit.inch),
            ),
            reason: '$inches in, ${unit.name}',
          );
        }
      });

      test('the key of any other length unit is refused on a length in that '
          'unit and names no other key', () {
        for (final unit in const [
          Unit.inch,
          Unit.yard,
          Unit.metre,
          Unit.centimetre,
          Unit.millimetre,
        ]) {
          expect(
            ladder.pressOnResult(
              Length.exact(const Rational(150), unit: unit),
              unit,
            ),
            const UnitKeyRefused(UnitKeyRefusal.alreadyInUnit),
            reason: unit.name,
          );
        }
      });

      test('another length key converts the length: 12ft 6in then [Inch] is '
          '150in, and [Feet] brings 12ft 6in back', () {
        final compound = Length.exact(const Rational(150), unit: Unit.footInch);
        final inches =
            ladder.pressOnResult(compound, Unit.inch) as UnitKeyConverted;
        expect(inches.value, compound.spelledIn(Unit.inch));
        expect(
          (ladder.pressOnResult(inches.value, Unit.foot) as UnitKeyConverted)
              .value,
          compound,
        );
      });

      test('another length key converts the area or the volume', () {
        expect(
          (ladder.pressOnResult(
                    const Area(120 * squareTicksPerSquareFoot),
                    Unit.yard,
                  )
                  as UnitKeyConverted)
              .value,
          const Area(120 * squareTicksPerSquareFoot).spelledIn(Unit.yard),
        );
        expect(
          (ladder.pressOnResult(const Volume(450), Unit.yard)
                  as UnitKeyConverted)
              .value,
          const Volume(450).spelledIn(Unit.yard),
        );
      });

      test('acres on acres and board feet on board feet name no other key', () {
        expect(
          ladder.pressOnResult(
            const Area(43560 * squareTicksPerSquareFoot, unit: Unit.acre),
            Unit.acre,
          ),
          const UnitKeyRefused(UnitKeyRefusal.alreadyInUnit),
        );
        expect(
          ladder.pressOnResult(
            const Volume(2, unit: Unit.boardFoot),
            Unit.boardFoot,
          ),
          const UnitKeyRefused(UnitKeyRefusal.alreadyInUnit),
        );
      });
    });

    test('is equal to another ladder with the same ton definition', () {
      final poundsPerTon = int.parse('2000');
      expect(UnitLadder(poundsPerTon: poundsPerTon), ladder);
      expect(const UnitLadder(poundsPerTon: 2240), isNot(equals(ladder)));
    });

    test('reads and writes a ton by the same definition', () {
      const longTon = UnitLadder(poundsPerTon: 2240);
      const tokens = [Token(digits: '2240', unit: Unit.pound)];
      final value = longTon.parser.parse(tokens);
      expect(
        longTon.press(tokens: tokens, value: value!, key: Unit.ton),
        UnitKeyConverted(const Weight(224000, unit: Unit.ton), const [
          Token(digits: '1', unit: Unit.ton),
        ]),
      );
    });

    group('spelledAsPicked writes the value an edit made in the unit a key '
        'once gave the result, pressing nothing (rule 4.8; decision tree row '
        '48; CA-1625)', () {
      test('feet write feet and inches from 1 foot up, whole feet and less '
          'than a foot stay in feet, and every other length unit is taken', () {
        Quantity feet(int inches) => ladder.spelledAsPicked(
          Length.exact(Rational(inches), unit: Unit.footInch),
          Unit.foot,
        );
        Length length(int inches, Unit unit) =>
            Length.exact(Rational(inches), unit: unit);

        expect(feet(150), length(150, Unit.footInch));
        expect(feet(144), length(144, Unit.foot));
        expect(feet(2), length(2, Unit.foot));
        for (final unit in const [
          Unit.inch,
          Unit.yard,
          Unit.metre,
          Unit.footInch,
        ]) {
          expect(
            ladder.spelledAsPicked(length(150, Unit.footInch), unit),
            length(150, unit),
          );
        }
      });

      test('an area, a volume and a weight take the units they are written '
          'in, a volume in board feet any cubed one', () {
        const area = Area(4096 * 144 * 9);
        const boardFeet = Volume(2, unit: Unit.boardFoot);
        const weight = Weight(500);

        for (final unit in const [Unit.yard, Unit.inch, Unit.acre]) {
          expect(ladder.spelledAsPicked(area, unit), area.spelledIn(unit));
        }
        for (final unit in const [Unit.inch, Unit.metre, Unit.millimetre]) {
          expect(
            ladder.spelledAsPicked(boardFeet, unit),
            boardFeet.spelledIn(unit),
          );
        }
        expect(
          ladder.spelledAsPicked(const Volume(2), Unit.boardFoot),
          const Volume(2).spelledIn(Unit.boardFoot),
        );
        expect(
          ladder.spelledAsPicked(weight, Unit.kilogram),
          weight.spelledIn(Unit.kilogram),
        );
      });

      test('a value of a dimension the unit cannot write is left as it is', () {
        final length = Length.exact(const Rational(150), unit: Unit.footInch);
        for (final (value, unit) in [
          (length, Unit.pound),
          (length, Unit.boardFoot),
          (const Area(4096), Unit.footInch),
          (const Area(4096), Unit.boardFoot),
          (const Volume(2), Unit.footInch),
          (const Volume(2), Unit.acre),
          (const Weight(500), Unit.foot),
          (const Scalar(5), Unit.foot),
        ]) {
          expect(ladder.spelledAsPicked(value, unit), value);
        }
      });
    });
  });
}
