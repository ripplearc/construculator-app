import 'dart:math';

import 'package:construculator/libraries/calculator_engine/cost.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:construculator/libraries/calculator_engine/quantity_formatter.dart';
import 'package:equatable/equatable.dart';

/// The two trades that count pieces over an area (UX Design Doc Section 9,
/// "Drywall sheets and masonry pieces"): what the strip calls the offer and
/// what the accepted result is called.
enum Trade {
  /// Sheets of drywall from the sheet-size store.
  drywall('Drywall', 'Number of sheets', 'Drywall covered area'),

  /// Blocks, bricks or tiles from the masonry-size store.
  masonry('Masonry', 'Number of pieces', 'Masonry covered area');

  /// The key the strip labels the offer by.
  final String offerKey;

  /// The key the accepted count is labelled by.
  final String resultKey;

  /// The key an area is labelled by once the trade's key was pressed on it
  /// (walkthroughs 19.1 and 19.2: "[Drywal] relabels it Drywall covered
  /// area 180ft²").
  final String coveredAreaKey;

  const Trade(this.offerKey, this.resultKey, this.coveredAreaKey);
}

/// One stored piece: a sheet, a block, a brick or a tile, as the trade
/// store holds it.
final class PieceSize extends Equatable {
  /// The piece's width.
  final Length width;

  /// The piece's height.
  final Length height;

  /// What the store calls this piece, so that two stored pieces of one
  /// size are told apart; `null` for a size that is no stored row. It is
  /// no part of the piece's measure.
  final String? id;

  const PieceSize({required this.width, required this.height, this.id});

  /// The piece's face in square ticks, from the exact sides
  /// ([Length.preciseTicks]): a metric or a decimal-inch side is no whole
  /// number of ticks, and a face rounded before the division counts 172.8
  /// m² of 1200 × 2400 mm sheets as 59.99 instead of 60 (Sections 6 and 9:
  /// nothing is rounded until it is displayed).
  double get squareTicks => width.preciseTicks * height.preciseTicks;

  /// Whether both sides are longer than zero, so the piece has a face to
  /// divide by. Each side is checked on its own: two negative sides make a
  /// positive face, and a size of −6in × −6in is no size at all ("Size must
  /// be more than zero"; product owner, 5 November 2026).
  bool get hasFace => width.preciseTicks > 0 && height.preciseTicks > 0;

  /// Whether [other] measures the same, whatever unit each side was typed
  /// in and whichever stored row it is: 4ft x 8ft is 48in x 96in, and 96in x
  /// 48in is another size (decision tree rows 434 and 496).
  bool hasTheSidesOf(PieceSize other) =>
      width.preciseTicks == other.width.preciseTicks &&
      height.preciseTicks == other.height.preciseTicks;

  @override
  List<Object?> get props => [width, height, id];
}

/// How many pieces of one size an area needs: the answer the strip offers
/// and, once accepted, the result that carries its size as the Sheet size
/// or Piece size pill (requirement R8). The count is `area ÷ (w × h)` with
/// no rounding up (Section 9), kept exact here and rounded to two decimals
/// at display for every size of count (0.031 reads 0.03, never the two
/// significant digits of a ratio); a recount after the pill is edited goes
/// through [recount],
/// which keeps the area the count was made from.
final class TradeCount extends Equatable {
  /// The trade the count belongs to.
  final Trade trade;

  /// The area the count covers.
  final Area area;

  /// The size one piece has.
  final PieceSize size;

  const TradeCount({
    required this.trade,
    required this.area,
    required this.size,
  });

  /// Pieces of [size] that cover [area], fractional pieces included.
  double get count => area.squareTicks / size.squareTicks;

  /// The count as the bare number the result chip holds, written to two
  /// decimals with the zeros kept, so a count under 0.005 reads 0.00
  /// (Section 9; product owner, 5 November 2026).
  Scalar get value =>
      Scalar(count, decimals: countDecimals, padsDecimals: true);

  /// The decimals a count is written with.
  static const countDecimals = 2;

  /// The same area counted in another size, as the pill recomputes it, or
  /// `null` for a size with no face — a side of zero or less, see
  /// [PieceSize.hasFace] — which is refused so that the caller keeps the
  /// last good size ("Size must be more than zero"; product owner,
  /// 5 November 2026).
  TradeCount? recount(PieceSize size) {
    if (!size.hasFace) return null;
    return TradeCount(trade: trade, area: area, size: size);
  }

  @override
  List<Object?> get props => [trade, area, size];
}

/// The concrete a length of footing takes at one stored cross-section (UX
/// Design Doc Section 9, "Concrete footing": volume (yd³) = length (ft) ×
/// (w × h ÷ 144) ÷ 27, for each stored cross-section, 16in × 8in and
/// 24in × 18in): the offer the strip makes per cross-section and, once
/// accepted, the result that carries its Cross-section pill (requirement
/// R8). The cross-section is a stored width × height like a sheet, so it
/// is a [PieceSize]. A recount after the pill is edited goes through
/// [recount], which keeps the length the volume was made from.
final class FootingVolume extends Equatable {
  /// The key the strip labels the offer by.
  static const String offerKey = 'Footing';

  /// The key the accepted volume is labelled by.
  static const String resultKey = 'Footing volume';

  /// The run of footing.
  final Length length;

  /// The cross-section of the footing.
  final PieceSize crossSection;

  /// The system of units the volume is written in: cubic yards under
  /// Imperial, cubic metres under Metric, whatever unit the length was
  /// typed in (Section 6, "Display settings": "A trade result follows the
  /// System of units setting, as a weight does. A footing mixes the typed
  /// length with a stored cross-section, so 10m then Footng reads in yd³
  /// under Imperial and in m³ under Metric"; Section 9, "(m³ under
  /// Metric)"; product manager, 17 November 2026).
  final MeasurementSystem system;

  /// A run of footing of [length] at [crossSection], written in the cubic
  /// unit of [system].
  const FootingVolume({
    required this.length,
    required this.crossSection,
    required this.system,
  });

  /// The concrete: the length times the cross-section's face, both at
  /// their precise ticks, kept exact and rounded to two decimals at
  /// display, in the cubic unit of [system].
  Volume get volume => Volume(
    length.preciseTicks /
        Length.ticksPerFoot *
        crossSection.squareTicks /
        _squareTicksPerSquareFoot,
    unit: switch (system) {
      MeasurementSystem.imperial => Unit.yard,
      MeasurementSystem.metric => Unit.metre,
    },
  );

  /// The same length of footing at another cross-section, as the pill
  /// recomputes it, or `null` for a cross-section with no face — a side of
  /// zero or less, see [PieceSize.hasFace] — which is refused so that the
  /// caller keeps the last good one ("Size must be more than zero").
  FootingVolume? recount(PieceSize crossSection) {
    if (!crossSection.hasFace) return null;
    return FootingVolume(
      length: length,
      crossSection: crossSection,
      system: system,
    );
  }

  @override
  List<Object?> get props => [length, crossSection, system];
}

/// The posts and rails a length of fence needs (Section 9, "Fence":
/// sections = ceil(length ÷ O.C.), at least 1; posts = sections + 1;
/// rails = sections × rails per section; seeds O.C. 8ft, 3 rails per
/// section). The Posts result carries the O.C. and Rails/section pills,
/// and the rails are offered as a suggestion beside it (requirement R8). A
/// recount after a pill is edited goes through [recount], which keeps the
/// length the fence was counted for. Counts use the length on screen
/// (decision C6), so [Trades.fenceFor] keeps the length as the screen
/// writes it.
final class FenceCount extends Equatable {
  /// The key the accepted posts are labelled by.
  static const String postsKey = 'Fence posts';

  /// The key the strip labels the rails offer by.
  static const String railsOfferKey = 'Rails';

  /// The key the accepted rails are labelled by.
  static const String railsKey = 'Fence rails';

  /// The run of fence, as the screen writes it.
  final Length length;

  /// The post spacing, on centre.
  final Length onCentre;

  /// Rails between two posts.
  final int railsPerSection;

  /// A run of fence of [length] with posts [onCentre] and [railsPerSection]
  /// rails between them. A spacing of zero or less has no sections, so a
  /// caller counts through [Trades.fenceFor] or [recount], which refuse it.
  const FenceCount({
    required this.length,
    required this.onCentre,
    required this.railsPerSection,
  });

  /// Sections of fence: the length over the spacing, rounded up, computed
  /// exactly over the inches so that 24m at 2.4m is ten sections and not
  /// eleven. The length is the one on screen, so a typed 80ft 0-1/64in,
  /// which reads 80ft 0in at 1/16, is ten sections at 8ft, and so are
  /// Calc 24m from 57.6m² ÷ 2.4m at 2.4m and Calc 240m from
  /// 1m² ÷ 11m × 2640 at 2m, whatever rounding their steps carried. A
  /// fence always has at least one, and lengths too long for exact sums
  /// are counted in ticks.
  int get sections => _spacingsIn(length, onCentre);

  /// One post more than there are sections.
  int get posts => sections + 1;

  /// The rails of every section.
  int get rails => sections * railsPerSection;

  /// The posts as the whole number the result chip holds.
  Scalar get postsValue => Scalar(posts.toDouble(), decimals: 0);

  /// The rails as the whole number the result chip holds.
  Scalar get railsValue => Scalar(rails.toDouble(), decimals: 0);

  /// The same length of fence at another spacing or with other rails per
  /// section, as the pills recompute it, or `null` for a spacing of zero
  /// or less, rails below zero, or so many rails that their count passes
  /// 2⁵³, which are refused so that the caller keeps the last good pill.
  FenceCount? recount({Length? onCentre, int? railsPerSection}) {
    final spacing = onCentre ?? this.onCentre;
    final rails = railsPerSection ?? this.railsPerSection;
    if (!_isAboveZero(spacing) || rails < 0) return null;
    return FenceCount(
      length: length,
      onCentre: spacing,
      railsPerSection: rails,
    )._withRailsCounted();
  }

  FenceCount? _withRailsCounted() =>
      railsPerSection > _largestWholeNumberADoubleHolds ~/ sections
      ? null
      : this;

  @override
  List<Object?> get props => [length, onCentre, railsPerSection];
}

/// The members along a span at one on-centre spacing (Section 9, "Quantity
/// at on-centre spacing": members = ceil(length ÷ spacing) + 1 for each
/// stored spacing, 16in and 24in): the offer the strip makes per spacing
/// and, once accepted, the result that carries its O.C. pill (requirement
/// R8). A recount after the pill is edited goes through [recount], which
/// keeps the span: 22ft 8-3/4in at 19.5in gives 15.
final class SpacingCount extends Equatable {
  /// The key the strip labels the offer by.
  static const String offerKey = 'Qty';

  /// The key the accepted count is labelled by.
  static const String resultKey = 'Quantity';

  /// The span the members are laid along, as the screen writes it.
  final Length span;

  /// The spacing, on centre.
  final Length spacing;

  /// Members along [span] at [spacing] on centre. A spacing of zero or
  /// less has no members, so a caller counts through
  /// [Trades.spacingCountsFor] or [recount], which leave it out.
  const SpacingCount({required this.span, required this.spacing});

  /// The members: the span over the spacing, rounded up as
  /// [FenceCount.sections] rounds it, plus the one that closes the span.
  int get members => _spacingsIn(span, spacing) + 1;

  /// The members as the whole number the result chip holds.
  Scalar get value => Scalar(members.toDouble(), decimals: 0);

  /// The same span at another spacing, as the pill recomputes it, or
  /// `null` for a spacing of zero or less, which is refused so that the
  /// caller keeps the last good one.
  SpacingCount? recount(Length spacing) {
    if (!_isAboveZero(spacing)) return null;
    return SpacingCount(span: span, spacing: spacing);
  }

  @override
  List<Object?> get props => [span, spacing];
}

/// A stored material and its density, as the densities store holds it (UX
/// Design Doc Section 9, "Weight": concrete 4,050, gravel 3,000, sand
/// 2,700 lb/yd³; + Add material extends the list).
final class NamedDensity extends Equatable {
  /// The material's name as the user typed it.
  final String name;

  /// The density in pounds per cubic yard, the stored unit whatever the
  /// display setting (Appendix C).
  final double poundsPerCubicYard;

  /// The material [name] at [poundsPerCubicYard].
  const NamedDensity({required this.name, required this.poundsPerCubicYard});

  /// Whether the density can weigh anything: a finite number above zero.
  bool get isUsable => poundsPerCubicYard.isFinite && poundsPerCubicYard > 0;

  @override
  List<Object?> get props => [name, poundsPerCubicYard];
}

/// The weight of a volume of one named material (Section 9, "Weight":
/// weight = volume (yd³) × density (lb/yd³), rendered in tons, or metric
/// tons under the metric system; requirement R11). The first stored
/// material is the offer the strip proposes; once accepted, every other
/// stored material answers the same volume, and the chosen one is the
/// Density pill. A recount after the pill is edited goes through
/// [recount], which keeps the volume the weight was made from.
///
/// The volume is weighed as the answer was first made, before any unit
/// tap, at two decimals in the unit it was made in (rule 4.15: weight uses
/// the quantity shown on screen, and a unit tap does not change it): 22ft
/// of footing shows 0.72yd³ and weighs 1.46 ton of concrete, not the 1.47
/// ton its exact 0.7243yd³ would come to (S50), and 2ft³ weighs 0.15 ton,
/// also once the Yards key writes it as 0.07yd³ and the Feet key writes it
/// as 2ft³ again (CA-1517). A volume too small to show as a number is weighed at
/// its stored value (same rule: "a result shown in words uses the stored
/// value"), so 0.004yd³ of concrete weighs 16.2lbs and never exactly 0. A
/// typed volume shows as it was typed, so it is weighed as it was typed, as
/// a cost is priced (row 624): 2.005yd³ of concrete weighs 4.06 ton, never
/// the 4.05 ton of 2.00yd³.
final class MaterialWeight extends Equatable {
  /// The key the strip labels the offer and the accepted weight by.
  static const String key = 'Weight';

  /// The volume weighed.
  final Volume volume;

  /// The material it is made of.
  final NamedDensity density;

  /// The system of units the weight is written in: tons under Imperial,
  /// metric tons under Metric.
  final MeasurementSystem system;

  /// Whether [volume] is a value the user typed, which the display shows as
  /// typed, so it is weighed as stored; an answer is shown, and weighed,
  /// rounded.
  final bool isTyped;

  /// A [volume] of [density]'s material, weighed in the tons of [system],
  /// typed when [isTyped].
  const MaterialWeight({
    required this.volume,
    required this.density,
    required this.system,
    this.isTyped = false,
  });

  /// The cubic yards the display showed for [volume] when it was first
  /// made: its amount in [Volume.firstMadeIn] — board feet, or the cube of
  /// a length unit — rounded as a result is, half up to two decimals, and
  /// read back, whatever unit a later tap writes it in. A typed amount is
  /// read back as typed, and one that rounds to 0.00, shown in words and
  /// not as a number, as stored.
  double get cubicYardsAsFirstMade {
    final asFirstMade = _asFirstMade;
    final stored = _amountInItsUnit(asFirstMade);
    final shown = QuantityFormatter.volumeOrCountAsWritten(stored);
    final weighed = isTyped || shown == 0 ? stored : shown;
    return weighed /
        _unitsPerCubicFoot(asFirstMade.unit) /
        _cubicFeetPerCubicYard;
  }

  /// The weight, kept exact in hundredths of a pound and rounded at
  /// display. The shown volume is carried as a fraction of a cubic yard
  /// up to the one division at the end, so a weight that lands on a
  /// half-way value stays on it and is rounded at display as a typed
  /// weight is: 2.01yd³ of gravel at 3,000 lb/yd³ is 6,030lbs and reads
  /// 3.02 ton, never 3.01 from a floating-point error just below the
  /// half-way value. A volume too large for the exact fraction is weighed
  /// through [cubicYardsAsFirstMade], and so is a typed one, whose decimals
  /// need not end at two; its product is read back at fourteen digits, so
  /// that 2.01yd³ typed lands on the same half-way value.
  Weight get weight => Weight(_hundredthsOfPound, unit: tonUnder(system));

  /// The ton a weight is written in under [system] (Appendix C: "Weights
  /// render in tons or in metric tons").
  static Unit tonUnder(MeasurementSystem system) => switch (system) {
    MeasurementSystem.imperial => Unit.ton,
    MeasurementSystem.metric => Unit.metricTon,
  };

  Volume get _asFirstMade => volume.spelledIn(volume.firstMadeIn);

  double get _hundredthsOfPound {
    if (isTyped) {
      final hundredths =
          cubicYardsAsFirstMade *
          density.poundsPerCubicYard *
          _hundredthsPerPound;
      return double.parse(hundredths.toStringAsPrecision(_exactDigits));
    }
    final asFirstMade = _asFirstMade;
    final shown = QuantityFormatter.volumeOrCountAsWritten(
      _amountInItsUnit(asFirstMade),
    );
    final poundsPerCubicYard = density.poundsPerCubicYard;
    if (shown == 0) {
      return cubicYardsAsFirstMade * poundsPerCubicYard * _hundredthsPerPound;
    }
    try {
      final cubicYards =
          Rational(
            (shown * _hundredthsPerResult).round(),
            _hundredthsPerResult,
          ) *
          _cubicYardsPerUnit(asFirstMade.unit);
      return cubicYards.numerator *
          poundsPerCubicYard *
          _hundredthsPerPound /
          cubicYards.denominator;
    } on RationalOverflow {
      return cubicYardsAsFirstMade * poundsPerCubicYard * _hundredthsPerPound;
    }
  }

  /// The same volume of another material, as the pill recomputes it, or
  /// `null` for a density that can weigh nothing ([NamedDensity.isUsable]),
  /// which is refused so that the caller keeps the last good one.
  MaterialWeight? recount(NamedDensity density) {
    if (!density.isUsable) return null;
    return MaterialWeight(
      volume: volume,
      density: density,
      system: system,
      isTyped: isTyped,
    );
  }

  static const int _exactDigits = 14;

  @override
  List<Object?> get props => [volume, density, system, isTyped];
}

const int _cubicFeetPerCubicYard = 27;

const int _hundredthsPerPound = 100;

const int _squareTicksPerSquareFoot =
    Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;

bool _isAboveZero(Length length) => length.preciseTicks > 0;

const int _largestWholeNumberADoubleHolds = 1 << 53;

int _spacingsIn(Length length, Length spacing) {
  try {
    final ratio = length.inches / spacing.inches;
    return max(1, ratio.isWhole ? ratio.floor() : ratio.floor() + 1);
  } on RationalOverflow {
    return max(1, (length.preciseTicks / spacing.preciseTicks).ceil());
  }
}

double _unitsPerCubicFoot(Unit unit) {
  if (unit == Unit.boardFoot) return Volume.boardFeetPerCubicFoot.toDouble();
  final feetPerUnit = Length.ticksPerFoot / unit.ticksPerUnit;
  return feetPerUnit * feetPerUnit * feetPerUnit;
}

double _amountInItsUnit(Volume volume) {
  if (volume.unit == Unit.boardFoot) return volume.boardFeet;
  final feetPerUnit = Length.ticksPerFoot / volume.unit.ticksPerUnit;
  return volume.cubicFeet * feetPerUnit * feetPerUnit * feetPerUnit;
}

const int _hundredthsPerResult = 100;

Rational _cubicYardsPerUnit(Unit unit) {
  if (unit == Unit.boardFoot) {
    return Rational(1, Volume.boardFeetPerCubicFoot * _cubicFeetPerCubicYard);
  }
  final yardsPerUnit = unit.inchesPer / Unit.yard.inchesPer;
  return yardsPerUnit * yardsPerUnit * yardsPerUnit;
}

/// The material rules of UX Design Doc Section 9: an area on the tape
/// becomes a sheet count for every stored drywall size, or a piece count
/// for every stored masonry size, one offer per size in the store's order;
/// a length becomes concrete for every stored footing cross-section, posts
/// and rails at the stored fence spacing, or members at every stored
/// on-centre spacing; a volume becomes a weight for every stored material;
/// a priced value becomes its cost at the stored rate of its unit. The port
/// of the prototype's `materials`, `footingChips`, `fenceCalc`,
/// `qtyOcChips`, `weightChip` and `costChipFor`, over what the trade-stores
/// repository holds; which value earns the offers, and when, is the
/// arbiter's.
class Trades extends Equatable {
  const Trades();

  /// A count of [area] for each of [sizes], in their order. An area of
  /// zero or less has no count at all, so that the screen can refuse the
  /// key ("Area must be more than zero"; product owner, 5 November 2026),
  /// and so has an area that is not a finite number, which nothing on the
  /// tape produces today and which no formatter could write.
  /// A size with no face — a width or a height of zero or less, see
  /// [PieceSize.hasFace] — counts nothing and is left out, because nothing
  /// divides by it.
  List<TradeCount> countsFor(Trade trade, Area area, List<PieceSize> sizes) {
    final ticks = area.squareTicks;
    if (!ticks.isFinite || ticks <= 0) return const [];
    return [
      for (final size in sizes)
        if (size.hasFace) TradeCount(trade: trade, area: area, size: size),
    ];
  }

  /// The concrete of [length] at each of [crossSections], in their order.
  /// A length of zero or less takes no concrete at all, so that the screen
  /// can refuse the key with the red Alert "Length must be more than zero"
  /// (design doc 21.3, "Keys that must also answer"); a cross-section with
  /// no face — see [PieceSize.hasFace] — is left out. A length is always
  /// finite ([Length.computed] refuses the rest), so that is the one guard.
  List<FootingVolume> footingVolumesFor(
    Length length,
    List<PieceSize> crossSections, {
    required MeasurementSystem system,
  }) {
    if (!_isAboveZero(length)) return const [];
    return [
      for (final crossSection in crossSections)
        if (crossSection.hasFace)
          FootingVolume(
            length: length,
            crossSection: crossSection,
            system: system,
          ),
    ];
  }

  /// The fence along [length] with posts [onCentre] and [railsPerSection]
  /// rails between them, counted on [length] as the screen writes it under
  /// [preferences] (decision C6); `null` for a length of zero or less, a
  /// spacing of zero or less, rails below zero, none of which the screen
  /// lets through, or so many rails per section that the rails count
  /// passes 2⁵³, the last whole number a count holds exactly, so that a
  /// count never wraps round to a negative number.
  FenceCount? fenceFor(
    Length length, {
    required Length onCentre,
    required int railsPerSection,
    CalculatorPreferences preferences = CalculatorPreferences.defaults,
  }) {
    if (!_isAboveZero(length) ||
        !_isAboveZero(onCentre) ||
        railsPerSection < 0) {
      return null;
    }
    return FenceCount(
      length: QuantityFormatter(
        preferences: preferences,
      ).lengthAsWritten(length),
      onCentre: onCentre,
      railsPerSection: railsPerSection,
    )._withRailsCounted();
  }

  /// The members along [span] at each of [spacings], in their order,
  /// counted on [span] as the screen writes it under [preferences]
  /// (decision C6). A span of zero or less has no members at all; a
  /// spacing of zero or less is left out.
  List<SpacingCount> spacingCountsFor(
    Length span,
    List<Length> spacings, {
    CalculatorPreferences preferences = CalculatorPreferences.defaults,
  }) {
    if (!_isAboveZero(span)) return const [];
    final written = QuantityFormatter(
      preferences: preferences,
    ).lengthAsWritten(span);
    return [
      for (final spacing in spacings)
        if (_isAboveZero(spacing))
          SpacingCount(span: written, spacing: spacing),
    ];
  }

  /// The weight of [volume] in each of [densities], in their order, the
  /// first being the material the strip proposes and the rest the ones
  /// that answer behind it, written in the tons of [system]. A volume of
  /// zero or less, or one that is not a finite number, weighs nothing at
  /// all; a density that can weigh nothing is left out. [isTyped] says
  /// [volume] is shown as it was typed, so it is weighed as typed.
  List<MaterialWeight> weightsFor(
    Volume volume,
    List<NamedDensity> densities, {
    required MeasurementSystem system,
    bool isTyped = false,
  }) {
    final cubicFeet = volume.cubicFeet;
    if (!cubicFeet.isFinite || cubicFeet <= 0) return const [];
    return [
      for (final density in densities)
        if (density.isUsable)
          MaterialWeight(
            volume: volume,
            density: density,
            system: system,
            isTyped: isTyped,
          ),
    ];
  }

  /// The cost of [value] at the rate of its unit among [rates] (Section 9,
  /// "Cost"; requirement R10), or `null` when no rate is quoted per that
  /// unit, so an acre, an in³ (decision tree row 589) or a bare number has
  /// no cost, or when the rate can price nothing. A bare number is priced
  /// per sheet only when [isSheetCount] says it is a drywall count. A value
  /// that is not a finite number has no cost, nor has an area, a volume or
  /// a count of zero or less, as it has no weight or count (rows 407, 457
  /// and 460: such a value "must be more than zero"); a count above zero
  /// that shows 0.00 costs $0.00 (row 467). [isTyped] says [value] is shown
  /// as it was typed, so it is priced as typed (row 624).
  MaterialCost? costFor(
    Quantity value,
    List<CostRate> rates, {
    bool isSheetCount = false,
    bool isTyped = false,
  }) {
    if (!_isPriceable(value)) return null;
    return MaterialCost.of(
      value,
      rates,
      isSheetCount: isSheetCount,
      isTyped: isTyped,
    );
  }

  /// The cost of [value] at [rate], whatever unit [value] is shown in, as
  /// an accepted cost is made again after an edit ([MaterialCost.at]), or
  /// `null` for a value of another kind than [rate] prices, one with no cost
  /// as [costFor] says, or a rate that can price nothing.
  MaterialCost? costAt(
    CostRate rate,
    Quantity value, {
    bool isSheetCount = false,
    bool isTyped = false,
  }) {
    if (!_isPriceable(value)) return null;
    return MaterialCost.at(
      rate,
      value,
      isSheetCount: isSheetCount,
      isTyped: isTyped,
    );
  }

  static bool _isPriceable(Quantity value) => switch (value) {
    Area(:final squareTicks) => squareTicks.isFinite && squareTicks > 0,
    Volume(:final cubicFeet) => cubicFeet.isFinite && cubicFeet > 0,
    Scalar(:final value) => value.isFinite && value > 0,
    _ => true,
  };

  @override
  List<Object?> get props => const [];
}
