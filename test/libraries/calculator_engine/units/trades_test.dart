import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const trades = Trades();
  const formatter = QuantityFormatter();
  const squareTicksPerSquareFoot =
      Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;

  PieceSize inches(double width, double height) => PieceSize(
    width: Length((width * Length.ticksPerInch).round(), unit: Unit.inch),
    height: Length((height * Length.ticksPerInch).round(), unit: Unit.inch),
  );

  String sizeText(PieceSize size) =>
      '${formatter.formatStoredLength(size.width)} x '
      '${formatter.formatStoredLength(size.height)}';

  List<String> texts(List<TradeCount> counts) => [
    for (final count in counts)
      '${count.trade.offerKey}: ${formatter.format(count.value)} '
          '(${sizeText(count.size)})',
  ];

  final prototypeSheets = [
    inches(47.24, 94.49),
    inches(47.24, 106.3),
    inches(47.24, 118.11),
  ];
  final appendixSheets = [inches(48, 96), inches(48, 108), inches(48, 120)];
  final masonry = [inches(8, 16), inches(4, 8)];
  const area180 = Area(180.0 * squareTicksPerSquareFoot);

  group('Trades', () {
    // The prototype's metric sheets are 47.24in decimals; stored as whole
    // ticks they read 47.23in (one tick under), which #638 already pins.
    test('S02 and S27: 180ft² of drywall, one count per stored sheet', () {
      final counts = trades.countsFor(Trade.drywall, area180, prototypeSheets);
      expect(texts(counts), [
        'Drywall: 5.81 (47.23in x 94.48in)',
        'Drywall: 5.16 (47.23in x 106.3in)',
        'Drywall: 4.65 (47.23in x 118.11in)',
      ]);
      expect(counts.first.trade.resultKey, 'Number of sheets');
    });

    test('S01: 410.67ft² reads 13.25 sheets of the first prototype size', () {
      const area = Area(
        22.0 * Length.ticksPerFoot * (18 * Length.ticksPerFoot + 8 * 64),
      );
      final counts = trades.countsFor(Trade.drywall, area, prototypeSheets);
      expect(formatter.format(counts.first.value), '13.25');
    });

    test('Appendix B seeds: 180ft² is 5.63, 5 and 4.5 sheets', () {
      final counts = trades.countsFor(Trade.drywall, area180, appendixSheets);
      expect(texts(counts), [
        'Drywall: 5.63 (48in x 96in)',
        'Drywall: 5.00 (48in x 108in)',
        'Drywall: 4.50 (48in x 120in)',
      ]);
    });

    test('S43: 143ft² of masonry is 160.88 blocks or 643.50 bricks', () {
      const area = Area(143.0 * squareTicksPerSquareFoot);
      final counts = trades.countsFor(Trade.masonry, area, masonry);
      expect(texts(counts), [
        'Masonry: 160.88 (8in x 16in)',
        'Masonry: 643.50 (4in x 8in)',
      ]);
      expect(counts.first.trade.resultKey, 'Number of pieces');
    });

    test('S43: the piece-size pill recounts the same area as 572 tiles', () {
      const area = Area(143.0 * squareTicksPerSquareFoot);
      final block = trades.countsFor(Trade.masonry, area, masonry).first;
      final tile = block.recount(inches(6, 6))!;
      expect(formatter.format(tile.value), '572.00');
      expect(tile.area, area);
      expect(tile.trade, Trade.masonry);
      expect(tile.size, inches(6, 6));
    });

    test('a count is kept exact and rounded only at display', () {
      final count = trades.countsFor(Trade.drywall, area180, appendixSheets)[0];
      expect(count.count, 180 / 32);
      expect(count.value, const Scalar(5.625, decimals: 2, padsDecimals: true));
    });

    test('a size with no face counts nothing and is left out', () {
      final counts = trades.countsFor(Trade.drywall, area180, [
        inches(0, 96),
        inches(48, 96),
        inches(48, 0),
      ]);
      expect(counts.map((count) => count.size), [inches(48, 96)]);
    });

    test('a stored size with one or two negative sides is left out: a face '
        'of (−48in) × (−96in) is positive, but the size is no size', () {
      expect(
        trades.countsFor(Trade.drywall, area180, [inches(-48, -96)]),
        isEmpty,
      );
      expect(
        trades.countsFor(Trade.drywall, area180, [inches(-48, 96)]),
        isEmpty,
      );
      expect(
        trades.countsFor(Trade.drywall, area180, [inches(48, -96)]),
        isEmpty,
      );
      const area = Area(143.0 * squareTicksPerSquareFoot);
      expect(trades.countsFor(Trade.masonry, area, [inches(-8, -16)]), isEmpty);
    });

    test('a count is always written to two decimals, zeros kept, never to '
        'two significant digits', () {
      Area squareFeet(double value) => Area(value * squareTicksPerSquareFoot);
      final sheet = [inches(48, 96)];
      String count(double area) => formatter.format(
        trades.countsFor(Trade.drywall, squareFeet(area), sheet).single.value,
      );
      expect(count(1), '0.03');
      expect(count(0.1), '0.00');
      expect(count(1.44), '0.05');
      expect(count(0.16), '0.01');
      expect(count(0.15), '0.00');
      expect(count(16), '0.50');
      expect(count(32), '1.00');
      expect(count(1000000), '31,250.00');
    });

    test('no sizes is no count', () {
      expect(trades.countsFor(Trade.drywall, area180, const []), isEmpty);
    });

    test('an area of zero or less has no count: (0ft − 12ft) × 10ft is '
        '−120ft², and Drywall on it is refused by the screen, not counted', () {
      expect(trades.countsFor(Trade.drywall, const Area(0), masonry), isEmpty);
      const negative = Area(-120.0 * squareTicksPerSquareFoot);
      expect(
        trades.countsFor(Trade.drywall, negative, appendixSheets),
        isEmpty,
      );
      expect(trades.countsFor(Trade.masonry, negative, masonry), isEmpty);
    });

    test('an area that is not a finite number has no count either, since no '
        'formatter could write it (Nit 1)', () {
      for (final area in const [
        Area(double.nan),
        Area(double.infinity),
        Area(double.negativeInfinity),
      ]) {
        expect(trades.countsFor(Trade.drywall, area, appendixSheets), isEmpty);
        expect(trades.countsFor(Trade.masonry, area, masonry), isEmpty);
      }
    });

    test('the smallest area above zero is counted', () {
      final counts = trades.countsFor(Trade.drywall, const Area(1), masonry);
      expect(counts, hasLength(2));
      expect(counts.first.count, greaterThan(0));
    });

    test('a recount to a size with a zero or a negative side is refused, so '
        'the caller keeps the last good size', () {
      const area = Area(143.0 * squareTicksPerSquareFoot);
      final block = trades.countsFor(Trade.masonry, area, masonry).first;
      expect(block.recount(inches(0, 96)), isNull);
      expect(block.recount(inches(48, 0)), isNull);
      expect(block.recount(inches(-6, 6)), isNull);
      expect(block.recount(inches(6, -6)), isNull);
      expect(block.recount(inches(6, 6)), isNotNull);
    });

    test('a recount to a size with two negative sides is refused too: '
        '(−6in) × (−6in) has a positive face but no side above zero', () {
      const area = Area(143.0 * squareTicksPerSquareFoot);
      final block = trades.countsFor(Trade.masonry, area, masonry).first;
      expect(block.recount(inches(-6, -6)), isNull);
      expect(block.recount(inches(-0.5, -0.5)), isNull);
    });

    test('two pieces of one size are told apart by what the store calls '
        'them, and a piece with no name equals its own measure', () {
      final sheet = inches(48, 96);
      PieceSize named(String id) =>
          PieceSize(width: sheet.width, height: sheet.height, id: id);
      expect(named('a'), named('a'));
      expect(named('a'), isNot(named('b')));
      expect(named('a'), isNot(sheet));
      expect(sheet, inches(48, 96));
      expect(named('a').squareTicks, sheet.squareTicks);
    });

    test('a piece has a face only when both sides are above zero', () {
      expect(inches(6, 6).hasFace, isTrue);
      expect(inches(0.015625, 0.015625).hasFace, isTrue);
      expect(inches(0, 6).hasFace, isFalse);
      expect(inches(6, 0).hasFace, isFalse);
      expect(inches(-6, 6).hasFace, isFalse);
      expect(inches(6, -6).hasFace, isFalse);
      expect(inches(-6, -6).hasFace, isFalse);
      expect(inches(-6, -6).squareTicks, greaterThan(0));
    });

    test('a metric sheet counts a metric area the same way', () {
      final sheet = PieceSize(
        width: const Length(3024, unit: Unit.millimetre),
        height: const Length(6047, unit: Unit.millimetre),
      );
      const tenSquareMetres = Area(10.0 * 2520 * 2520, unit: Unit.metre);
      final count = trades.countsFor(Trade.drywall, tenSquareMetres, [sheet]);
      expect(formatter.format(count.single.value), '3.47');
    });

    test('an exact metric size counts an exact metric area exactly: the face '
        'is taken from the precise sides, not from whole ticks', () {
      const ticksPerMillimetre = Length.ticksPerInch / 25.4;
      Length millimetres(double value) =>
          Length.computed(value * ticksPerMillimetre, unit: Unit.millimetre);
      Area squareMetres(double value) => Area(
        value * 1000 * ticksPerMillimetre * 1000 * ticksPerMillimetre,
        unit: Unit.metre,
      );
      final sheet = PieceSize(
        width: millimetres(1200),
        height: millimetres(2400),
      );
      final sheets = trades.countsFor(Trade.drywall, squareMetres(172.8), [
        sheet,
      ]);
      // A computed length is kept to parts of a tick (Length.partsPerTick),
      // so the exact 60 is reached within what the display rounds away.
      expect(sheets.single.count, closeTo(60, 1e-4));
      expect(formatter.format(sheets.single.value), '60.00');

      final tile = PieceSize(width: millimetres(100), height: millimetres(100));
      final tiles = trades.countsFor(Trade.masonry, squareMetres(1), [tile]);
      expect(formatter.format(tiles.single.value), '100.00');

      final big = PieceSize(width: millimetres(300), height: millimetres(300));
      final bigs = trades.countsFor(Trade.masonry, squareMetres(10), [big]);
      expect(formatter.format(bigs.single.value), '111.11');
    });

    group('D2: footing, fence and members at spacing (CA-1066)', () {
      Length feet(double value) => Length.exact(
        Rational((value * 100).round() * 12, 100),
        unit: Unit.foot,
      );
      Length inchesLong(double value) =>
          Length.exact(Rational((value * 100).round(), 100), unit: Unit.inch);
      Length metres(double value) => Length.exact(
        Rational((value * 1000).round() * 10, 254),
        unit: Unit.metre,
      );
      const noLength = Length(0, unit: Unit.foot);
      final crossSections = [inches(16, 8), inches(24, 18)];
      final seventyFiveFeet = feet(75);
      final eightFeet = feet(8);

      String sizeText(PieceSize size) =>
          '${formatter.formatStoredLength(size.width)} x '
          '${formatter.formatStoredLength(size.height)}';

      test('S45, row 238: 22ft of footing is 0.72yd³ at 16in x 8in and '
          '2.44yd³ at 24in x 18in, in the store\'s order', () {
        final volumes = trades.footingVolumesFor(
          feet(22),
          crossSections,
          system: MeasurementSystem.imperial,
        );
        expect(
          [
            for (final volume in volumes)
              '${FootingVolume.offerKey}: ${formatter.format(volume.volume)} '
                  '(${sizeText(volume.crossSection)})',
          ],
          ['Footing: 0.72yd³ (16in x 8in)', 'Footing: 2.44yd³ (24in x 18in)'],
        );
        expect(FootingVolume.resultKey, 'Footing volume');
      });

      test('the volume is kept exact and rounded only at display', () {
        final volume = trades
            .footingVolumesFor(
              feet(22),
              crossSections,
              system: MeasurementSystem.imperial,
            )
            .first;
        expect(volume.volume.cubicFeet, closeTo(22 * 16 * 8 / 144, 1e-9));
        expect(volume.volume.unit, Unit.yard);
      });

      test('R1 (D1, product manager 17 November 2026): a footing follows '
          'the System of units setting, whatever unit the length was typed '
          'in — 10m then Footng reads in yd³ under Imperial and in m³ under '
          'Metric (Section 6, "Display settings"; Section 9, "(m³ under '
          'Metric)")', () {
        String first(Length length, MeasurementSystem system) {
          final volume = trades
              .footingVolumesFor(length, crossSections, system: system)
              .first;
          expect(volume.system, system);
          return QuantityFormatter(
            preferences: CalculatorPreferences(system: system),
          ).format(volume.volume);
        }

        expect(first(metres(10), MeasurementSystem.metric), '0.83m³');
        expect(first(metres(10), MeasurementSystem.imperial), '1.08yd³');
        expect(first(metres(7), MeasurementSystem.metric), '0.58m³');
        expect(first(feet(22), MeasurementSystem.metric), '0.55m³');
        expect(first(feet(22), MeasurementSystem.imperial), '0.72yd³');
      });

      test('R1: a recount keeps the system with the length', () {
        final metric = trades
            .footingVolumesFor(
              feet(22),
              crossSections,
              system: MeasurementSystem.metric,
            )
            .first;
        final wider = metric.recount(inches(24, 18))!;
        expect(wider.system, MeasurementSystem.metric);
        expect(wider.volume.unit, Unit.metre);
        expect(
          metric,
          isNot(
            FootingVolume(
              length: metric.length,
              crossSection: metric.crossSection,
              system: MeasurementSystem.imperial,
            ),
          ),
          reason: 'the system is part of the volume',
        );
      });

      test('the cross-section pill recomputes the same length: 22ft at '
          '24in x 18in is 2.44yd³, and a section with no face is refused', () {
        final volume = trades
            .footingVolumesFor(
              feet(22),
              crossSections,
              system: MeasurementSystem.imperial,
            )
            .first;
        final wider = volume.recount(inches(24, 18))!;
        expect(formatter.format(wider.volume), '2.44yd³');
        expect(wider.length, feet(22));
        expect(volume.recount(inches(0, 8)), isNull);
        expect(volume.recount(inches(16, -8)), isNull);
      });

      test('a length of zero or less takes no concrete, one under half a '
          'tick (0.1mm) still does, and a cross-section with no face is left '
          'out', () {
        expect(
          trades.footingVolumesFor(
            noLength,
            crossSections,
            system: MeasurementSystem.imperial,
          ),
          isEmpty,
        );
        expect(
          trades.footingVolumesFor(
            feet(-22),
            crossSections,
            system: MeasurementSystem.imperial,
          ),
          isEmpty,
        );
        const tenthOfAMillimetre = Length.exact(
          Rational(1, 254),
          unit: Unit.millimetre,
        );
        expect(tenthOfAMillimetre.ticks, 0, reason: 'under half a tick');
        expect(
          trades.footingVolumesFor(
            tenthOfAMillimetre,
            crossSections,
            system: MeasurementSystem.imperial,
          ),
          hasLength(2),
        );
        expect(
          trades
              .footingVolumesFor(feet(22), [
                inches(0, 8),
                inches(16, 8),
              ], system: MeasurementSystem.imperial)
              .map((volume) => volume.crossSection),
          [inches(16, 8)],
        );
        expect(
          trades.footingVolumesFor(
            feet(22),
            const [],
            system: MeasurementSystem.imperial,
          ),
          isEmpty,
        );
      });

      test('the longest footing the parser accepts, 19,999,999.99ft at '
          '24in x 18in, is 2,222,222.22yd³', () {
        final volume = trades
            .footingVolumesFor(
              feet(19999999.99),
              crossSections,
              system: MeasurementSystem.imperial,
            )
            .last;
        expect(formatter.format(volume.volume), '2,222,222.22yd³');
      });

      test('S44, row 241: 75ft of fence at 8ft on centre with 3 rails per '
          'section is 11 posts and 30 rails', () {
        final fence = trades.fenceFor(
          seventyFiveFeet,
          onCentre: eightFeet,
          railsPerSection: 3,
        )!;
        expect(fence.sections, 10);
        expect(fence.posts, 11);
        expect(fence.rails, 30);
        expect(formatter.format(fence.postsValue), '11');
        expect(formatter.format(fence.railsValue), '30');
        expect(FenceCount.postsKey, 'Fence posts');
        expect(FenceCount.railsOfferKey, 'Rails');
        expect(FenceCount.railsKey, 'Fence rails');
      });

      test('row 241: the O.C. pill set to 10ft recomputes 9 posts and 24 '
          'rails, keeping the length and the rails per section', () {
        final fence = trades.fenceFor(
          seventyFiveFeet,
          onCentre: eightFeet,
          railsPerSection: 3,
        )!;
        final wider = fence.recount(onCentre: feet(10))!;
        expect(wider.posts, 9);
        expect(wider.rails, 24);
        expect(wider.length, seventyFiveFeet);
        expect(wider.railsPerSection, 3);
        final twoRails = fence.recount(railsPerSection: 2)!;
        expect(twoRails.rails, 20);
        expect(twoRails.onCentre, eightFeet);
      });

      test('a length that is a whole number of sections takes no extra one: '
          '80ft at 8ft is 10 sections and 11 posts', () {
        final fence = trades.fenceFor(
          feet(80),
          onCentre: eightFeet,
          railsPerSection: 3,
        )!;
        expect(fence.sections, 10);
        expect(fence.posts, 11);
      });

      test('the sections are counted exactly over the inches, never over '
          'doubles: 0.9m at 0.3m is 3 sections, 24m at 2.4m is 10, and '
          '55.5m at 0.5m is 111, where a double ratio reads 112', () {
        expect(
          trades
              .fenceFor(
                metres(55.5),
                onCentre: metres(0.5),
                railsPerSection: 1,
              )!
              .sections,
          111,
        );
        expect(
          trades
              .fenceFor(metres(0.9), onCentre: metres(0.3), railsPerSection: 1)!
              .sections,
          3,
        );
        expect(
          trades
              .fenceFor(metres(24), onCentre: metres(2.4), railsPerSection: 1)!
              .sections,
          10,
        );
      });

      group('R1 (review of 19 Nov): a Calc length made by a division', () {
        const arithmetic = ChainArithmetic();
        Quantity combined(Quantity left, Operator operator, Quantity right) =>
            switch (arithmetic.combine(left, operator, right)) {
              ArithmeticValue(:final value) => value,
              final outcome => throw StateError('expected a value: $outcome'),
            };
        Length calcMetres(double metresLong, double by) =>
            combined(
                  combined(
                    metres(metresLong * by),
                    Operator.multiply,
                    metres(1),
                  ),
                  Operator.divide,
                  metres(by),
                )
                as Length;

        test('blocker 1: Calc 24m from 57.6m² ÷ 2.4m at 2.4m is 10 '
            'sections, 11 posts and 30 rails, as a typed 24m is', () {
          final calc24 = calcMetres(24, 2.4);
          expect(formatter.format(calc24), '24m');
          expect(
            calc24.inches,
            metres(24).inches,
            reason: 'an exact area ÷ an exact length is exact',
          );
          final kept = Length.computed(
            metres(24).preciseTicks,
            unit: Unit.metre,
          );
          expect(
            kept.inches,
            isNot(metres(24).inches),
            reason: 'a length kept to 1/512 of a tick is not the typed one',
          );
          for (final length in [calc24, kept]) {
            final fence = trades.fenceFor(
              length,
              onCentre: metres(2.4),
              railsPerSection: 3,
            )!;
            expect(fence.sections, 10);
            expect(fence.posts, 11);
            expect(fence.rails, 30);
            expect(
              trades.spacingCountsFor(length, [metres(2.4)]).single.members,
              11,
            );
          }
        });

        test('the other runs of the review read as typed: Calc 2.4m at 0.4m '
            'is 7 posts, Calc 0.9m at 0.3m is 4, Calc 4.8m at 0.4m is 13, '
            'and Qty@OC the same', () {
          for (final (long, by, spacing, posts) in [
            (2.4, 2.4, 0.4, 7),
            (0.9, 2.4, 0.3, 4),
            (4.8, 2.4, 0.4, 13),
            (24.0, 2.4, 2.4, 11),
          ]) {
            final calc = calcMetres(long, by);
            final fence = trades.fenceFor(
              calc,
              onCentre: metres(spacing),
              railsPerSection: 1,
            )!;
            expect(fence.posts, posts, reason: 'Calc ${long}m at ${spacing}m');
            expect(
              trades.spacingCountsFor(calc, [metres(spacing)]).single.members,
              posts,
              reason: 'Qty@OC on Calc ${long}m at ${spacing}m',
            );
          }
        });

        test('R3 (review of 3 Dec, decision C6): a length counts as the '
            'screen writes it — 24.0049m reads 24m and is 10 sections at '
            '2.4m, 24.005m reads 24.01m and is 11, at 0.000 both are 11', () {
          Length typedMetres(int tenThousandths) =>
              Length.exact(Rational(tenThousandths, 254), unit: Unit.metre);
          int sectionsOf(
            Length length, {
            CalculatorPreferences shownAt = CalculatorPreferences.defaults,
          }) => trades
              .fenceFor(
                length,
                onCentre: metres(2.4),
                railsPerSection: 1,
                preferences: shownAt,
              )!
              .sections;
          const threeDecimals = CalculatorPreferences(
            metreDisplay: MetreDisplay.threeDecimals,
          );
          final under = typedMetres(240049);
          final half = typedMetres(240050);
          expect(formatter.format(under), '24m');
          expect(formatter.format(half), '24.01m');
          expect(sectionsOf(typedMetres(240001)), 10, reason: '24.0001m');
          expect(sectionsOf(under), 10);
          expect(sectionsOf(half), 11);
          expect(sectionsOf(under, shownAt: threeDecimals), 11);
          expect(
            trades.spacingCountsFor(under, [metres(2.4)]).single.members,
            11,
          );
          expect(
            trades
                .spacingCountsFor(under, [
                  metres(2.4),
                ], preferences: threeDecimals)
                .single
                .members,
            12,
          );
        });

        test('R3 (decision C6): a typed 80ft 0-1/64in reads 80ft 0in at 1/16 '
            'and is 10 sections and 11 posts at 8ft, as a typed 80ft is; at '
            '1/64 it reads 80ft 0-1/64in and is 11 and 12', () {
          Length eightyFeetAnd(Rational inches) => Length.exact(
            const Rational(80 * 12) + inches,
            unit: Unit.footInch,
          );
          const sixtyFourths = CalculatorPreferences(
            fractionResolution: FractionResolution.sixtyFourth,
          );
          final pastByATick = eightyFeetAnd(const Rational(1, 64));
          expect(formatter.format(pastByATick), '80ft 0in');
          final fence = trades.fenceFor(
            pastByATick,
            onCentre: eightFeet,
            railsPerSection: 3,
          )!;
          expect([fence.sections, fence.posts, fence.rails], [10, 11, 30]);
          expect(fence.length, eightyFeetAnd(Rational.zero));
          final fine = trades.fenceFor(
            pastByATick,
            onCentre: eightFeet,
            railsPerSection: 3,
            preferences: sixtyFourths,
          )!;
          expect([fine.sections, fine.posts], [11, 12]);
          expect(
            trades
                .fenceFor(
                  eightyFeetAnd(const Rational(1, 32)),
                  onCentre: eightFeet,
                  railsPerSection: 1,
                )!
                .posts,
            12,
            reason: 'half a sixteenth reads 80ft 0-1/16in',
          );
          expect(
            trades
                .fenceFor(
                  Length.exact(
                    const Rational(96 * 12) + const Rational(1, 64),
                    unit: Unit.footInch,
                  ),
                  onCentre: eightFeet,
                  railsPerSection: 1,
                )!
                .posts,
            13,
            reason: 'a typed 96ft 0-1/64in reads 96ft 0in',
          );
        });

        test('R3 (decision C6): inches, millimetres, feet, yards and '
            'centimetres count at the step they are written to', () {
          int postsOf(Length length, Length spacing) => trades
              .fenceFor(length, onCentre: spacing, railsPerSection: 1)!
              .posts;
          expect(
            postsOf(
              Length.exact(
                const Rational(96 * 16 + 1, 16 * 2),
                unit: Unit.inch,
              ).spelledIn(Unit.inch),
              inchesLong(16),
            ),
            5,
            reason: '48-1/32in reads 48-1/16in, past three spacings of 16in',
          );
          expect(
            postsOf(
              Length.exact(const Rational(96 * 32 + 1, 64), unit: Unit.inch),
              inchesLong(16),
            ),
            4,
            reason: '48-1/64in reads 48in',
          );
          expect(
            postsOf(
              Length.exact(const Rational(24004, 1270), unit: Unit.millimetre),
              Length.exact(const Rational(60, 127), unit: Unit.millimetre),
            ),
            41,
            reason: '480.08mm reads 480mm, 40 spacings of 12mm',
          );
          expect(
            postsOf(
              Length.exact(const Rational(80 * 1200 + 4, 100), unit: Unit.foot),
              feet(8),
            ),
            11,
            reason: '80.0033ft reads 80ft',
          );
          expect(
            postsOf(
              Length.exact(
                const Rational(30 * 3600 + 17, 100),
                unit: Unit.yard,
              ),
              feet(9),
            ),
            11,
            reason: '30.0047yd reads 30yd, ten spacings of 9ft',
          );
          expect(
            postsOf(
              Length.exact(const Rational(240002, 1270), unit: Unit.centimetre),
              Length.exact(const Rational(1200, 127), unit: Unit.centimetre),
            ),
            21,
            reason: '480.004cm reads 480cm, twenty spacings of 24cm',
          );
        });

        test('R2 (review of 26 Nov): a Calc length multiplied after its '
            'division counts as the typed length does — Calc 20m from '
            '10m² ÷ 2m × 4 at 2m is 10 sections, 11 posts and 30 rails, '
            'Calc 4m from 2m² ÷ 2m × 4 at 2m is 3 members, and Calc 96ft '
            'from 96ft² ÷ 7ft × 7 at 8ft is 13 posts', () {
          Length multiplied(Length side, Length one, Length by, double times) =>
              combined(
                    combined(
                      combined(side, Operator.multiply, one),
                      Operator.divide,
                      by,
                    ),
                    Operator.multiply,
                    Scalar(times),
                  )
                  as Length;

          final calc20 = multiplied(metres(10), metres(1), metres(2), 4);
          expect(formatter.format(calc20), '20m');
          expect(calc20.inches, metres(20).inches);
          final fence = trades.fenceFor(
            calc20,
            onCentre: metres(2),
            railsPerSection: 3,
          )!;
          expect([fence.sections, fence.posts, fence.rails], [10, 11, 30]);

          final calc4 = multiplied(metres(2), metres(1), metres(2), 4);
          expect(formatter.format(calc4), '4m');
          expect(trades.spacingCountsFor(calc4, [metres(2)]).single.members, 3);

          final calc96 = multiplied(feet(96), feet(1), feet(7), 7);
          expect(formatter.format(calc96), '96ft 0in');
          expect(
            trades
                .fenceFor(calc96, onCentre: eightFeet, railsPerSection: 1)!
                .posts,
            13,
          );
        });

        test('a length of one part of a tick is still one section', () {
          final onePart = Length.exact(
            Rational(1, Length.ticksPerInch * Length.partsPerTick),
            unit: Unit.inch,
          );
          final fence = trades.fenceFor(
            onePart,
            onCentre: eightFeet,
            railsPerSection: 3,
          )!;
          expect(fence.sections, 1);
          expect(
            trades.spacingCountsFor(onePart, [eightFeet]).single.members,
            2,
          );
        });

        test('R3 (review of 3 Dec, nit 2): Calc 240m from 1m² ÷ 11m × 2640 '
            'at 2m is 120 sections, 121 posts and 360 rails, and Qty@OC 121 '
            'members, as a typed 240m is', () {
          final calc240 =
              combined(
                    combined(
                      combined(metres(1), Operator.multiply, metres(1)),
                      Operator.divide,
                      metres(11),
                    ),
                    Operator.multiply,
                    const Scalar(2640),
                  )
                  as Length;
          expect(formatter.format(calc240), '240m');
          expect(calc240.inches, metres(240).inches);
          final fence = trades.fenceFor(
            calc240,
            onCentre: metres(2),
            railsPerSection: 3,
          )!;
          expect([fence.sections, fence.posts, fence.rails], [120, 121, 360]);
          expect(
            trades.spacingCountsFor(calc240, [metres(2)]).single.members,
            121,
          );
        });

        test('nit 1: a length and a spacing too long for exact sums are '
            'counted in ticks, never thrown: 19,999,999.99m at '
            '0.4123456789123m is 48,502,994 sections, and 123.456789012m '
            'at 0.4123456789m is 300 sections and 301 posts', () {
          final longest = Length.exact(
            const Rational(199999999900, 254),
            unit: Unit.metre,
          );
          final spacing = Length.exact(
            const Rational(4123456789123, 254000000000),
            unit: Unit.metre,
          );
          expect(
            () => formatter.lengthAsWritten(longest).inches / spacing.inches,
            throwsA(isA<RationalOverflow>()),
            reason: 'the exact ratio does not fit a Rational',
          );
          final fence = trades.fenceFor(
            longest,
            onCentre: spacing,
            railsPerSection: 1,
          )!;
          expect(fence.sections, 48502994);
          expect(
            trades.spacingCountsFor(longest, [spacing]).single.members,
            48502995,
          );
          final long = Length.exact(
            const Rational(1234567890120, 254000000).reduced,
            unit: Unit.metre,
          );
          final shortSpacing = Length.exact(
            const Rational(4123456789, 254000000).reduced,
            unit: Unit.metre,
          );
          final shortFence = trades.fenceFor(
            long,
            onCentre: shortSpacing,
            railsPerSection: 1,
          )!;
          expect([shortFence.sections, shortFence.posts], [300, 301]);
          expect(
            trades.spacingCountsFor(long, [shortSpacing]).single.members,
            301,
          );
        });
      });

      test('a length shorter than one spacing is one section: 1in at 8ft '
          'is 2 posts and 3 rails', () {
        final fence = trades.fenceFor(
          inchesLong(1),
          onCentre: eightFeet,
          railsPerSection: 3,
        )!;
        expect(fence.sections, 1);
        expect(fence.posts, 2);
        expect(fence.rails, 3);
      });

      test('no rails per section is a fence of posts only; rails below zero '
          'or a spacing of zero or less are refused, and so is a length of '
          'zero or less', () {
        final posts = trades.fenceFor(
          seventyFiveFeet,
          onCentre: eightFeet,
          railsPerSection: 0,
        )!;
        expect(posts.rails, 0);
        expect(posts.posts, 11);
        expect(
          trades.fenceFor(
            seventyFiveFeet,
            onCentre: eightFeet,
            railsPerSection: -1,
          ),
          isNull,
        );
        expect(
          trades.fenceFor(
            seventyFiveFeet,
            onCentre: noLength,
            railsPerSection: 3,
          ),
          isNull,
        );
        expect(
          trades.fenceFor(
            seventyFiveFeet,
            onCentre: feet(-8),
            railsPerSection: 3,
          ),
          isNull,
        );
        expect(
          trades.fenceFor(noLength, onCentre: eightFeet, railsPerSection: 3),
          isNull,
        );
        expect(
          trades.fenceFor(feet(-75), onCentre: eightFeet, railsPerSection: 3),
          isNull,
        );
        expect(posts.recount(onCentre: noLength), isNull);
        expect(posts.recount(railsPerSection: -1), isNull);
        expect(posts.recount(railsPerSection: 0)!.rails, 0);
      });

      test('the longest fence the parser accepts, 19,999,999.99ft at 8ft, '
          'is 2,500,001 posts and 7,500,000 rails', () {
        final fence = trades.fenceFor(
          feet(19999999.99),
          onCentre: eightFeet,
          railsPerSection: 3,
        )!;
        expect(formatter.format(fence.postsValue), '2,500,001');
        expect(formatter.format(fence.railsValue), '7,500,000');
      });

      test('R3 (review of 3 Dec, nit 4): rails per section whose rails count '
          'would pass 2⁵³ are refused, so a count never wraps round to a '
          'negative number; 2⁵³ rails in all is still counted', () {
        const largest = 1 << 53;
        final oneSection = trades.fenceFor(
          inchesLong(1),
          onCentre: eightFeet,
          railsPerSection: largest,
        )!;
        expect(oneSection.rails, largest);
        expect(
          trades.fenceFor(
            inchesLong(1),
            onCentre: eightFeet,
            railsPerSection: largest + 1,
          ),
          isNull,
        );
        final tenSections = trades.fenceFor(
          seventyFiveFeet,
          onCentre: eightFeet,
          railsPerSection: largest ~/ 10,
        )!;
        expect(tenSections.rails, largest ~/ 10 * 10);
        expect(
          trades.fenceFor(
            seventyFiveFeet,
            onCentre: eightFeet,
            railsPerSection: largest ~/ 10 + 1,
          ),
          isNull,
        );
        expect(tenSections.recount(railsPerSection: largest ~/ 10 + 1), isNull);
        expect(tenSections.recount(onCentre: feet(80))!.sections, 1);
        expect(
          trades.fenceFor(
            feet(19999999),
            onCentre: const Length(1, unit: Unit.inch),
            railsPerSection: 1 << 40,
          ),
          isNull,
          reason: 'the review\'s run, -8,719,813,303,519,412,224 rails before',
        );
      });

      test('S46, row 242: 22ft 8-3/4in at 16in on centre is 19 members, and '
          'at 24in it is 13, in the store\'s order', () {
        final span = inchesLong(22 * 12 + 8.75);
        final counts = trades.spacingCountsFor(span, [
          inchesLong(16),
          inchesLong(24),
        ]);
        expect(
          [
            for (final count in counts)
              '${SpacingCount.offerKey} @'
                  '${formatter.formatStoredLength(count.spacing)}: '
                  '${formatter.format(count.value)}',
          ],
          ['Qty @16in: 19', 'Qty @24in: 13'],
        );
        expect(SpacingCount.resultKey, 'Quantity');
      });

      group('CA-1638: a count is cleaned before it rounds up (rule B4)', () {
        Length typedLength(String digits, Unit unit) =>
            const QuantityParser().parse([Token(digits: digits, unit: unit)])!
                as Length;

        test('test row 111: 22ft 8.75in at 16in is 17.05 spacings, up to 18, '
            'and one more member closes the span: 19', () {
          final count = trades.spacingCountsFor(inchesLong(22 * 12 + 8.75), [
            inchesLong(16),
          ]).single;
          expect(count.members, 19);
        });

        test('16ft at 16in is exactly 12 spacings, never 13: 12 sections of '
            'fence, and 13 members with the one that closes the span', () {
          final fence = trades.fenceFor(
            feet(16),
            onCentre: inchesLong(16),
            railsPerSection: 1,
          )!;
          expect(fence.sections, 12);
          expect(
            trades.spacingCountsFor(feet(16), [inchesLong(16)]).single.members,
            13,
          );
        });

        test('two lengths too long for an exact ratio: 487.680000000005cm at '
            '16.0000000000001in is 12 spacings, not one more from the noise '
            'behind the twelfth digit', () {
          final length = typedLength('487.680000000005', Unit.centimetre);
          final spacing = typedLength('16.0000000000001', Unit.inch);
          expect(
            () => length.inches / spacing.inches,
            throwsA(isA<RationalOverflow>()),
            reason: 'the exact ratio does not fit a Rational',
          );
          expect(
            length.preciseTicks / spacing.preciseTicks,
            greaterThan(12),
            reason: 'double math leaves the ratio just above the whole number',
          );
          final fence = trades.fenceFor(
            length,
            onCentre: spacing,
            railsPerSection: 1,
          )!;
          expect(fence.sections, 12);
          expect(trades.spacingCountsFor(length, [spacing]).single.members, 13);
        });
      });

      test('row 242: the O.C. pill set to 19.5in recomputes 15 members over '
          'the same span, and a spacing of zero or less is refused', () {
        final span = inchesLong(22 * 12 + 8.75);
        final count = trades.spacingCountsFor(span, [inchesLong(16)]).single;
        final wider = count.recount(inchesLong(19.5))!;
        expect(wider.members, 15);
        expect(wider.span, span);
        expect(count.recount(noLength), isNull);
        expect(count.recount(inchesLong(-16)), isNull);
      });

      test('a span up to one spacing long has two members, one at each '
          'end: 6in and 16in at 16in', () {
        expect(
          trades
              .spacingCountsFor(inchesLong(6), [inchesLong(16)])
              .single
              .members,
          2,
        );
        expect(
          trades
              .spacingCountsFor(inchesLong(16), [inchesLong(16)])
              .single
              .members,
          2,
        );
      });

      test('a span of zero or less has no members, a spacing of zero or '
          'less is left out, and no spacings is no count', () {
        final spacings = [inchesLong(16), inchesLong(24)];
        expect(trades.spacingCountsFor(noLength, spacings), isEmpty);
        expect(trades.spacingCountsFor(feet(-22), spacings), isEmpty);
        expect(
          trades
              .spacingCountsFor(feet(22), [noLength, inchesLong(16)])
              .map((count) => count.spacing),
          [inchesLong(16)],
        );
        expect(trades.spacingCountsFor(feet(22), const []), isEmpty);
      });

      test('the longest span the parser accepts, 19,999,999.99ft at 16in, '
          'is 15,000,001 members', () {
        final count = trades.spacingCountsFor(feet(19999999.99), [
          inchesLong(16),
        ]).single;
        expect(formatter.format(count.value), '15,000,001');
      });

      test('volumes, fences and counts compare by what they carry', () {
        expect(
          FootingVolume(
            length: feet(22),
            crossSection: inches(16, 8),
            system: MeasurementSystem.imperial,
          ),
          FootingVolume(
            length: feet(22),
            crossSection: inches(16, 8),
            system: MeasurementSystem.imperial,
          ),
        );
        expect(
          FootingVolume(
            length: feet(22),
            crossSection: inches(16, 8),
            system: MeasurementSystem.imperial,
          ),
          isNot(
            FootingVolume(
              length: feet(22),
              crossSection: inches(24, 18),
              system: MeasurementSystem.imperial,
            ),
          ),
        );
        expect(
          FenceCount(length: feet(75), onCentre: feet(8), railsPerSection: 3),
          FenceCount(length: feet(75), onCentre: feet(8), railsPerSection: 3),
        );
        expect(
          FenceCount(length: feet(75), onCentre: feet(8), railsPerSection: 3),
          isNot(
            FenceCount(length: feet(75), onCentre: feet(8), railsPerSection: 2),
          ),
        );
        expect(
          SpacingCount(span: feet(22), spacing: inchesLong(16)),
          SpacingCount(span: feet(22), spacing: inchesLong(16)),
        );
        expect(
          SpacingCount(span: feet(22), spacing: inchesLong(16)),
          isNot(SpacingCount(span: feet(22), spacing: inchesLong(24))),
        );
      });
    });

    group('E2: weight through a named density (CA-1068)', () {
      const concrete = NamedDensity(name: 'concrete', poundsPerCubicYard: 4050);
      const gravel = NamedDensity(name: 'gravel', poundsPerCubicYard: 3000);
      const sand = NamedDensity(name: 'sand', poundsPerCubicYard: 2700);
      const densities = [concrete, gravel, sand];
      const elevenCubicYards = Volume(11.0 * 27, unit: Unit.yard);

      List<String> texts(List<MaterialWeight> weights) => [
        for (final weight in weights)
          '${formatter.format(weight.weight)} (${weight.density.name})',
      ];

      List<MaterialWeight> imperial(Volume volume) => trades.weightsFor(
        volume,
        densities,
        system: MeasurementSystem.imperial,
      );

      double writtenNumber(Volume volume) => double.parse(
        formatter
            .format(volume)
            .replaceAll(',', '')
            .replaceAll(RegExp(r'[^0-9.]+$'), ''),
      );

      double inTheUnitOf(Volume volume, double cubicYards) {
        final cubicFeet = cubicYards * 27;
        if (volume.unit == Unit.boardFoot) {
          return cubicFeet * Volume.boardFeetPerCubicFoot;
        }
        final feetPerUnit = Length.ticksPerFoot / volume.unit.ticksPerUnit;
        return cubicFeet * feetPerUnit * feetPerUnit * feetPerUnit;
      }

      test('S48, row 243: 11yd³ is 22.28 ton of concrete, 16.5 ton of '
          'gravel and 14.85 ton of sand, in the store\'s order', () {
        expect(texts(imperial(elevenCubicYards)), [
          '22.28 ton (concrete)',
          '16.5 ton (gravel)',
          '14.85 ton (sand)',
        ]);
        expect(MaterialWeight.key, 'Weight');
      });

      test('the weight is kept exact in hundredths of a pound and rounded '
          'only at display', () {
        final weight = imperial(elevenCubicYards).first.weight;
        expect(weight.hundredthsOfPound, closeTo(11 * 4050 * 100, 1e-6));
        expect(weight.unit, Unit.ton);
      });

      test('S50: the footing\'s 0.72yd³ on screen weighs 1.46 ton of '
          'concrete, 1.08 of gravel and 0.97 of sand — the shown volume, '
          'not the exact 0.7243yd³, which would weigh 1.47', () {
        final footing = trades
            .footingVolumesFor(
              const Length(22 * Length.ticksPerFoot, unit: Unit.foot),
              [inches(16, 8)],
              system: MeasurementSystem.imperial,
            )
            .single
            .volume;
        expect(formatter.format(footing), '0.72yd³');
        expect(footing.cubicFeet / 27, closeTo(0.724279, 1e-6));
        expect(texts(imperial(footing)), [
          '1.46 ton (concrete)',
          '1.08 ton (gravel)',
          '0.97 ton (sand)',
        ]);
        expect(
          imperial(footing).first.cubicYardsAsFirstMade,
          closeTo(0.72, 1e-12),
        );
      });

      test('row 231: 20ft³ is 1.5 ton of concrete and 1,750.7yd³ is '
          '3,545.17 ton', () {
        expect(texts(imperial(const Volume(20))).first, '1.5 ton (concrete)');
        expect(
          texts(imperial(const Volume(1750.7 * 27, unit: Unit.yard))).first,
          '3,545.17 ton (concrete)',
        );
      });

      test('row 232: board feet are weighed as shown too — 50.1751bf, '
          'which shows 50.18bf, is 0.31 ton of concrete', () {
        const boardFeet = Volume(50.1751 / 12, unit: Unit.boardFoot);
        expect(formatter.format(boardFeet), '50.18bf');
        final weight = imperial(boardFeet).first;
        expect(weight.cubicYardsAsFirstMade, closeTo(50.18 / 12 / 27, 1e-12));
        expect(texts([weight]).single, '0.31 ton (concrete)');
      });

      test('a volume written in cubic inches or metres is weighed as it '
          'shows: 1,728in³ is one cubic foot, 1m³ shows 1m³', () {
        expect(
          imperial(
            const Volume(1, unit: Unit.inch),
          ).first.cubicYardsAsFirstMade,
          closeTo(1 / 27, 1e-12),
        );
        const cubicMetre = Volume(35.31466672148859, unit: Unit.metre);
        expect(formatter.format(cubicMetre), '1m³');
        expect(
          imperial(cubicMetre).first.cubicYardsAsFirstMade,
          closeTo(35.31466672148859 / 27, 1e-9),
        );
      });

      test('under the metric system the weight is written in metric tons: '
          '11yd³ of concrete is 20.21 m tons', () {
        final weights = trades.weightsFor(
          elevenCubicYards,
          densities,
          system: MeasurementSystem.metric,
        );
        expect(texts(weights).first, '20.21 m tons (concrete)');
        expect(weights.first.weight.unit, Unit.metricTon);
      });

      test('row 244: the Density pill recomputes the same volume — gravel '
          'edited to 3,200 weighs 11yd³ as 17.6 ton — and a density that '
          'weighs nothing is refused', () {
        final weight = imperial(elevenCubicYards).first;
        const heavier = NamedDensity(name: 'gravel', poundsPerCubicYard: 3200);
        final recounted = weight.recount(heavier)!;
        expect(texts([recounted]).single, '17.6 ton (gravel)');
        expect(recounted.volume, elevenCubicYards);
        expect(recounted.system, MeasurementSystem.imperial);
        expect(
          weight.recount(
            const NamedDensity(name: 'air', poundsPerCubicYard: 0),
          ),
          isNull,
        );
        expect(
          weight.recount(
            const NamedDensity(name: 'void', poundsPerCubicYard: -1),
          ),
          isNull,
        );
        expect(
          weight.recount(
            const NamedDensity(name: 'nan', poundsPerCubicYard: double.nan),
          ),
          isNull,
        );
      });

      test('a volume of zero or less, or one that is not finite, weighs '
          'nothing; a density of zero or less is left out; no densities is '
          'no weight', () {
        expect(imperial(const Volume(0)), isEmpty);
        expect(imperial(const Volume(-20)), isEmpty);
        expect(imperial(const Volume(double.nan)), isEmpty);
        expect(imperial(const Volume(double.infinity)), isEmpty);
        expect(
          trades
              .weightsFor(elevenCubicYards, const [
                NamedDensity(name: 'air', poundsPerCubicYard: 0),
                concrete,
                NamedDensity(name: 'void', poundsPerCubicYard: -1),
              ], system: MeasurementSystem.imperial)
              .map((weight) => weight.density),
          [concrete],
        );
        expect(
          trades.weightsFor(
            elevenCubicYards,
            const [],
            system: MeasurementSystem.imperial,
          ),
          isEmpty,
        );
      });

      test('the smallest volume that shows weighs as shown, and 0.004yd³, '
          'which shows as 0.00, is weighed at its stored value: 16.2lbs of '
          'concrete, never 0', () {
        const oneHundredth = Volume(0.01 * 27, unit: Unit.yard);
        expect(texts(imperial(oneHundredth)).first, '0.02 ton (concrete)');
        const underADisplayStep = Volume(0.004 * 27, unit: Unit.yard);
        final weights = imperial(underADisplayStep);
        expect(weights, hasLength(3));
        expect(weights.first.cubicYardsAsFirstMade, closeTo(0.004, 1e-12));
        expect(weights.first.weight.hundredthsOfPound, closeTo(1620, 1e-6));
        expect(weights.last.weight.hundredthsOfPound, closeTo(1080, 1e-6));
      });

      test('a volume below the display step weighs its stored value in '
          'every unit: 0.001ft³ is 0.15lbs of concrete, 1/8in x 1/8in x '
          '1/8in is 0.00017lbs and 0.004bf is 0.05lbs', () {
        final cubicFoot = imperial(const Volume(0.001)).first.weight;
        expect(cubicFoot.hundredthsOfPound, closeTo(15, 1e-9));
        const eighthInchCube = Volume(0.125 * 0.125 * 0.125 / 1728);
        final cubicInch = imperial(eighthInchCube.spelledIn(Unit.inch)).first;
        expect(cubicInch.weight.hundredthsOfPound, closeTo(0.016954, 1e-6));
        const boardFeet = Volume(0.004 / 12, unit: Unit.boardFoot);
        expect(
          imperial(boardFeet).first.weight.hundredthsOfPound,
          closeTo(5, 1e-9),
        );
      });

      test('a volume that rounds up to the display step is weighed as '
          'shown: 0.006yd³ shows 0.01yd³ and weighs 40.5lbs of concrete, '
          'not the 24.3lbs of its stored value', () {
        const roundsUp = Volume(0.006 * 27, unit: Unit.yard);
        expect(formatter.format(roundsUp), '0.01yd³');
        final weight = imperial(roundsUp).first;
        expect(weight.cubicYardsAsFirstMade, closeTo(0.01, 1e-12));
        expect(weight.weight.hundredthsOfPound, closeTo(4050, 1e-6));
      });

      test('a weight on a half-way value is weighed exactly — 2.01yd³ '
          'of gravel is 6,030lbs and reads 3.02 ton, as a typed 6,030lbs '
          'in tons does', () {
        const twoPointOhOne = Volume(2.01 * 27, unit: Unit.yard);
        final gravelWeight = imperial(twoPointOhOne)[1].weight;
        expect(gravelWeight.hundredthsOfPound, 603000);
        expect(formatter.format(gravelWeight), '3.02 ton');
        expect(
          formatter.format(const Weight(603000, unit: Unit.ton)),
          '3.02 ton',
        );
      });

      test('the other half-way weights read the step above — 3.4ft³ of '
          'concrete 0.26 ton, 0.29yd³ of gravel 0.44 ton, 2.4bf of concrete '
          '0.02 ton, and 2.8yd³ of sand 3.38 ton at 2,240 lb to the ton', () {
        expect(texts(imperial(const Volume(3.4))).first, '0.26 ton (concrete)');
        expect(
          imperial(const Volume(3.4)).first.weight.hundredthsOfPound,
          51000,
        );
        expect(
          texts(imperial(const Volume(0.29 * 27, unit: Unit.yard)))[1],
          '0.44 ton (gravel)',
        );
        expect(
          texts(imperial(const Volume(2.4 / 12, unit: Unit.boardFoot))).first,
          '0.02 ton (concrete)',
        );
        final sandWeight = imperial(
          const Volume(2.8 * 27, unit: Unit.yard),
        ).last.weight;
        expect(sandWeight.hundredthsOfPound, 756000);
        const longTons = QuantityFormatter(
          preferences: CalculatorPreferences(
            tonDefinition: TonDefinition.longTon,
          ),
        );
        expect(longTons.format(sandWeight), '3.38 ton');
      });

      test('a shown volume in in³ and m³ is weighed through its exact '
          'fraction of a cubic yard — 1in³ is 1/46,656yd³, 46,656in³ is '
          '1yd³ and 1m³ is 1.30795yd³', () {
        expect(
          imperial(
            const Volume(1 / 1728, unit: Unit.inch),
          ).first.weight.hundredthsOfPound,
          closeTo(4050 * 100 / 46656, 1e-9),
        );
        expect(
          imperial(
            const Volume(46656 / 1728, unit: Unit.inch),
          ).first.weight.hundredthsOfPound,
          405000,
        );
        expect(
          imperial(
            const Volume(35.31466672148859, unit: Unit.metre),
          ).first.weight.hundredthsOfPound,
          closeTo(405000 / (0.9144 * 0.9144 * 0.9144), 1e-6),
        );
      });

      test('a shown volume too large for the exact fraction is weighed '
          'as it shows — 19,999,999.99m³ of concrete weighs its shown '
          'cubic yards times the density', () {
        final largest = imperial(
          const Volume(35.31466672148859 * 19999999.99, unit: Unit.metre),
        ).first;
        final asShown = largest.cubicYardsAsFirstMade * 4050 * 100;
        expect(largest.weight.hundredthsOfPound, asShown);
        expect(
          asShown,
          closeTo(19999999.99 / (0.9144 * 0.9144 * 0.9144) * 405000, 1e3),
        );
      });

      test('a volume too large for the exact fraction keeps the answer as '
          'first made after a tap: 19,999,999.994m³ written in yards weighs '
          'the 19,999,999.99m³ it first showed', () {
        const made = Volume(35.31466672148859 * 19999999.994, unit: Unit.metre);
        final tapped = imperial(made.spelledIn(Unit.yard)).first;
        expect(
          tapped.weight.hundredthsOfPound,
          imperial(made).first.cubicYardsAsFirstMade * 4050 * 100,
        );
      });

      test('rule 4.15 (CA-1517): 2ft³ of concrete offers 0.15 ton, and a '
          'unit tap does not change it — [Yards] shows 0.07yd³ and still '
          'offers 0.15 ton, and [Feet] shows 2ft³ again at 0.15 ton', () {
        const twoCubicFeet = Volume(2);
        expect(formatter.format(twoCubicFeet), '2ft³');
        expect(texts(imperial(twoCubicFeet)).first, '0.15 ton (concrete)');
        final inYards = twoCubicFeet.spelledIn(Unit.yard);
        expect(formatter.format(inYards), '0.07yd³');
        expect(texts(imperial(inYards)).first, '0.15 ton (concrete)');
        expect(
          imperial(inYards).first.weight.hundredthsOfPound,
          closeTo(30000, 1e-6),
        );
        final backInFeet = inYards.spelledIn(Unit.foot);
        expect(formatter.format(backInFeet), '2ft³');
        expect(texts(imperial(backInFeet)).first, '0.15 ton (concrete)');
        expect(backInFeet, twoCubicFeet);
      });

      test('an answer first made as 0.07yd³ weighs the 0.07yd³ on screen, '
          '0.14 ton, and is not the same answer as 2ft³ written in yards', () {
        const madeInYards = Volume(2, unit: Unit.yard);
        expect(formatter.format(madeInYards), '0.07yd³');
        expect(texts(imperial(madeInYards)).first, '0.14 ton (concrete)');
        expect(madeInYards.firstMadeIn, Unit.yard);
        expect(const Volume(2).spelledIn(Unit.yard), isNot(madeInYards));
      });

      test('every tap after the first keeps the weight: S50\'s 0.72yd³ '
          'written as 19.56ft³ and then in board feet still weighs 1.46 ton, '
          'not the 1.47 ton of 19.56ft³', () {
        final footing = trades
            .footingVolumesFor(
              const Length(22 * Length.ticksPerFoot, unit: Unit.foot),
              [inches(16, 8)],
              system: MeasurementSystem.imperial,
            )
            .single
            .volume;
        final inFeet = footing.spelledIn(Unit.foot);
        expect(formatter.format(inFeet), '19.56ft³');
        expect(texts(imperial(inFeet)).first, '1.46 ton (concrete)');
        final inBoardFeet = inFeet.spelledIn(Unit.boardFoot);
        expect(inBoardFeet.firstMadeIn, Unit.yard);
        expect(texts(imperial(inBoardFeet)).first, '1.46 ton (concrete)');
        expect(
          imperial(inBoardFeet).first.cubicYardsAsFirstMade,
          closeTo(0.72, 1e-12),
        );
      });

      test('a volume first made too small to show keeps its stored weight '
          'after a tap: 0.001ft³ written in cubic inches is still 0.15lbs '
          'of concrete', () {
        final inInches = const Volume(0.001).spelledIn(Unit.inch);
        expect(formatter.format(inInches), '1.73in³');
        expect(
          imperial(inInches).first.weight.hundredthsOfPound,
          closeTo(15, 1e-9),
        );
      });

      test('a Density pill recount after a tap keeps the answer as first '
          'made: 2ft³ shown as 0.07yd³ weighs 222.22lbs of gravel, not the '
          '210lbs of 0.07yd³', () {
        final weight = imperial(const Volume(2).spelledIn(Unit.yard)).first;
        final recounted = weight.recount(gravel)!;
        expect(texts([recounted]).single, '0.11 ton (gravel)');
        expect(
          recounted.weight.hundredthsOfPound,
          closeTo(2 / 27 * 3000 * 100, 1e-6),
        );
      });

      test('the shown volume is the number the formatter writes, in every '
          'unit and at the half-way values 0.725yd³ and 1.005yd³', () {
        const volumes = [
          Volume(0.725 * 27, unit: Unit.yard),
          Volume(1.005 * 27, unit: Unit.yard),
          Volume(2.675 * 27, unit: Unit.yard),
          Volume(0.7243 * 27, unit: Unit.yard),
          Volume(1750.7 * 27, unit: Unit.yard),
          Volume(19999999.99 * 27, unit: Unit.yard),
          Volume(20.005),
          Volume(0.125),
          Volume(1.005 / 1728, unit: Unit.inch),
          Volume(123.455 / 1728, unit: Unit.inch),
          Volume(0.725 / 12, unit: Unit.boardFoot),
          Volume(50.1751 / 12, unit: Unit.boardFoot),
          Volume(35.31466672148859 * 1.005, unit: Unit.metre),
          Volume(35.31466672148859 * 0.725, unit: Unit.metre),
        ];
        for (final volume in volumes) {
          expect(
            inTheUnitOf(volume, imperial(volume).first.cubicYardsAsFirstMade),
            closeTo(writtenNumber(volume), 1e-6),
            reason: 'the display writes ${formatter.format(volume)}',
          );
        }
      });

      // The engine returns the weight as it is. This one is above the
      // limit of 19,999,999.99 in the largest weight unit, so the user never
      // reads this text: the strip offers no such weight
      // (`QuantityFormatter.isTooLarge`; Section 5, "Too large").
      test('the largest volume the parser accepts, 19,999,999.99yd³ of '
          'concrete, comes out of the engine as the raw weight '
          '40,499,999.98 ton, above the Too large limit', () {
        const largest = Volume(19999999.99 * 27, unit: Unit.yard);
        expect(texts(imperial(largest)).first, '40,499,999.98 ton (concrete)');
      });

      test('a density is usable when it is a finite number above zero', () {
        expect(concrete.isUsable, isTrue);
        expect(
          const NamedDensity(name: 'x', poundsPerCubicYard: 0.01).isUsable,
          isTrue,
        );
        expect(
          const NamedDensity(name: 'x', poundsPerCubicYard: 0).isUsable,
          isFalse,
        );
        expect(
          const NamedDensity(name: 'x', poundsPerCubicYard: -4050).isUsable,
          isFalse,
        );
        expect(
          const NamedDensity(
            name: 'x',
            poundsPerCubicYard: double.infinity,
          ).isUsable,
          isFalse,
        );
      });

      test('weights and densities compare by what they carry', () {
        const weight = MaterialWeight(
          volume: elevenCubicYards,
          density: concrete,
          system: MeasurementSystem.imperial,
        );
        expect(
          const MaterialWeight(
            volume: elevenCubicYards,
            density: NamedDensity(name: 'concrete', poundsPerCubicYard: 4050),
            system: MeasurementSystem.imperial,
          ),
          weight,
        );
        expect(weight.recount(gravel), isNot(weight));
        expect(weight.recount(concrete), weight);
        expect(
          const MaterialWeight(
            volume: elevenCubicYards,
            density: concrete,
            system: MeasurementSystem.metric,
          ),
          isNot(weight),
        );
      });
    });

    test('counts and sizes compare by what they carry', () {
      final size = inches(48, 96);
      const count = TradeCount(
        trade: Trade.drywall,
        area: area180,
        size: PieceSize(
          width: Length(3072, unit: Unit.inch),
          height: Length(6144, unit: Unit.inch),
        ),
      );
      expect(
        TradeCount(trade: Trade.drywall, area: area180, size: size),
        count,
      );
      expect(count.recount(inches(48, 108)), isNot(count));
      expect(count.recount(inches(48, 96)), count);
      expect(const Trades(), trades);
    });
  });
}
