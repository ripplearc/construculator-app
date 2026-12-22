import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const converter = UnitConverter();

  List<Quantity> offersFor(
    Quantity value, {
    MeasurementSystem system = MeasurementSystem.imperial,
  }) => converter.offersFor(value, system: system);

  List<Unit> unitsOf(List<Quantity> offers) => [
    for (final offer in offers)
      switch (offer) {
        Length() => offer.unit,
        Area() => offer.unit,
        Volume() => offer.unit,
        Weight() => offer.unit,
        Angle() || Scalar() || Money() => throw StateError('no unit'),
      },
  ];

  group('UnitConverter', () {
    group('offersFor a length', () {
      test('offers 22ft as inches, yards and metres with the same ticks', () {
        const length = Length(16896, unit: Unit.foot);
        final offers = offersFor(length);
        expect(unitsOf(offers), [Unit.inch, Unit.yard, Unit.metre]);
        expect(
          offers,
          everyElement(isA<Length>().having((l) => l.ticks, 'ticks', 16896)),
        );
      });

      test('offers a ft-in compound as inches and metres', () {
        final offers = offersFor(const Length(14336, unit: Unit.footInch));
        expect(unitsOf(offers), [Unit.inch, Unit.metre]);
      });

      test('offers inches as the compound first, then millimetres', () {
        final offers = offersFor(const Length(16896, unit: Unit.inch));
        expect(unitsOf(offers), [Unit.footInch, Unit.millimetre]);
      });

      test('offers yards as the compound and metres', () {
        final offers = offersFor(const Length(2304, unit: Unit.yard));
        expect(unitsOf(offers), [Unit.footInch, Unit.metre]);
      });

      test('offers metres as the compound and inches', () {
        final offers = offersFor(const Length(2520, unit: Unit.metre));
        expect(unitsOf(offers), [Unit.footInch, Unit.inch]);
      });

      test('offers nothing for centimetres and millimetres', () {
        expect(offersFor(const Length(25, unit: Unit.centimetre)), isEmpty);
        expect(offersFor(const Length(3, unit: Unit.millimetre)), isEmpty);
      });
    });

    group('offersFor an area', () {
      const squareTicksPerSquareFoot =
          Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;

      test('offers 16,000ft² in yd², in², m² and, being a lot, acres', () {
        const area = Area(16000.0 * squareTicksPerSquareFoot);
        final offers = offersFor(area);
        expect(unitsOf(offers), [Unit.yard, Unit.inch, Unit.metre, Unit.acre]);
        expect(
          offers,
          everyElement(
            isA<Area>().having(
              (a) => a.squareTicks,
              'squareTicks',
              area.squareTicks,
            ),
          ),
        );
      });

      test('leaves acres out of a 180ft² wall', () {
        const area = Area(180.0 * squareTicksPerSquareFoot);
        expect(unitsOf(offersFor(area)), [Unit.yard, Unit.inch, Unit.metre]);
      });

      test('offers acres from exactly 0.005 acre', () {
        const area = Area(
          0.005 * Area.squareFeetPerAcre * squareTicksPerSquareFoot,
        );
        expect(unitsOf(offersFor(area)), contains(Unit.acre));
      });

      test('row 660: offers acres for 217.8ft² typed or worked out, though '
          '1ft × 217.8ft is 217.79999999999998ft² as a double, and none for '
          '217.79ft²', () {
        for (final (squareFeet, isOffered) in const [
          (217.8, true),
          (217.79999999999998, true),
          (217.79, false),
          (217.7999, false),
        ]) {
          for (final unit in const [Unit.foot, Unit.metre]) {
            expect(
              unitsOf(
                offersFor(
                  Area(squareFeet * squareTicksPerSquareFoot, unit: unit),
                ),
              ).contains(Unit.acre),
              isOffered,
              reason: '$squareFeet in ${unit.name}',
            );
          }
        }
      });

      test('under Metric offers 100cm² the four square units, reading '
          '0.11ft² first', () {
        final ticksPerCentimetre = Unit.centimetre.ticksPerUnit;
        final area = Area(
          100.0 * ticksPerCentimetre * ticksPerCentimetre,
          unit: Unit.centimetre,
        );
        final offers = offersFor(area, system: MeasurementSystem.metric);
        expect(unitsOf(offers), [Unit.foot, Unit.yard, Unit.inch, Unit.metre]);
        expect(
          offers.whereType<Area>().first.squareFeet,
          closeTo(0.1076, 0.0001),
        );
      });

      test('leaves the typed unit out: 2in² is offered in ft², yd², m²', () {
        const area = Area(2.0 * Area.squareTicksPerSquareInch, unit: Unit.inch);
        expect(unitsOf(offersFor(area)), [Unit.foot, Unit.yard, Unit.metre]);
      });

      test('offers an area in acres back in the four square units', () {
        const area = Area(
          1.0 * Area.squareFeetPerAcre * squareTicksPerSquareFoot,
          unit: Unit.acre,
        );
        expect(unitsOf(offersFor(area)), [
          Unit.foot,
          Unit.yard,
          Unit.inch,
          Unit.metre,
        ]);
      });
    });

    group('offersFor a volume', () {
      test('under Metric offers ft³ in yd³, m³ and board feet with the same '
          'cubic feet', () {
        const volume = Volume(2106);
        final offers = offersFor(volume, system: MeasurementSystem.metric);
        expect(unitsOf(offers), [Unit.yard, Unit.metre, Unit.boardFoot]);
        expect(
          offers,
          everyElement(
            isA<Volume>().having((v) => v.cubicFeet, 'cubicFeet', 2106),
          ),
        );
      });

      test('offers a volume raised in millimetres like any other', () {
        const volume = Volume(0.5, unit: Unit.millimetre);
        expect(unitsOf(offersFor(volume)), [
          Unit.foot,
          Unit.yard,
          Unit.metre,
          Unit.boardFoot,
        ]);
      });

      test('leaves out the spelling the value already wears', () {
        const volume = Volume(500 / 12, unit: Unit.boardFoot);
        expect(unitsOf(offersFor(volume)), [Unit.foot, Unit.yard, Unit.metre]);
      });
    });

    group('offersFor a weight', () {
      test('offers each weight unit the readings Section 6 lists', () {
        const expected = {
          Unit.pound: [Unit.kilogram, Unit.ton],
          Unit.kilogram: [Unit.pound, Unit.metricTon],
          Unit.ton: [Unit.pound, Unit.kilogram, Unit.metricTon],
          Unit.metricTon: [Unit.ton, Unit.kilogram, Unit.pound],
        };
        for (final entry in expected.entries) {
          final offers = offersFor(Weight(7800, unit: entry.key));
          expect(unitsOf(offers), entry.value, reason: entry.key.name);
          expect(
            offers,
            everyElement(
              isA<Weight>().having(
                (w) => w.hundredthsOfPound,
                'hundredthsOfPound',
                7800,
              ),
            ),
          );
        }
      });
    });

    test('offers an angle its other spelling with the same degrees', () {
      const degrees = Angle(6.84);
      const dms = Angle(6.84, spelling: AngleSpelling.degreesMinutesSeconds);
      expect(offersFor(degrees), [dms]);
      expect(offersFor(dms), [degrees]);
    });

    test('a pitch keeps its own cycle and gets no offer (Section 6)', () {
      expect(
        offersFor(const Angle(53.13, spelling: AngleSpelling.risePerFoot)),
        isEmpty,
      );
      expect(
        offersFor(const Angle(53.13, spelling: AngleSpelling.grade)),
        isEmpty,
      );
    });

    test('offers nothing for a scalar', () {
      expect(offersFor(const Scalar(78)), isEmpty);
    });

    group('under Imperial, the area list of the product decision of 6 '
        'December 2026 (CA-1073, item 3)', () {
      const squareTicksPerSquareFoot =
          Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;
      final ticksPerMetre = Unit.metre.ticksPerUnit;
      final ticksPerCentimetre = Unit.centimetre.ticksPerUnit;

      test('a metric area offers ft² then yd², and m² when it is in cm², '
          'with no in²: 15.12m² reads 162.75ft² and 18.08yd² (S349)', () {
        final squareMetres = Area(
          15.12 * ticksPerMetre * ticksPerMetre,
          unit: Unit.metre,
        );
        final offers = offersFor(squareMetres);
        expect(unitsOf(offers), [Unit.foot, Unit.yard]);
        expect(
          [for (final offer in offers) const QuantityFormatter().format(offer)],
          ['162.75ft²', '18.08yd²'],
        );

        final squareCentimetres = Area(
          100.0 * ticksPerCentimetre * ticksPerCentimetre,
          unit: Unit.centimetre,
        );
        expect(unitsOf(offersFor(squareCentimetres)), [
          Unit.foot,
          Unit.yard,
          Unit.metre,
        ]);
      });

      test('an area in mm² offers ft², yd² and m² with no in², as m² and cm² '
          'do: 1000mm × 1000mm reads 10.76ft², 1.2yd² and 1m² (R2, review '
          'of 16 December)', () {
        final ticksPerMillimetre = Unit.millimetre.ticksPerUnit;
        final squareMillimetres = Area(
          1000.0 * ticksPerMillimetre * 1000.0 * ticksPerMillimetre,
          unit: Unit.millimetre,
        );
        expect(
          [
            for (final offer in offersFor(squareMillimetres))
              const QuantityFormatter().format(offer),
          ],
          ['10.76ft²', '1.2yd²', '1m²'],
        );
      });

      test('an acre-sized metric area offers acres too, from exactly 0.005 '
          'acre (Section 6), and an imperial one keeps its list (the 18 '
          'October rule is not changed)', () {
        final field = Area(
          10000.0 * ticksPerMetre * ticksPerMetre,
          unit: Unit.metre,
        );
        expect(unitsOf(offersFor(field)), [Unit.foot, Unit.yard, Unit.acre]);
        expect(
          const QuantityFormatter().format(offersFor(field).last),
          '2.4711acre',
        );
        const squareTicksPerAcre =
            Area.squareFeetPerAcre * squareTicksPerSquareFoot;
        expect(
          unitsOf(
            offersFor(const Area(0.005 * squareTicksPerAcre, unit: Unit.metre)),
          ),
          contains(Unit.acre),
        );
        expect(
          unitsOf(
            offersFor(
              const Area(0.0049 * squareTicksPerAcre, unit: Unit.metre),
            ),
          ),
          isNot(contains(Unit.acre)),
        );
        expect(unitsOf(offersFor(Area(16000.0 * squareTicksPerSquareFoot))), [
          Unit.yard,
          Unit.inch,
          Unit.metre,
          Unit.acre,
        ]);
      });

      test('zero, a negative metric area and one that shows as 0 take the '
          'same list', () {
        for (final (squareMetres, texts) in const [
          (0.0, ['0ft²', '0yd²']),
          (-15.12, ['-162.75ft²', '-18.08yd²']),
        ]) {
          final offers = offersFor(
            Area(squareMetres * 2519.685 * 2519.685, unit: Unit.metre),
          );
          expect(
            [
              for (final offer in offers)
                const QuantityFormatter().format(offer),
            ],
            texts,
            reason: '$squareMetres m²',
          );
        }
        expect(
          unitsOf(
            offersFor(Area(0.0001 * 2519.685 * 2519.685, unit: Unit.metre)),
          ),
          [Unit.foot, Unit.yard],
        );
      });

      test('a volume keeps the list of Section 6 at any size: 40ft³, 27ft³ '
          'and the largest volumes offer yd³, m³ and board feet', () {
        for (final cubicFeet in const [40.0, 27.0, 26.999, 27000000.0]) {
          expect(unitsOf(offersFor(Volume(cubicFeet))), [
            Unit.yard,
            Unit.metre,
            Unit.boardFoot,
          ]);
        }
      });
    });
  });
}
