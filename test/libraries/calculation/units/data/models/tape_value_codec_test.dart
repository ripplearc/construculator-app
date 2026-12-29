import 'package:construculator/libraries/calculation/data/models/tape_value_codec.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Matcher unreadable(String where) => throwsA(
    isA<FormatException>().having(
      (e) => e.message,
      'message',
      'Unreadable tape: $where',
    ),
  );

  group('TapeValueCodec quantities', () {
    test('every kind of quantity round-trips at full precision, in the unit '
        'it was spelled in', () {
      final values = <Quantity>[
        const Length(16896, unit: Unit.foot),
        const Length(14336, unit: Unit.footInch),
        const Length.exact(Rational(6000, 127), unit: Unit.millimetre),
        Length.computed(18.38 * Length.ticksPerFoot + 0.3, unit: Unit.foot),
        const Length(-1260, unit: Unit.centimetre),
        Area(410.67 * 4096 * 144, unit: Unit.foot),
        const Area(43560 * 4096 * 144, unit: Unit.acre),
        const Volume(960, unit: Unit.yard),
        const Volume(50.1751 / 12, unit: Unit.boardFoot),
        const Weight(292000, unit: Unit.ton),
        const Weight(1620, unit: Unit.kilogram),
        const Angle(38.5),
        const Angle(38.05, spelling: AngleSpelling.degreesMinutesSeconds),
        const Angle(-0.5),
        const Scalar(13.25),
        const Scalar(0.013, decimals: 3),
        const Scalar(12, padsDecimals: true),
        const Scalar(0),
        const Length(0, unit: Unit.inch),
        const Money(19680000),
        const Money(2306.5),
      ];
      for (final value in values) {
        final json = TapeValueCodec.quantity(value);
        final read = TapeValueCodec.quantityFrom(json, 'value');
        expect(read, value, reason: '$value');
        expect(read.runtimeType, value.runtimeType, reason: '$value');
        if (value is Scalar) {
          expect((read as Scalar).decimals, value.decimals);
          expect(read.padsDecimals, value.padsDecimals);
        }
        if (value is Angle) {
          expect((read as Angle).spelling, value.spelling);
        }
      }
    });

    test('a length is written as its exact inches, so a metric length and '
        'a computed one lose nothing', () {
      expect(
        TapeValueCodec.quantity(
          const Length.exact(Rational(6000, 127), unit: Unit.millimetre),
        ),
        {'dim': 'length', 'inches': '6000/127', 'unit': 'millimetre'},
      );
      expect(TapeValueCodec.quantity(const Length(16896, unit: Unit.foot)), {
        'dim': 'length',
        'inches': '16896/64',
        'unit': 'foot',
      });
      final computed = Length.computed(1234.5678, unit: Unit.foot);
      final read =
          TapeValueCodec.quantityFrom(
                TapeValueCodec.quantity(computed),
                'value',
              )
              as Length;
      expect(read.inches, computed.inches);
      expect(read.preciseTicks, computed.preciseTicks);
      expect(read.unroundedTicks, 1234.5678);
      final typed =
          TapeValueCodec.quantityFrom(
                TapeValueCodec.quantity(const Length(16896, unit: Unit.foot)),
                'value',
              )
              as Length;
      expect(typed.unroundedTicks, isNull);
    });

    test('an area, a volume, a weight and a bare number keep the exact value '
        'they have, and one kept as a double has none', () {
      const third = Rational(1, 3);
      Rational? exactOf(Quantity value) => switch (value) {
        Area(:final exactSquareInches) => exactSquareInches,
        Volume(:final exactCubicFeet) => exactCubicFeet,
        Weight(:final exactHundredthsOfPound) => exactHundredthsOfPound,
        Scalar(:final exact) => exact,
        Length() || Angle() || Money() => null,
      };
      Rational? readBack(Quantity value) => exactOf(
        TapeValueCodec.quantityFrom(TapeValueCodec.quantity(value), 'value'),
      );
      for (final (exact, rounded) in const [
        (
          Area(4096 / 3, unit: Unit.metre, exactSquareInches: third),
          Area(4096 / 3, unit: Unit.metre),
        ),
        (
          Volume(1 / 3, unit: Unit.yard, exactCubicFeet: third),
          Volume(1 / 3, unit: Unit.yard),
        ),
        (
          Weight(1 / 3, unit: Unit.kilogram, exactHundredthsOfPound: third),
          Weight(1 / 3, unit: Unit.kilogram),
        ),
        (Scalar(1 / 3, exact: third), Scalar(1 / 3)),
      ]) {
        expect(readBack(exact), third, reason: '$exact');
        expect(readBack(rounded), isNull, reason: '$rounded');
        expect(TapeValueCodec.quantity(rounded), isNot(contains('exact')));
      }
      expect(
        () => TapeValueCodec.quantityFrom({
          'dim': 'area',
          'value': 2,
          'exact': '1/0',
          'unit': 'foot',
        }, 'value'),
        unreadable('value.exact'),
      );
    });

    test('a bare number keeps an exact value too long for a Rational, so it '
        'reads the same once it is opened again', () {
      final wide = (BigInt.parse('10000000200000001'), BigInt.from(10).pow(10));
      final number = Scalar(wide.$1 / wide.$2, wideExact: wide);
      final reopened = TapeValueCodec.quantityFrom(
        TapeValueCodec.quantity(number),
        'value',
      );
      expect((reopened as Scalar).wideExact, wide);
      expect(
        TapeValueCodec.quantity(const Scalar(2)),
        isNot(contains('wideExact')),
      );
    });

    test('a long exact value that is no fraction, or not the magnitude beside '
        'it, is unreadable', () {
      for (final exact in [
        '3',
        '3/x',
        '3/0',
        '-6/-2',
        '-3/1',
        '3000001/1000000',
      ]) {
        expect(
          () => TapeValueCodec.quantityFrom({
            ...TapeValueCodec.quantity(const Scalar(3)),
            'wideExact': exact,
          }, 'value'),
          unreadable('value.wideExact'),
          reason: exact,
        );
      }
    });

    test('an exact value that is not the magnitude beside it is unreadable, '
        'so no step divides by a zero the magnitude does not show', () {
      Quantity read(String kind, num value, String exact) =>
          TapeValueCodec.quantityFrom({
            'dim': kind,
            'value': value,
            'exact': exact,
            if (kind != 'scalar') 'unit': kind == 'weight' ? 'pound' : 'foot',
            if (kind == 'scalar') ...{'decimals': null, 'pads': false},
          }, 'value');
      for (final (kind, value) in [
        ('area', 4096 * 5),
        ('volume', 5),
        ('weight', 5),
        ('scalar', 5),
      ]) {
        expect(read(kind, value, '5/1'), isA<Quantity>(), reason: kind);
        for (final exact in ['0/1', '-5/1', '5000001/1000000']) {
          expect(
            () => read(kind, value, exact),
            unreadable('value.exact'),
            reason: '$kind $exact',
          );
        }
        expect(
          () => read(kind, 0, '1/3'),
          unreadable('value.exact'),
          reason: '$kind 0',
        );
        expect(read(kind, 0, '0/1'), isA<Quantity>(), reason: kind);
        expect(read(kind, -value, '-5/1'), isA<Quantity>(), reason: kind);
      }
    });

    test('a length a trig number scaled keeps its mark, and a typed one has '
        'none', () {
      bool readBack(Length value) =>
          (TapeValueCodec.quantityFrom(TapeValueCodec.quantity(value), 'value')
                  as Length)
              .cameThroughDoubleMath;
      const inches = Rational(10, 3);
      expect(
        readBack(
          const Length.exact(
            inches,
            unit: Unit.metre,
            cameThroughDoubleMath: true,
          ),
        ),
        isTrue,
      );
      const typed = Length.exact(inches, unit: Unit.metre);
      expect(readBack(typed), isFalse);
      expect(TapeValueCodec.quantity(typed), isNot(contains('double')));
      expect(
        TapeValueCodec.quantity(Length.computed(1.5, unit: Unit.metre)),
        isNot(contains('double')),
      );
      expect(
        () => TapeValueCodec.quantityFrom({
          'dim': 'length',
          'inches': '1/1',
          'double': 1,
          'unit': 'foot',
        }, 'value'),
        unreadable('value.double'),
      );
    });

    test('a worked-out length keeps its mark and its first unit, and one saved '
        'without them reads as a typed length first made in its unit', () {
      for (final length in [
        const Length.exact(
          Rational(10, 3),
          unit: Unit.metre,
          isWorkedOut: true,
        ),
        Length.computed(1.5, unit: Unit.metre),
      ]) {
        final read =
            TapeValueCodec.quantityFrom(
                  TapeValueCodec.quantity(length.spelledIn(Unit.yard)),
                  'value',
                )
                as Length;
        expect(read, length.spelledIn(Unit.yard));
        expect(read.isWorkedOut, isTrue);
        expect(read.firstMadeIn, Unit.metre);
      }
      final typedLong = Length.computed(
        1.5,
        unit: Unit.metre,
        isWorkedOut: false,
      );
      final readLong =
          TapeValueCodec.quantityFrom(
                TapeValueCodec.quantity(typedLong),
                'value',
              )
              as Length;
      expect(readLong.isWorkedOut, isFalse);
      const typed = Length.exact(Rational(10, 3), unit: Unit.metre);
      final json = TapeValueCodec.quantity(typed);
      expect(json, isNot(contains('worked')));
      expect(json, isNot(contains('first')));
      final read = TapeValueCodec.quantityFrom(json, 'value') as Length;
      expect(read.isWorkedOut, isFalse);
      expect(read.firstMadeIn, Unit.metre);
      expect(
        () => TapeValueCodec.quantityFrom({...json, 'worked': 1}, 'value'),
        unreadable('value.worked'),
      );
      expect(
        () => TapeValueCodec.quantityFrom({...json, 'first': 'acre'}, 'value'),
        unreadable('value.first.unit'),
      );
    });

    test('a length of nothing is written as a fraction of zero inches and '
        'reads back as zero', () {
      final json = TapeValueCodec.quantity(const Length(0, unit: Unit.inch));
      expect(json['inches'], '0/64');
      final read = TapeValueCodec.quantityFrom(json, 'value') as Length;
      expect(read.inches.isZero, isTrue);
      expect(read, const Length(0, unit: Unit.inch));
    });

    test('a magnitude written as a whole number reads as the same bare '
        'number', () {
      expect(
        TapeValueCodec.quantityFrom({
          'dim': 'scalar',
          'value': 2,
          'pads': false,
        }, 'value'),
        const Scalar(2),
      );
    });

    test('a bare number and an angle carry no unit', () {
      expect(TapeValueCodec.quantity(const Scalar(2)), {
        'dim': 'scalar',
        'value': 2.0,
        'decimals': null,
        'pads': false,
      });
      expect(TapeValueCodec.quantity(const Angle(90)), {
        'dim': 'angle',
        'value': 90.0,
        'spelling': 'degrees',
      });
    });

    test('an area or a volume a unit tap wrote in another unit keeps the unit '
        'it was first made in through the row, and one never tapped writes '
        'no such unit (row 624)', () {
      const squareTicksPerSquareFoot =
          Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;
      const madeInFeet = Area(100.0 * squareTicksPerSquareFoot);
      final inYards = madeInFeet.spelledIn(Unit.yard);
      final landedInYards = const Volume(450).spelledIn(Unit.yard);

      expect(TapeValueCodec.quantity(inYards), {
        'dim': 'area',
        'value': 100.0 * squareTicksPerSquareFoot,
        'unit': 'yard',
        'first': 'foot',
      });
      expect(TapeValueCodec.quantity(madeInFeet), isNot(contains('first')));
      expect(
        TapeValueCodec.quantity(const Volume(450)),
        isNot(contains('first')),
      );
      final restored = [
        for (final value in [inYards, landedInYards])
          TapeValueCodec.quantityFrom(
            TapeValueCodec.quantity(value),
            'chips[0].value',
          ),
      ];

      expect(restored, [inYards, landedInYards]);
      expect((restored.first as Area).firstMadeIn, Unit.foot);
      expect((restored.last as Volume).firstMadeIn, Unit.foot);
      expect((restored.last as Volume).unit, Unit.yard);
    });

    test('a volume keeps the unit it was first shown in through the row, so a '
        'restored cost is the same: 450ft³ that landed in yd³ and that Feet '
        'wrote back names yd³ and costs \$2,500.50, a 50ft³ first shown in '
        'ft³ that Yards wrote in yd³ names ft³, and a row without the unit '
        'reads as first shown in the unit it is spelled in (row 624)', () {
      const rates = [
        CostRate(unit: RateUnit.cubicFoot, dollars: 6.5),
        CostRate(unit: RateUnit.cubicYard, dollars: 150),
      ];
      final landed = const Volume(
        450,
      ).shownAsAnswerUnder(MeasurementSystem.imperial);
      final backInFeet = landed.spelledIn(Unit.foot);
      final inYards = const Volume(50).spelledIn(Unit.yard);
      Volume restored(Volume value) =>
          TapeValueCodec.quantityFrom(
                TapeValueCodec.quantity(value),
                'chips[0].value',
              )
              as Volume;
      String cost(Volume value) => const QuantityFormatter().format(
        const Trades().costFor(value, rates)!.cost,
      );

      expect(TapeValueCodec.quantity(landed), {
        'dim': 'volume',
        'value': 450.0,
        'unit': 'yard',
        'first': 'foot',
      });
      expect(TapeValueCodec.quantity(backInFeet), {
        'dim': 'volume',
        'value': 450.0,
        'unit': 'foot',
        'shown': 'yard',
      });
      for (final value in [landed, backInFeet, inYards]) {
        expect(restored(value), value);
      }
      expect(cost(restored(landed)), '\$2,500.50');
      expect(cost(restored(backInFeet)), '\$2,500.50');
      expect(cost(restored(inYards)), '\$325.00');
      final older = TapeValueCodec.quantityFrom({
        'dim': 'volume',
        'value': 450,
        'unit': 'yard',
        'first': 'foot',
      }, 'chips[0].value');
      expect((older as Volume).firstShownIn, Unit.yard);
      expect(
        () => TapeValueCodec.quantityFrom({
          'dim': 'volume',
          'value': 1,
          'unit': 'yard',
          'shown': 'pound',
        }, 'chips[0].value'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('chips[0].value.shown'),
          ),
        ),
      );
    });

    test('a restored 100ft² that Yards wrote as 11.11yd² is still priced at '
        'the ft² rate, \$1,230.00, never the \$1,366.67 of 11.11yd² at '
        '\$123.00/yd², and a row with no first unit reads as made in the unit '
        'it is spelled in (row 624: a unit tap never changes the cost)', () {
      const squareTicksPerSquareFoot =
          Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;
      const rates = [
        CostRate(unit: RateUnit.squareFoot, dollars: 12.3),
        CostRate(unit: RateUnit.squareYard, dollars: 123),
      ];
      final inYards = const Area(
        100.0 * squareTicksPerSquareFoot,
      ).spelledIn(Unit.yard);

      final restored = TapeValueCodec.quantityFrom(
        TapeValueCodec.quantity(inYards),
        'chips[0].value',
      );
      final older = TapeValueCodec.quantityFrom({
        'dim': 'area',
        'value': 100.0 * squareTicksPerSquareFoot,
        'unit': 'yard',
      }, 'chips[0].value');

      expect(
        const QuantityFormatter().format(
          const Trades().costFor(restored, rates)!.cost,
        ),
        '\$1,230.00',
      );
      expect((older as Area).firstMadeIn, Unit.yard);
    });

    test('a first unit of another dimension, or of no unit, is unreadable and '
        'names where, while a first unit of the value\'s own dimension, an '
        'acre or board feet, reads', () {
      final acres = TapeValueCodec.quantityFrom({
        'dim': 'area',
        'value': 1,
        'unit': 'foot',
        'first': 'acre',
      }, 'chips[0].value');
      final boardFeet = TapeValueCodec.quantityFrom({
        'dim': 'volume',
        'value': 1,
        'unit': 'foot',
        'first': 'boardFoot',
      }, 'chips[0].value');
      expect((acres as Area).firstMadeIn, Unit.acre);
      expect((boardFeet as Volume).firstMadeIn, Unit.boardFoot);
      for (final json in [
        {'dim': 'area', 'value': 1, 'unit': 'yard', 'first': 'pound'},
        {'dim': 'volume', 'value': 1, 'unit': 'yard', 'first': 'cubit'},
        {'dim': 'volume', 'value': 1, 'unit': 'yard', 'first': 3},
      ]) {
        expect(
          () => TapeValueCodec.quantityFrom(json, 'chips[0].value'),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              contains('chips[0].value.first'),
            ),
          ),
          reason: '$json',
        );
      }
    });

    test('a quantity that cannot be read names where, as a format error', () {
      final bad = <Object?>[
        null,
        'length',
        {'dim': 'cubit', 'value': 1},
        {'dim': 'length', 'inches': '1/0', 'unit': 'foot'},
        {'dim': 'length', 'inches': '12', 'unit': 'foot'},
        {'dim': 'length', 'inches': 'a/b', 'unit': 'foot'},
        {'dim': 'length', 'inches': '12/-1', 'unit': 'foot'},
        {'dim': 'length', 'inches': '1/2/3', 'unit': 'foot'},
        {'dim': 'length', 'inches': '12345678901234567890/1', 'unit': 'foot'},
        {'dim': 'length', 'inches': '12/1', 'unit': 'cubit'},
        {'dim': 'length', 'inches': '12/1'},
        {'dim': 'area', 'value': 'wide', 'unit': 'foot'},
        {'dim': 'volume', 'value': 1, 'unit': 7},
        {'dim': 'weight', 'value': null, 'unit': 'ton'},
        {'dim': 'angle', 'value': 1, 'spelling': 'radians'},
        {'dim': 'scalar', 'value': 1, 'decimals': 'two', 'pads': false},
        {'dim': 'scalar', 'value': 1, 'pads': 'no'},
        {'dim': 'scalar', 'value': 1, 'decimals': 21, 'pads': true},
        {'dim': 'length', 'inches': '9007199254740993/1', 'unit': 'foot'},
        {'dim': 'length', 'inches': '9223372036854775807/1', 'unit': 'foot'},
        {'dim': 'length', 'inches': '12/1', 'unit': 'pound'},
        {'dim': 'weight', 'value': 1, 'unit': 'foot'},
        {'dim': 'area', 'value': 1, 'unit': 'kilogram'},
        {'dim': 'area', 'value': 1, 'unit': 'footInch'},
        {'dim': 'volume', 'value': 1, 'unit': 'footInch'},
        {'dim': 'volume', 'value': 1, 'unit': 'acre'},
        {'dim': 'length', 'inches': '12/1', 'unit': 'boardFoot'},
      ];
      for (final json in bad) {
        expect(
          () => TapeValueCodec.quantityFrom(json, 'chips[0].value'),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              startsWith('Unreadable tape: chips[0].value'),
            ),
          ),
          reason: '$json',
        );
      }
    });
  });

  group('TapeValueCodec numbers the engine cannot hold', () {
    test('a length fraction whose numerator or denominator passes the '
        'engine\'s limit of 2^53 is unreadable, and one at the limit '
        'reads', () {
      for (final inches in [
        '9007199254740993/1',
        '-9007199254740993/1',
        '9223372036854775807/1',
        '-9223372036854775808/1',
        '1/9007199254740993',
        '1/9223372036854775807',
      ]) {
        expect(
          () => TapeValueCodec.quantityFrom({
            'dim': 'length',
            'inches': inches,
            'unit': 'foot',
          }, 'value'),
          unreadable('value.inches'),
          reason: inches,
        );
      }
      for (final (inches, read) in [
        ('9007199254740992/1', const Rational(Rational.maxMagnitude)),
        ('-9007199254740992/1', const Rational(-Rational.maxMagnitude)),
        ('1/9007199254740992', const Rational(1, Rational.maxMagnitude)),
      ]) {
        expect(
          (TapeValueCodec.quantityFrom({
                    'dim': 'length',
                    'inches': inches,
                    'unit': 'foot',
                  }, 'value')
                  as Length)
              .inches,
          read,
          reason: inches,
        );
      }
    });

    test('the ticks of a computed length outside the limit, or not a number, '
        'are unreadable, and the limit itself is read', () {
      Quantity read(Object ticks) => TapeValueCodec.quantityFrom({
        'dim': 'length',
        'inches': '1/1',
        'ticks': ticks,
        'unit': 'inch',
      }, 'value');
      for (final ticks in [
        double.nan,
        double.infinity,
        Length.maxTicks * 2.0,
        -Length.maxTicks * 2.0,
        '64',
      ]) {
        expect(() => read(ticks), unreadable('value.ticks'), reason: '$ticks');
      }
      expect((read(Length.maxTicks) as Length).ticks, Length.maxTicks);
    });

    test('a magnitude that is not finite is unreadable, whatever its '
        'dimension', () {
      for (final dimension in ['area', 'volume', 'weight', 'angle', 'scalar']) {
        for (final value in [
          double.infinity,
          double.negativeInfinity,
          double.nan,
        ]) {
          expect(
            () => TapeValueCodec.quantityFrom({
              'dim': dimension,
              'value': value,
              'unit': dimension == 'weight' ? 'pound' : 'foot',
              'spelling': 'degrees',
              'pads': false,
            }, 'value'),
            unreadable('value.value'),
            reason: '$dimension $value',
          );
        }
      }
    });

    test('a count saved with decimals of its own reads as the same count '
        'made today (CA-1639)', () {
      final read = TapeValueCodec.quantityFrom({
        'dim': 'scalar',
        'value': 5.625,
        'decimals': 2,
        'pads': true,
      }, 'value');
      expect(read, const Scalar(5.625, padsDecimals: true));
    });

    test('a bare number\'s decimals outside 0 to 20 are unreadable, and '
        'both ends read', () {
      for (final decimals in [-1, 21, 9223372036854775807]) {
        expect(
          () => TapeValueCodec.quantityFrom({
            'dim': 'scalar',
            'value': 1,
            'decimals': decimals,
            'pads': false,
          }, 'value'),
          unreadable('value.decimals'),
          reason: '$decimals',
        );
      }
      for (final decimals in [0, 20]) {
        expect(
          TapeValueCodec.quantityFrom({
            'dim': 'scalar',
            'value': 1,
            'decimals': decimals,
            'pads': false,
          }, 'value'),
          Scalar(1, decimals: decimals),
        );
      }
    });

    test('a token\'s power outside 1 to 3 is unreadable, and every power '
        'of the ladder reads', () {
      for (final power in [0, -1, 4]) {
        expect(
          () => TapeValueCodec.entryFrom([
            {'n': '3', 'unit': 'foot', 'p': power},
          ], 'tokens'),
          unreadable('tokens[0].p'),
          reason: '$power',
        );
      }
      for (final power in [1, 2, 3]) {
        expect(
          TapeValueCodec.entryFrom([
            {'n': '3', 'unit': 'foot', 'p': power},
          ], 'tokens').tokens.single.power,
          power,
        );
      }
    });
  });

  group('TapeValueCodec entries', () {
    test('an entry round-trips token for token: digits, a fraction, a unit '
        'with its power, an angle\'s parts and a re-spelling', () {
      const entries = [
        EntryBuffer(),
        EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
        EntryBuffer([
          Token(digits: '18', unit: Unit.foot),
          Token(digits: '8', unit: Unit.inch),
        ]),
        EntryBuffer([Token(digits: '3', denominator: '16', unit: Unit.inch)]),
        EntryBuffer([Token(digits: '410.67', unit: Unit.foot, power: 2)]),
        EntryBuffer([Token(digits: '960', unit: Unit.yard, power: 3)]),
        EntryBuffer([Token(digits: '38', minutes: '30', seconds: '00')]),
        EntryBuffer([Token(digits: '38', minutes: '7')]),
        EntryBuffer([
          Token(digits: '6.222', unit: Unit.yard, typedAs: '18ft 8in'),
        ]),
        EntryBuffer([Token(digits: '0.65')]),
        EntryBuffer([Token(digits: '0.65', startedWithPoint: true)]),
        EntryBuffer([Token(digits: '1', unit: Unit.ton, unitAfterSpace: true)]),
        EntryBuffer([Token(digits: '1', unit: Unit.ton)]),
        EntryBuffer([
          Token(digits: '5000', unit: Unit.yard, groupsThousands: true),
        ]),
        EntryBuffer([Token(digits: '5000', unit: Unit.yard)]),
      ];
      for (final entry in entries) {
        final json = TapeValueCodec.entry(entry);
        expect(
          TapeValueCodec.entryFrom(json, 'tokens'),
          entry,
          reason: '$entry',
        );
      }
    });

    test('a token is written field for field, with its power', () {
      expect(
        TapeValueCodec.entry(
          const EntryBuffer([
            Token(digits: '3', denominator: '16', unit: Unit.inch, power: 1),
          ]),
        ),
        [
          {
            'n': '3',
            'd': '16',
            'unit': 'inch',
            'p': 1,
            'm': null,
            's': null,
            't': null,
          },
        ],
      );
    });

    test('the space of "1 ton" is written as sp, and a ton typed without it '
        'writes nothing', () {
      expect(
        [
          for (final spaced in [true, false])
            TapeValueCodec.entry(
              EntryBuffer([
                Token(digits: '1', unit: Unit.ton, unitAfterSpace: spaced),
              ]),
            ).single['sp'],
        ],
        [true, null],
      );
      expect(
        TapeValueCodec.entry(
          const EntryBuffer([Token(digits: '1', unit: Unit.ton)]),
        ).single.containsKey('sp'),
        isFalse,
      );
    });

    test('the words of an amount too small to show are written as w over the '
        '0 it rounds to, and a typed 0 or a tape saved before has none', () {
      final [converted, typed] = [
        for (final words in ['Under 0.0001', null])
          TapeValueCodec.entry(
            EntryBuffer([Token(digits: '0', unit: Unit.yard, words: words)]),
          ),
      ];
      expect(converted.single['n'], '0');
      expect(converted.single['w'], 'Under 0.0001');
      expect(typed.single.containsKey('w'), isFalse);
      expect(
        TapeValueCodec.entryFrom(converted, 'tokens').text,
        'Under 0.0001yd',
      );
      expect(TapeValueCodec.entryFrom(typed, 'tokens').text, '0yd');
      expect(
        () => TapeValueCodec.entryFrom([
          {...converted.single, 'w': 1},
        ], 'tokens'),
        throwsFormatException,
      );
    });

    test('the separator of "5,000yd" is written as gt over plain digits, and '
        'a typed 5000yd or a tape saved before has none', () {
      final [converted, typed] = [
        for (final grouped in [true, false])
          TapeValueCodec.entry(
            EntryBuffer([
              Token(digits: '5000', unit: Unit.yard, groupsThousands: grouped),
            ]),
          ),
      ];
      expect(converted.single['n'], '5000');
      expect(converted.single['gt'], isTrue);
      expect(typed.single.containsKey('gt'), isFalse);
      expect(TapeValueCodec.entryFrom(converted, 'tokens').text, '5,000yd');
      expect(TapeValueCodec.entryFrom(typed, 'tokens').text, '5000yd');
      expect(
        () => TapeValueCodec.entryFrom([
          {...converted.single, 'gt': 'yes'},
        ], 'tokens'),
        throwsFormatException,
      );
    });

    test('a token written without a power reads with the power of one', () {
      expect(
        TapeValueCodec.entryFrom([
          {'n': '22', 'unit': 'foot'},
        ], 'tokens'),
        const EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
      );
      expect(
        TapeValueCodec.entryFrom([
          {'n': '22', 'unit': 'foot'},
        ], 'tokens').tokens.single.power,
        1,
      );
    });

    test('an entry that cannot be read names where, as a format error', () {
      final bad = <Object?>[
        null,
        {},
        [7],
        [
          {'d': '16'},
        ],
        [
          {'n': 7},
        ],
        [
          {'n': '3', 'unit': 'cubit'},
        ],
        [
          {'n': '3', 'p': 'two'},
        ],
        [
          {'n': '3', 'm': 30},
        ],
        [
          {'n': '1', 'unit': 'ton', 'sp': 7},
        ],
        [
          {'n': '1', 'unit': 'ton', 'sp': null},
        ],
      ];
      for (final json in bad) {
        expect(
          () => TapeValueCodec.entryFrom(json, 'chips[1].tokens'),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              startsWith('Unreadable tape: chips[1].tokens'),
            ),
          ),
          reason: '$json',
        );
      }
    });
  });
}
