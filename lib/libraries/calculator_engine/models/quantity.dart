import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:equatable/equatable.dart';

/// A finished value on the tape: a magnitude in its dimension's canonical
/// unit, plus the unit it is spelled in on screen.
///
/// Values are stored once, in canonical units, and only the display changes
/// (UX Design Doc rule 4.14): re-spelling 18ft 8in as 6.22yd keeps the same
/// [Length.ticks], so the area it belongs to stays 410.67ft² (rule 4.15).
/// The subclasses are sealed so that arithmetic and formatting can switch
/// over every dimension exhaustively.
sealed class Quantity extends Equatable {
  /// The largest number a value may show in the unit it is written in, the
  /// limit Construction Master Pro keeps (Section 5, "Too large"; owner
  /// decision of 3 October 2026). A typed number stops at it and an answer
  /// above it reads "Too large"; there is no scientific form.
  static const double largestShown = 19999999.99;

  const Quantity();

  /// The dimension this value measures.
  Dimension get dimension;

  /// The unit the value is written in, or `null` for a value that has none:
  /// an angle, a plain number or a sum of money.
  Unit? get unit => null;
}

/// A distance, kept exactly as it was typed (UX Design Doc Section 6,
/// "Precision and storage"): a decimal foot, a feet-inch-fraction compound
/// and a metric length are all one exact [Rational] of inches, because an
/// inch is exactly 25.4 mm. Nothing is rounded until it is displayed, so
/// 17.32 ft × 1 still reads 17.32ft and 2 cm × 3 cm is exactly 6cm². A
/// length a rule computed ([Length.computed]) is kept the same way, to the
/// nearest 1/8192 of a tick, until it is displayed.
///
/// [ticks], the whole number of 1/64 in nearest the length, is the view
/// the fraction formatter, the tick limit and the prototype's rounding
/// points read; a feet-inch-fraction value is a whole number of ticks, so
/// for it the view is the value.
final class Length extends Quantity {
  /// Ticks of 1/64 inch in one inch.
  static const int ticksPerInch = 64;

  /// The largest tick count a length may reach: 2⁵³, the last whole number
  /// a double still holds exactly. The arithmetic refuses an answer past it
  /// and a rule answers nothing for one, so a computed length past it is an
  /// assertion, never a value.
  static const int maxTicks = 1 << 53;

  /// Ticks of 1/64 inch in one foot.
  static const int ticksPerFoot = 768;

  /// Parts of a tick a computed length ([Length.computed]) is kept to:
  /// 1/8192, the resolution a quotient of lengths is kept to. One part is
  /// 0.000048mm, the largest power of two below the half of 0.0001mm that
  /// a millimetre is rounded at, so the one part a smaller length is kept
  /// as reads "Under 0.0001mm" and never as a number.
  static const int partsPerTick = 1 << 13;

  static const int _partsOfALongLength = 1 << 9;

  static const int _longLengthTicks = 1 << 44;

  static const int _tooSmallPartsPerTick = 1 << 9;

  final int _wholeTicks;
  final Rational? _exactInches;

  /// The length unit the value is written in. [Unit.footInch] is the trade
  /// compound; every other length unit renders as a decimal or a fraction.
  @override
  final Unit unit;

  /// Whether a number that came through double math, such as a trig ratio,
  /// scaled the length on its way here (30 SIN × 10m), or the area or volume
  /// it was divided out of. Such a length keeps the float-noise band in a
  /// sum or difference, as an area does (UX Design Doc Section 6, "A true
  /// zero still reads 0"); a typed length and exact arithmetic on it need
  /// none. Two lengths still compare by their ticks and unit alone.
  final bool cameThroughDoubleMath;

  /// The ticks of 1/64 inch the length had before [Length.computed] rounded
  /// it, or `null` for a length that never was. The arithmetic goes on from
  /// them, so the rounding never grows with the next step: 1m × SIN 45 ÷
  /// SIN 45 × 1m is 1m² and not a hair less (rule 4.15). Two lengths still
  /// compare by their kept ticks and unit alone.
  final double? unroundedTicks;

  /// Whether a sum or a rule worked the length out, where a typed length was
  /// entered by the user. A unit key does not change it. A count over a
  /// worked-out length rounds it once first (UX Design Doc Section 9,
  /// "Fence"). Two lengths still compare by their ticks and unit alone.
  final bool isWorkedOut;

  /// The unit the length was first made in, before any unit tap, as an area
  /// keeps it ([Area.firstMadeIn]). It decides the step a worked-out length
  /// is counted at: 1mm for a metric unit. Two lengths still compare by
  /// their ticks and unit alone.
  final Unit firstMadeIn;

  /// Whether the length was rounded to the nearest [partsPerTick]th of a
  /// tick on its way here, because its exact value was not known or
  /// outgrew a [Rational] ([Length.computed]). A difference as small as
  /// that rounding may be the rounding itself, where the same difference
  /// between exact lengths is real (rule 4.15).
  bool get isKeptToPartOfATick => unroundedTicks != null;

  /// Whether the length is real but below 1/512 of a tick, 1/32768 inch, and
  /// is no longer an exact fraction (UX Design Doc Section 5, "Too small").
  /// That line is the doc's and is coarser than [partsPerTick]. A step of a
  /// chain goes on from such a length; it is refused only as an answer
  /// ([ChainFailed.answerTooSmall]).
  bool get isTooSmallToKeep => switch (unroundedTicks) {
    final ticks? => ticks != 0 && (ticks * _tooSmallPartsPerTick).abs() < 1,
    null => false,
  };

  /// A length of a whole number of ticks of 1/64 inch, which is every
  /// feet-inch-fraction value and the prototype's rounding points.
  const Length(
    int ticks, {
    required this.unit,
    this.isWorkedOut = false,
    Unit? firstMadeIn,
  }) : _wholeTicks = ticks,
       _exactInches = null,
       cameThroughDoubleMath = false,
       unroundedTicks = null,
       firstMadeIn = firstMadeIn ?? unit,
       assert(
         unit == Unit.inch ||
             unit == Unit.foot ||
             unit == Unit.footInch ||
             unit == Unit.yard ||
             unit == Unit.metre ||
             unit == Unit.centimetre ||
             unit == Unit.millimetre,
         'a length needs a length unit',
       );

  /// A length of exactly [inches], as the parser keeps a typed value.
  const Length.exact(
    Rational inches, {
    required this.unit,
    this.cameThroughDoubleMath = false,
    this.isWorkedOut = false,
    Unit? firstMadeIn,
  }) : _wholeTicks = 0,
       _exactInches = inches,
       unroundedTicks = null,
       firstMadeIn = firstMadeIn ?? unit,
       assert(
         unit == Unit.inch ||
             unit == Unit.foot ||
             unit == Unit.footInch ||
             unit == Unit.yard ||
             unit == Unit.metre ||
             unit == Unit.centimetre ||
             unit == Unit.millimetre,
         'a length needs a length unit',
       );

  const Length._kept(
    Rational inches,
    double ticks, {
    required this.unit,
    required this.isWorkedOut,
    required this.firstMadeIn,
  }) : _wholeTicks = 0,
       _exactInches = inches,
       cameThroughDoubleMath = true,
       unroundedTicks = ticks;

  /// A length a rule computed — a diagonal, a rise, a run — kept to the
  /// nearest [partsPerTick]th of a tick so that it is rounded once, at
  /// display (UX Design Doc Section 6, "Nothing is rounded until it is
  /// displayed"; Section 8, the formulas are computed exactly): 13ft by
  /// 13ft reads 18.38ft, where a whole tick would read 18.39ft. A real length
  /// below half a part is kept as one part, never as 0, so that it reads
  /// "Under 1/16in" and not 0ft 0in (Section 6, "Under 1/16in"), while
  /// [unroundedTicks] says how small it is. [ticks] must be finite and within [maxTicks]: a rule that computes a length
  /// answers nothing for a value past either, and the assert is the
  /// backstop. The reduced fraction always fits a [Rational]: a double
  /// carries 53 significant bits, so once the power of two is divided out
  /// the numerator is at most 2⁵³. From 2⁴⁴ ticks on, a double holds no more
  /// than 512 parts of a tick, so the count is taken in those and still fits
  /// an `int`.
  ///
  /// [isWorkedOut] is false only for a typed length whose exact fraction
  /// outgrew a [Rational].
  factory Length.computed(
    double ticks, {
    required Unit unit,
    bool isWorkedOut = true,
    Unit? firstMadeIn,
  }) {
    assert(
      ticks.isFinite && ticks.abs() <= maxTicks,
      'a computed length is finite and within range',
    );
    final parts = ticks.abs() < _longLengthTicks
        ? partsPerTick
        : _partsOfALongLength;
    final nearestParts = (ticks * parts).round();
    final keptParts = nearestParts == 0 ? ticks.sign.toInt() : nearestParts;
    return Length._kept(
      Rational(keptParts, ticksPerInch * parts).reduced,
      ticks,
      unit: unit,
      isWorkedOut: isWorkedOut,
      firstMadeIn: firstMadeIn ?? unit,
    );
  }

  @override
  Dimension get dimension => Dimension.length;

  /// The exact length in inches: as typed, or a computed length's value to
  /// the nearest [partsPerTick]th of a tick.
  Rational get inches => _exactInches ?? Rational(_wholeTicks, ticksPerInch);

  /// The whole number of ticks of 1/64 inch nearest the length, a half
  /// tick rounded up as the prototype's `Math.round` does.
  ///
  /// The view never throws: a length the parser keeps carries at most 2⁵³
  /// in its numerator, so 64 times it still fits an `int`, and a length
  /// past the tick limit reaches the arithmetic, which refuses it as out
  /// of range. Scaling through `Rational *` would throw
  /// [RationalOverflow] for every length between 2⁴⁷ and 2⁵³ inches.
  int get ticks {
    final exact = _exactInches;
    if (exact == null) return _wholeTicks;
    return Rational(exact.numerator * ticksPerInch, exact.denominator).round();
  }

  /// The length in ticks of 1/64 inch with its fraction of a tick, which
  /// the rules compute with: the exact inches times 64, as a double.
  double get preciseTicks {
    if (_exactInches case final exact?) {
      return exact.numerator * ticksPerInch / exact.denominator;
    }
    return _wholeTicks.toDouble();
  }

  /// The same distance written in another length unit, still first made in
  /// [firstMadeIn].
  Length spelledIn(Unit unit) {
    if (unroundedTicks case final ticks?) {
      return Length.computed(
        ticks,
        unit: unit,
        isWorkedOut: isWorkedOut,
        firstMadeIn: firstMadeIn,
      );
    }
    if (_exactInches case final exact?) {
      return Length.exact(
        exact,
        unit: unit,
        cameThroughDoubleMath: cameThroughDoubleMath,
        isWorkedOut: isWorkedOut,
        firstMadeIn: firstMadeIn,
      );
    }
    return Length(
      _wholeTicks,
      unit: unit,
      isWorkedOut: isWorkedOut,
      firstMadeIn: firstMadeIn,
    );
  }

  /// How many [unit]s the length is, for a decimal rendering. Exact while
  /// the quotient fits a [Rational]; past that (99,999,999,999,999in in
  /// metres, where the metre's 5000/127in pushes the fraction over its
  /// limit) it is taken in double math, which still holds every digit a
  /// decimal rendering shows, so a typed length near the limit converts
  /// instead of throwing [RationalOverflow].
  double amountIn(Unit unit) {
    try {
      return (inches / unit.inchesPer).toDouble();
    } on RationalOverflow {
      return inches.toDouble() / unit.inchesPer.toDouble();
    }
  }

  @override
  List<Object?> get props => [preciseTicks, unit];
}

/// A surface. Two lengths multiplied give square ticks; the unit is the
/// length unit the area is written in (ft², yd², in², m², cm², mm²), or
/// [Unit.acre]. The ft-in compound is two tokens, not a unit that can be
/// squared, so it is refused here.
final class Area extends Quantity {
  /// Square ticks in one square inch (64 × 64).
  static const int squareTicksPerSquareInch = 4096;

  /// Square inches in one square foot.
  static const int squareInchesPerSquareFoot = 144;

  /// Square feet in one acre.
  static const int squareFeetPerAcre = 43560;

  /// The area in square ticks.
  final double squareTicks;

  /// The unit the area is written in: a length unit for its squared form, or
  /// [Unit.acre].
  @override
  final Unit unit;

  /// The area exactly, in square inches, as it was typed or as exact
  /// arithmetic on typed values left it (UX Design Doc Section 6,
  /// "Precision and storage"): 99.9m² is 2,497,500,000/16,129in², and 3m ×
  /// 4m is the product of the two lengths' exact inches. `null` for an area
  /// that came through double math — a rule's π, a step whose exact result
  /// outgrew a [Rational]. Two areas compare by [squareTicks].
  final Rational? exactSquareInches;

  /// The unit the answer was first made in, before any unit tap. A unit tap
  /// ([spelledIn]) changes [unit] only and keeps this one, so the cost of
  /// the answer stays as it was first made (row 624).
  final Unit firstMadeIn;

  /// [squareTicks] written in [unit], first made in [firstMadeIn], which is
  /// [unit] unless a unit tap wrote the answer in another unit, with its
  /// exact value beside it when it was typed or made from exact lengths.
  const Area(
    this.squareTicks, {
    this.unit = Unit.foot,
    Unit? firstMadeIn,
    this.exactSquareInches,
  }) : firstMadeIn = firstMadeIn ?? unit,
       assert(
         unit == Unit.inch ||
             unit == Unit.foot ||
             unit == Unit.yard ||
             unit == Unit.metre ||
             unit == Unit.centimetre ||
             unit == Unit.millimetre ||
             unit == Unit.acre,
         'an area is written in a squared length unit or in acres',
       );

  @override
  Dimension get dimension => Dimension.area;

  /// The area in square feet, the unit results are computed in.
  double get squareFeet =>
      squareTicks / squareTicksPerSquareInch / squareInchesPerSquareFoot;

  /// The same area written in another unit, still first made in
  /// [firstMadeIn].
  Area spelledIn(Unit unit) => Area(
    squareTicks,
    unit: unit,
    firstMadeIn: firstMadeIn,
    exactSquareInches: exactSquareInches,
  );

  @override
  List<Object?> get props => [squareTicks, unit, firstMadeIn];
}

/// A solid, kept in cubic feet whatever unit it is written in: a length
/// unit for its cubed form (never the ft-in compound), or [Unit.boardFoot].
final class Volume extends Quantity {
  /// Board feet in one cubic foot: a board foot is 1/12 ft³.
  static const int boardFeetPerCubicFoot = 12;

  /// Cubic feet in one cubic yard: under Imperial a volume answer this large
  /// or larger is shown in yd³ first (CA-1073, product decision of 6
  /// December 2026, item 2).
  static const int cubicFeetPerCubicYard = 27;

  /// The volume in cubic feet.
  final double cubicFeet;

  /// The unit the volume is written in: a length unit for its cubed form, or
  /// [Unit.boardFoot].
  @override
  final Unit unit;

  /// The unit the answer was first made in, before any unit tap. A unit tap
  /// ([spelledIn]) changes [unit] only and keeps this one, so that a rule
  /// which counts on the answer as the screen first showed it still can.
  final Unit firstMadeIn;

  /// The volume exactly, in cubic feet, as it was typed or as exact
  /// arithmetic on typed values left it; `null` for a volume that came
  /// through double math. Two volumes compare by [cubicFeet].
  final Rational? exactCubicFeet;

  /// The unit the screen first showed the volume in: the unit an answer
  /// landed in ([shownAsAnswerUnder]), 450ft³ in yd³ under Imperial, and
  /// the unit it was written in for any other volume, so ( 50ft³ ) = is
  /// first shown in ft³. A unit tap and a new System of units keep it, so
  /// neither changes the cost of the answer (rules 4.14 and 4.15; row 624:
  /// "Cost keeps the amount as it was first shown").
  final Unit firstShownIn;

  /// [cubicFeet] written in [unit], first made in [firstMadeIn] and first
  /// shown in [firstShownIn], both [unit] unless the answer landed in
  /// another unit or a unit tap wrote it in one.
  const Volume(
    this.cubicFeet, {
    this.unit = Unit.foot,
    Unit? firstMadeIn,
    Unit? firstShownIn,
    this.exactCubicFeet,
  }) : firstMadeIn = firstMadeIn ?? unit,
       firstShownIn = firstShownIn ?? unit,
       assert(
         unit == Unit.inch ||
             unit == Unit.foot ||
             unit == Unit.yard ||
             unit == Unit.metre ||
             unit == Unit.centimetre ||
             unit == Unit.millimetre ||
             unit == Unit.boardFoot,
         'a volume is written in a cubed length unit or in board feet',
       );

  @override
  Dimension get dimension => Dimension.volume;

  /// The volume in board feet.
  double get boardFeet => cubicFeet * boardFeetPerCubicFoot;

  /// Whether the volume is lumber counted in board feet, whatever unit a tap
  /// writes it in: lumber is priced per thousand and never weighed.
  bool get isMadeInBoardFeet => firstMadeIn == Unit.boardFoot;

  /// The same volume written in another unit, still first made in
  /// [firstMadeIn] and first shown in [firstShownIn].
  Volume spelledIn(Unit unit) => Volume(
    cubicFeet,
    unit: unit,
    firstMadeIn: firstMadeIn,
    firstShownIn: firstShownIn,
    exactCubicFeet: exactCubicFeet,
  );

  /// This volume as an answer first shows it under [system]: under Imperial
  /// cubic feet of one cubic yard or more show in yd³, still first made in
  /// ft³ (CA-1073, product decision of 6 December 2026, item 2); any other
  /// volume shows as it is. The unit it shows in is the one it is
  /// [firstShownIn] from now on.
  Volume shownAsAnswerUnder(MeasurementSystem system) {
    final landsInYards =
        unit == Unit.foot &&
        system == MeasurementSystem.imperial &&
        cubicFeet >= cubicFeetPerCubicYard;
    final shownIn = landsInYards ? Unit.yard : unit;
    return Volume(
      cubicFeet,
      unit: shownIn,
      firstMadeIn: firstMadeIn,
      firstShownIn: shownIn,
      exactCubicFeet: exactCubicFeet,
    );
  }

  @override
  List<Object?> get props => [cubicFeet, unit, firstMadeIn, firstShownIn];
}

/// A mass, kept in hundredths of a pound whatever unit it is written in.
final class Weight extends Quantity {
  /// The weight in hundredths of a pound.
  final double hundredthsOfPound;

  /// The weight unit the value is written in.
  @override
  final Unit unit;

  /// The weight exactly, in hundredths of a pound, as it was typed or as
  /// exact arithmetic on typed values left it; `null` for a weight that came
  /// through double math. Two weights compare by [hundredthsOfPound].
  final Rational? exactHundredthsOfPound;

  /// A weight of [hundredthsOfPound], with its exact value beside it when it
  /// was typed or made from typed weights.
  const Weight(
    this.hundredthsOfPound, {
    this.unit = Unit.pound,
    this.exactHundredthsOfPound,
  }) : assert(
         unit == Unit.pound ||
             unit == Unit.kilogram ||
             unit == Unit.ton ||
             unit == Unit.metricTon,
         'a weight needs a weight unit',
       );

  @override
  Dimension get dimension => Dimension.weight;

  /// The same weight written in another weight unit.
  Weight spelledIn(Unit unit) => Weight(
    hundredthsOfPound,
    unit: unit,
    exactHundredthsOfPound: exactHundredthsOfPound,
  );

  @override
  List<Object?> get props => [hundredthsOfPound, unit];
}

/// How an angle is written on screen: decimal degrees (27.55°), the way a
/// survey sheet writes it, degrees, minutes and seconds (27°33'10"), or the
/// two ways a roofer writes a pitch, inches of rise per 12 inches of run
/// (16in/12in) and a percent grade (133.33%).
///
/// Spellings of one number, not units (UX Design Doc Section 6,
/// "Conversions offered": angle answers offer their D:M:S spelling; Section
/// 8: pressing Pitch cycles the three pitch spellings), which is why it
/// sits beside the degrees the way a length's unit sits beside its ticks,
/// and why re-spelling an angle never touches them (rule 4.15).
enum AngleSpelling {
  /// Decimal degrees, to two decimals at display and more near 0° and 90°.
  degrees,

  /// Degrees, then minutes and seconds padded to two digits.
  degreesMinutesSeconds,

  /// The pitch as inches of rise per 12 inches of run, the trade form of
  /// Section 8 ("Right triangle"): the tangent of the angle times 12, at the
  /// Fractional resolution setting, so 53.13° reads 16in/12in.
  risePerFoot,

  /// The pitch as a percent grade (Section 8): the tangent of the angle
  /// times 100, to two decimals, so 53.13° reads 133.33% and 4.004° reads
  /// 7%.
  grade;

  /// The spelling the Pitch key moves to from this one: in/12in, then
  /// degrees, then grade, and back (Section 8: "Pressing Pitch cycles the
  /// three spellings"); a survey angle joins the cycle at degrees.
  AngleSpelling get nextPitchSpelling => switch (this) {
    risePerFoot => degrees,
    degrees || degreesMinutesSeconds => grade,
    grade => risePerFoot,
  };
}

/// A rotation in decimal degrees, whichever spelling it wears.
final class Angle extends Quantity {
  /// The angle in decimal degrees.
  final double degrees;

  /// How the angle is written; degrees unless a conversion re-spelled it.
  final AngleSpelling spelling;

  const Angle(this.degrees, {this.spelling = AngleSpelling.degrees});

  /// The angle whose tangent is [riseOverRun], in degrees (UX Design Doc
  /// Section 8, "Right triangle"): a rise of 6 over a run of 12 is 26.57°.
  factory Angle.ofRiseOverRun(double riseOverRun) =>
      Angle(math.atan(riseOverRun) * 180 / math.pi);

  /// The pitch of [inches] of rise per 12in of run, in that spelling (UX
  /// Design Doc rule 4.10; Section 8): 6in/12in is 26.57°.
  factory Angle.ofRisePerFoot(double inches) => Angle.ofRiseOverRun(
    inches / inchesPerFootOfRun,
  ).spelledAs(AngleSpelling.risePerFoot);

  /// The pitch a length typed under Pitch stands for, read as the [rise]
  /// per 12in of run at its precise ticks: [Pitch] 6 [Inch] is 26.57°, in
  /// the rise spelling. The one reading the angle drawer and the strip both
  /// use, so the two always agree (rule 4.16).
  factory Angle.ofRise(Length rise) =>
      Angle.ofRisePerFoot(rise.preciseTicks / Length.ticksPerInch);

  /// Inches of run a pitch is quoted over: 6in/12in.
  static const int inchesPerFootOfRun = 12;

  @override
  Dimension get dimension => Dimension.angle;

  /// The same angle written the other way.
  Angle spelledAs(AngleSpelling spelling) => Angle(degrees, spelling: spelling);

  @override
  List<Object?> get props => [degrees, spelling];
}

/// A bare number with no unit: a count, a ratio or a factor.
///
/// A typed number is kept exactly as typed, the way a length is (UX Design
/// Doc Section 6, "Precision and storage"; owner decision of 27 October
/// 2026): [exact] is its decimal as a [Rational], and the arithmetic adds,
/// subtracts, multiplies and divides two exact numbers exactly, so
/// 3.00000000000001 − 3 is 0.00000000000001 and 0.1 + 0.2 − 0.3 is 0.
/// [value] is the nearest double, which is what every rule and the display
/// read. A ratio of two lengths is exact too, 36ft ÷ 12ft is exactly 3
/// (owner decision of 28 October 2026). A number that came through double
/// math — a trig ratio, a product that outgrew a [Rational] — has no
/// [exact].
final class Scalar extends Quantity {
  /// The number itself: the nearest double to [exact] when there is one.
  final double value;

  /// The decimals it keeps at display when it is not a plain result: six
  /// for a trig ratio (Sine 0.615661). `null` renders it as any result, or
  /// as a count when [padsDecimals] is set.
  final int? decimals;

  /// Whether this is a count of sheets or pieces, which keeps the zeros of
  /// its two decimals (12.50) and takes more of them below a tenth (0.031),
  /// where a trig ratio drops the zeros after its last digit (Sine 0.5).
  final bool padsDecimals;

  /// The number exactly, as it was typed or as exact arithmetic on typed
  /// numbers left it; `null` for a number that came through double math.
  /// Two scalars compare by [value], so an exact 0.1 equals a double 0.1.
  final Rational? exact;

  /// The number exactly when its fraction is too long for [exact]: what a
  /// step on exact numbers leaves once it outgrows a [Rational], so that the
  /// next step starts from the true number.
  final WideFraction? wideExact;

  /// A bare number, with its exact value beside it when it was typed or
  /// computed from exact numbers.
  const Scalar(
    this.value, {
    this.decimals,
    this.padsDecimals = false,
    this.exact,
    this.wideExact,
  });

  @override
  Dimension get dimension => Dimension.scalar;

  @override
  List<Object?> get props => [value, decimals, padsDecimals];
}

/// An exact fraction longer than a [Rational] holds: its numerator, with the
/// sign, and its denominator, in lowest terms.
typedef WideFraction = (BigInt, BigInt);

/// A sum of money: the cost of a quantity at a stored rate (UX Design Doc
/// Section 9, "Cost"). Kept in cents, exact as the rule computes it, and
/// written with two decimals at display (decision tree row 590). There is
/// one currency, so a sum has no unit.
final class Money extends Quantity {
  /// The sum in cents.
  final double cents;

  /// [cents] of money.
  const Money(this.cents);

  @override
  Dimension get dimension => Dimension.money;

  @override
  List<Object?> get props => [cents];
}
