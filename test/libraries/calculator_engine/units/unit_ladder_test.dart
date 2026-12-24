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
      expect(unitOf(feetOf(const Rational(12))), Unit.footInch);
      expect(unitOf(feetOf(const Rational(25, 2))), Unit.footInch);
      expect(unitOf(feetOf(const Rational(13))), Unit.footInch);
      expect(unitOf(feetOf(const Rational(119, 10))), Unit.foot);
    });

    test('a value read in its first unit again keeps the decimals typed, and '
        'loses them in any other unit', () {
      String shown(Token first, Unit from, Unit key) {
        final typed = parser.parse([first]);
        final elsewhere = switch (typed) {
          Length() => typed.spelledIn(from),
          Volume() => typed.spelledIn(from),
          Weight() => typed.spelledIn(from),
          _ => throw StateError('not a value with a unit: $typed'),
        };
        return switch (ladder.press(
          tokens: ladder.spell(elsewhere),
          value: elsewhere,
          key: key,
          typed: TypedDecimals(5, unit: first.unit),
        )) {
          UnitKeyConverted(:final tokens) => EntryBuffer(tokens).text,
          final outcome => throw StateError('not converted: $outcome'),
        };
      }

      const yards = Token(digits: '12.34567', unit: Unit.yard);
      expect(shown(yards, Unit.metre, Unit.yard), '12.34567yd');
      expect(shown(yards, Unit.metre, Unit.millimetre), '11288.88mm');

      const cubicYards = Token(digits: '12.34567', unit: Unit.yard, power: 3);
      expect(shown(cubicYards, Unit.metre, Unit.yard), '12.34567yd³');

      const pounds = Token(digits: '12.34567', unit: Unit.pound);
      expect(shown(pounds, Unit.kilogram, Unit.pound), '12.34567lbs');
    });

    test('decimal inches keep the decimals typed in inches, and none typed '
        'in another unit', () {
      String inchesOf(Unit typedIn) => switch (ladder.press(
        tokens: const [Token(digits: '7', denominator: '16', unit: Unit.inch)],
        value: const Length(28, unit: Unit.inch),
        key: Unit.inch,
        typed: TypedDecimals(4, unit: typedIn),
      )) {
        UnitKeyConverted(:final tokens) => EntryBuffer(tokens).text,
        final outcome => throw StateError('not converted: $outcome'),
      };
      expect(inchesOf(Unit.inch), '0.4375in');
      expect(inchesOf(Unit.yard), '0.438in');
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
            Token(digits: '18.67', unit: Unit.foot),
          ]),
        );
      });

      test('[Yards], which has no compound, shows 6.22yd', () {
        expect(
          press(const [
            Token(digits: '18', unit: Unit.foot),
            Token(digits: '8', unit: Unit.inch),
          ], Unit.yard),
          const UnitKeyConverted(Length(14336, unit: Unit.yard), [
            Token(digits: '6.22', unit: Unit.yard),
          ]),
        );
      });

      test('a value under a foot converts to decimal feet, never 0ft 4in', () {
        expect(
          press(const [Token(digits: '4', unit: Unit.inch)], Unit.foot),
          const UnitKeyConverted(Length(256, unit: Unit.foot), [
            Token(digits: '0.33', unit: Unit.foot),
          ]),
        );
      });

      test('[Feet] on a whole number of feet in inches shows 2ft 0in, the text '
          'of the chip (part N5; decision tree row 201)', () {
        expect(
          press(const [Token(digits: '24', unit: Unit.inch)], Unit.foot),
          const UnitKeyConverted(Length(1536, unit: Unit.footInch), [
            Token(digits: '2', unit: Unit.foot),
            Token(digits: '0', unit: Unit.inch),
          ]),
        );
      });

      test('[Feet] on exactly one foot and on a typed 2.0ft shows feet and '
          'inches, and 2.0ft is not raised', () {
        for (final (token, feet) in const [
          (Token(digits: '12', unit: Unit.inch), '1'),
          (Token(digits: '2.0', unit: Unit.foot), '2'),
        ]) {
          expect(
            press([token], Unit.foot),
            isA<UnitKeyConverted>()
                .having((converted) => converted.tokens, 'tokens', [
                  Token(digits: feet, unit: Unit.foot),
                  const Token(digits: '0', unit: Unit.inch),
                ]),
            reason: '$token',
          );
        }
      });

      test('[Feet] on a length shown as 12ft that holds a little more is not '
          'raised', () {
        expect(
          ladder.press(
            tokens: const [Token(digits: '12', unit: Unit.foot)],
            value: Length.exact(const Rational(2881, 20), unit: Unit.foot),
            key: Unit.foot,
          ),
          isA<UnitKeyConverted>().having(
            (converted) => EntryBuffer(converted.tokens).text,
            'text',
            '12ft 0-1/16in',
          ),
        );
      });

      test('a raise keeps typed digits and writes rounded ones by the rule of '
          'an area or a volume', () {
        String raised(Token token, Quantity value, Unit key) =>
            switch (ladder.press(tokens: [token], value: value, key: key)) {
              UnitKeyRaised(:final tokens) => EntryBuffer(tokens).text,
              final other => '$other',
            };
        const typed = Token(digits: '1.375', unit: Unit.yard);
        expect(
          raised(
            typed,
            const QuantityParser().parse(const [typed])!,
            Unit.yard,
          ),
          '1.375yd²',
        );
        final area = typed.copyWith(power: 2);
        expect(
          raised(area, const QuantityParser().parse([area])!, Unit.yard),
          '1.375yd³',
        );
        expect(
          raised(
            const Token(digits: '0.438', unit: Unit.inch),
            Length.exact(const Rational(7, 16), unit: Unit.inch),
            Unit.inch,
          ),
          '0.44in²',
        );
      });

      test('[Feet] on 5.9999999ft shows 6ft 0in, never 5ft 12in, and the '
          'value is still 5.9999999ft (CA-1364)', () {
        expect(
          press(const [Token(digits: '5.9999999', unit: Unit.foot)], Unit.foot),
          const UnitKeyConverted(
            Length.exact(Rational(719999988, 10000000), unit: Unit.footInch),
            [
              Token(digits: '6', unit: Unit.foot),
              Token(digits: '0', unit: Unit.inch),
            ],
          ),
        );
      });

      test('[Feet] on decimal feet shows the compound instead of raising', () {
        expect(
          press(const [Token(digits: '18.67', unit: Unit.foot)], Unit.foot),
          const UnitKeyConverted(
            Length.exact(Rational(5601, 25), unit: Unit.footInch),
            [
              Token(digits: '18', unit: Unit.foot),
              Token(digits: '8', unit: Unit.inch),
              Token(digits: '1', denominator: '16', unit: Unit.inch),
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
            Volume(2106, unit: Unit.boardFoot, firstMadeIn: Unit.foot),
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
            Volume(2106, unit: Unit.foot, firstMadeIn: Unit.boardFoot),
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

      test('CA-1638, rule B3: a raise taken back leaves as many of the unit '
          'with one power less: 36ft³ in yards is 12ft², and 3ft² is 1ft', () {
        final area = ladder.lowered(const Volume(36, unit: Unit.yard))! as Area;
        expect(area.unit, Unit.yard);
        expect(area.squareFeet, closeTo(12, 1e-9));
        expect(
          ladder.lowered(const Area(3.0 * 768 * 768, unit: Unit.yard)),
          const Length(768, unit: Unit.yard),
        );
      });

      test('a value no unit key raises has no step to take back, and nor has '
          'an area whose length would be too long to keep', () {
        for (final value in [
          const Length(768, unit: Unit.foot),
          const Weight(500, unit: Unit.pound),
          const Angle(30),
          const Scalar(2),
        ]) {
          expect(ladder.lowered(value), isNull);
        }
        double squareTicksOver(double ticks) => ticks * Unit.foot.ticksPerUnit;
        expect(
          ladder.lowered(Area(squareTicksOver(Length.maxTicks.toDouble()))),
          const Length(Length.maxTicks, unit: Unit.foot),
        );
        for (final sign in [1, -1]) {
          expect(
            ladder.lowered(Area(squareTicksOver(sign * Length.maxTicks * 2.0))),
            isNull,
          );
        }
      });

      test('CA-1638, rule B3: a converted value is raised from what it holds '
          'and never from its shown digits: 12ft² reads 1.33yd² and is '
          'raised to 36ft³, 1ft reads 0.33yd and is raised to 3ft²', () {
        const twelveSquareFeet = Area(12.0 * 768 * 768, unit: Unit.yard);
        final volume = ladder.press(
          tokens: const [Token(digits: '1.33', unit: Unit.yard, power: 2)],
          value: twelveSquareFeet,
          key: Unit.yard,
        );
        expect((volume as UnitKeyRaised).tokens, const [
          Token(digits: '1.33', unit: Unit.yard, power: 3),
        ]);
        final cubed = volume.value as Volume;
        expect(cubed.unit, Unit.yard);
        expect(cubed.cubicFeet, closeTo(36, 1e-9));

        final area = ladder.press(
          tokens: const [Token(digits: '0.33', unit: Unit.yard)],
          value: const Length(768, unit: Unit.yard),
          key: Unit.yard,
        );
        final squared = (area as UnitKeyRaised).value as Area;
        expect(squared.unit, Unit.yard);
        expect(squared.squareFeet, closeTo(3, 1e-9));
      });

      test('a raised value keeps its exact amount: 1/3yd raised to yd² and '
          'then to yd³, in square inches and in cubic feet', () {
        final area = ladder.press(
          tokens: const [Token(digits: '0.33', unit: Unit.yard)],
          value: const Length.exact(Rational(12), unit: Unit.yard),
          key: Unit.yard,
        );
        final squared = (area as UnitKeyRaised).value as Area;
        expect(squared.exactSquareInches, const Rational(432));

        final volume = ladder.press(
          tokens: const [Token(digits: '0.33', unit: Unit.yard, power: 2)],
          value: squared,
          key: Unit.yard,
        );
        final cubed = (volume as UnitKeyRaised).value as Volume;
        expect(cubed.exactCubicFeet, const Rational(9));
      });

      test('a value with no exact amount is raised without one: a length '
          'made with a trig key, and an area that has none', () {
        final area = ladder.press(
          tokens: const [Token(digits: '5', unit: Unit.foot)],
          value: Length.computed(5.0 * Length.ticksPerFoot, unit: Unit.foot),
          key: Unit.foot,
        );
        final squared = (area as UnitKeyRaised).value as Area;
        expect(squared.exactSquareInches, isNull);

        final volume = ladder.press(
          tokens: const [Token(digits: '5', unit: Unit.foot, power: 2)],
          value: squared,
          key: Unit.foot,
        );
        final cubed = (volume as UnitKeyRaised).value as Volume;
        expect(cubed.exactCubicFeet, isNull);
      });

      test('a raise whose exact amount outgrows the fraction keeps the '
          'amount without it', () {
        const lastExact = Rational.maxMagnitude - 1;
        final area = ladder.press(
          tokens: const [Token(digits: '0.03', unit: Unit.yard)],
          value: const Length.exact(
            Rational(lastExact, lastExact - 2),
            unit: Unit.yard,
          ),
          key: Unit.yard,
        );
        final squared = (area as UnitKeyRaised).value as Area;
        expect(squared.exactSquareInches, isNull);
        expect(squared.squareFeet, closeTo(0.25, 1e-9));
      });

      test('zero is raised to zero', () {
        final raised = press(const [
          Token(digits: '0', unit: Unit.yard),
        ], Unit.yard);
        expect((raised as UnitKeyRaised).value, const Area(0, unit: Unit.yard));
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
            alternative: Volume(2106, unit: Unit.yard, firstMadeIn: Unit.foot),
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
            Volume(2106, unit: Unit.inch, firstMadeIn: Unit.yard),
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

    group('a converted value is written as its chip on the strip is '
        '(CA-1644)', () {
      const formatter = QuantityFormatter();

      Quantity valueOf(List<Token> tokens) {
        final value = parser.parse(tokens);
        if (value == null) throw StateError('test tokens must be finished');
        return value;
      }

      List<Token> tokensAfter(List<Token> tokens, Unit key) =>
          (press(tokens, key) as UnitKeyConverted).tokens;

      test('1m reads 39-3/8in after [Inch] and 3ft 3-3/8in after [Feet]', () {
        const metre = [Token(digits: '1', unit: Unit.metre)];
        expect(tokensAfter(metre, Unit.inch), const [
          Token(digits: '39', unit: Unit.inch),
          Token(digits: '3', denominator: '8', unit: Unit.inch),
        ]);
        expect(tokensAfter(metre, Unit.foot), const [
          Token(digits: '3', unit: Unit.foot),
          Token(digits: '3', unit: Unit.inch),
          Token(digits: '3', denominator: '8', unit: Unit.inch),
        ]);
      });

      test('39-3/8in made from 1m reads 39.37in after [Inch], and 3ft 3-3/8in '
          'after [Feet], never 3.28ft', () {
        const tokens = [
          Token(digits: '39', unit: Unit.inch),
          Token(digits: '3', denominator: '8', unit: Unit.inch),
        ];
        final value = valueOf(const [Token(digits: '1', unit: Unit.metre)]);
        final inches = (value as Length).spelledIn(Unit.inch);
        expect(
          ladder.press(tokens: tokens, value: inches, key: Unit.inch),
          UnitKeyConverted(inches, const [
            Token(digits: '39.37', unit: Unit.inch),
          ]),
        );
        expect(
          ladder.press(tokens: tokens, value: inches, key: Unit.foot),
          UnitKeyConverted(inches.spelledIn(Unit.footInch), const [
            Token(digits: '3', unit: Unit.foot),
            Token(digits: '3', unit: Unit.inch),
            Token(digits: '3', denominator: '8', unit: Unit.inch),
          ]),
        );
      });

      test('[Inch] on 1/64in reads 0.016in', () {
        expect(
          tokensAfter(const [
            Token(digits: '1', denominator: '64', unit: Unit.inch),
          ], Unit.inch),
          const [Token(digits: '0.016', unit: Unit.inch)],
        );
      });

      test('[Inch] on a length no fraction can show reads decimal inches, '
          'never 0in: 0.5mm reads 0.02in', () {
        expect(
          tokensAfter(const [
            Token(digits: '0.5', unit: Unit.millimetre),
          ], Unit.inch),
          const [Token(digits: '0.02', unit: Unit.inch)],
        );
      });

      test('a small volume keeps two digits: 2ft³ reads 0.074yd³, 3.375ft³ '
          'reads 0.13yd³ (row 17), and 10bf reads 0.83ft³', () {
        expect(
          tokensAfter(const [
            Token(digits: '3.375', unit: Unit.foot, power: 3),
          ], Unit.yard),
          const [Token(digits: '0.13', unit: Unit.yard, power: 3)],
        );
        expect(
          tokensAfter(const [
            Token(digits: '2', unit: Unit.foot, power: 3),
          ], Unit.yard),
          const [Token(digits: '0.074', unit: Unit.yard, power: 3)],
        );
        expect(
          tokensAfter(const [
            Token(digits: '10', unit: Unit.boardFoot),
          ], Unit.foot),
          const [Token(digits: '0.83', unit: Unit.foot, power: 3)],
        );
      });

      test('a weight reads as its chip: 78lbs is 0.039 ton', () {
        final value =
            valueOf(const [Token(digits: '78', unit: Unit.pound)]) as Weight;
        final tokens = tokensAfter(const [
          Token(digits: '78', unit: Unit.pound),
        ], Unit.ton);
        expect(tokens, const [
          Token(digits: '0.039', unit: Unit.ton, unitAfterSpace: true),
        ]);
        expect(
          EntryBuffer(tokens).text,
          formatter.format(value.spelledIn(Unit.ton)),
        );
      });

      test('the fraction and the metre follow the settings', () {
        const halves = UnitLadder(
          preferences: CalculatorPreferences(
            fractionResolution: FractionResolution.half,
            metreDisplay: MetreDisplay.threeDecimals,
          ),
        );
        const metre = [Token(digits: '1', unit: Unit.metre)];
        const foot = [Token(digits: '1', unit: Unit.foot)];
        final inches = halves.press(
          tokens: metre,
          value: valueOf(metre),
          key: Unit.inch,
        );
        final metres = halves.press(
          tokens: foot,
          value: valueOf(foot),
          key: Unit.metre,
        );
        expect((inches as UnitKeyConverted).tokens, const [
          Token(digits: '39', unit: Unit.inch),
          Token(digits: '1', denominator: '2', unit: Unit.inch),
        ]);
        expect((metres as UnitKeyConverted).tokens, const [
          Token(digits: '0.305', unit: Unit.metre),
        ]);
      });
    });

    group('spell', () {
      test('reads inches as one decimal number and the rest as the strip '
          'does', () {
        final inches = Length.exact(const Rational(5000, 127), unit: Unit.inch);
        expect(ladder.spell(inches), const [
          Token(digits: '39.37', unit: Unit.inch),
        ]);
        expect(ladder.spell(const Length(14336, unit: Unit.yard)), const [
          Token(digits: '6.22', unit: Unit.yard),
        ]);
      });
    });

    test('is equal to another ladder with the same settings', () {
      final system = MeasurementSystem.values.byName('imperial');
      expect(
        UnitLadder(preferences: CalculatorPreferences(system: system)),
        ladder,
      );
      expect(
        const UnitLadder(
          preferences: CalculatorPreferences(
            tonDefinition: TonDefinition.longTon,
          ),
        ),
        isNot(equals(ladder)),
      );
    });

    test('writes a ton by the definition it was read with', () {
      const longTon = UnitLadder(
        preferences: CalculatorPreferences(
          tonDefinition: TonDefinition.longTon,
        ),
      );
      const tokens = [Token(digits: '2240', unit: Unit.pound)];
      final value = const QuantityParser(poundsPerTon: 2240).parse(tokens);
      expect(
        longTon.press(tokens: tokens, value: value!, key: Unit.ton),
        UnitKeyConverted(const Weight(224000, unit: Unit.ton), const [
          Token(digits: '1', unit: Unit.ton, unitAfterSpace: true),
        ]),
      );
    });
  });
}
