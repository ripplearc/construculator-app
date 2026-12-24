import 'package:construculator/libraries/calculator_engine/entry_buffer.dart';
import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/token.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';

/// Writes the values a tape chip holds — a [Quantity] and the typed
/// [EntryBuffer] — as JSON objects for the `computation` of a
/// `calculator_tapes` row, and reads them back (Design Appendices D).
///
/// A quantity is written in its canonical unit beside the unit it was
/// spelled in, so nothing is rounded on the way to the row: a length as
/// the fraction of inches it is kept as ("6000/127" for 1200 mm, which a
/// computed length's ticks reduce to), an area in square ticks, a volume
/// in cubic feet, a weight in hundredths of a pound, an angle in degrees
/// with its spelling, a bare number with the decimals it shows. A value
/// the engine still holds exactly is written with that fraction too, and a
/// length a trig number scaled with a mark, so a restored tape goes on to
/// the same answers as one that was never saved. A length, an area or a volume a unit
/// tap wrote in another unit also names the unit it was first made in, and
/// a volume the unit it was first shown in, which its cost keeps (decision
/// tree row 624); one written without them reads as first made and first
/// shown in the unit it is spelled in. An entry is its tokens, field for
/// field. A JSON a value cannot be read from is a
/// [FormatException] that names where, so a tape written by a later build
/// or a damaged row is refused whole. So is a number the engine cannot
/// hold: a fraction whose numerator or denominator passes
/// [Rational.maxMagnitude], a magnitude that is not finite, a bare
/// number's decimals outside 0 to 20 (the most a decimal is written to),
/// and a token's power outside 1 to 3 (the unit ladder stops at cubic).
///
/// The readers at the end are shared with `TapeChipCodec`, which reads the
/// chip objects around these values.
abstract final class TapeValueCodec {
  /// The key a quantity's dimension is written under.
  static const String dimensionKey = 'dim';

  /// The key a quantity's canonical magnitude is written under; a length
  /// uses [inchesKey] instead.
  static const String valueKey = 'value';

  /// The key a length's exact inches are written under, as a fraction.
  static const String inchesKey = 'inches';

  /// The key the ticks of a computed length are written under, from before
  /// they were rounded ([Length.unroundedTicks]); a typed length has none.
  static const String unroundedTicksKey = 'ticks';

  /// The key the exact value of an area, a volume, a weight or a bare number
  /// is written under, as a fraction; a value kept as a double has none.
  static const String exactKey = 'exact';

  /// The key the exact value of a bare number is written under, as a fraction,
  /// when it is too long for a [Rational] ([Scalar.wideExact]).
  static const String wideExactKey = 'wideExact';

  /// The key that marks a length a number from double math scaled
  /// ([Length.cameThroughDoubleMath]) while it is still an exact fraction.
  static const String doubleMathKey = 'double';

  /// The key that marks a length a sum or a rule worked out
  /// ([Length.isWorkedOut]); one read without it counts as a typed length.
  static const String workedOutKey = 'worked';

  /// The key a quantity's, or a token's, unit name is written under.
  static const String unitKey = 'unit';

  /// The key an angle's spelling is saved under.
  static const String spellingKey = 'spelling';
  static const String _firstMadeInKey = 'first';
  static const String _firstShownInKey = 'shown';
  static const String _decimalsKey = 'decimals';
  static const String _padsDecimalsKey = 'pads';
  static const String _digitsKey = 'n';
  static const String _denominatorKey = 'd';
  static const String _powerKey = 'p';
  static const String _minutesKey = 'm';
  static const String _secondsKey = 's';
  static const String _typedAsKey = 't';
  static const String _startedWithPointKey = 'z';
  static const String _unitAfterSpaceKey = 'sp';
  static const String _groupsThousandsKey = 'gt';
  static const String _wordsKey = 'w';
  static const int _mostDecimals = 20;
  static const int _highestPower = 3;

  /// The JSON object of [value].
  static Map<String, Object?> quantity(Quantity value) => switch (value) {
    Length() => {
      dimensionKey: value.dimension.name,
      inchesKey: _fraction(value.inches),
      unroundedTicksKey: ?value.unroundedTicks,
      if (value.cameThroughDoubleMath && !value.isKeptToPartOfATick)
        doubleMathKey: true,
      if (value.isWorkedOut) workedOutKey: true,
      unitKey: value.unit.name,
      if (value.firstMadeIn != value.unit)
        _firstMadeInKey: value.firstMadeIn.name,
    },
    Area() => {
      dimensionKey: value.dimension.name,
      valueKey: value.squareTicks,
      exactKey: ?_fractionOf(value.exactSquareInches),
      unitKey: value.unit.name,
      if (value.firstMadeIn != value.unit)
        _firstMadeInKey: value.firstMadeIn.name,
    },
    Volume() => {
      dimensionKey: value.dimension.name,
      valueKey: value.cubicFeet,
      exactKey: ?_fractionOf(value.exactCubicFeet),
      unitKey: value.unit.name,
      if (value.firstMadeIn != value.unit)
        _firstMadeInKey: value.firstMadeIn.name,
      if (value.firstShownIn != value.unit)
        _firstShownInKey: value.firstShownIn.name,
    },
    Weight() => {
      dimensionKey: value.dimension.name,
      valueKey: value.hundredthsOfPound,
      exactKey: ?_fractionOf(value.exactHundredthsOfPound),
      unitKey: value.unit.name,
    },
    Angle() => {
      dimensionKey: value.dimension.name,
      valueKey: value.degrees,
      spellingKey: value.spelling.name,
    },
    Scalar() => {
      dimensionKey: value.dimension.name,
      valueKey: value.value,
      exactKey: ?_fractionOf(value.exact),
      wideExactKey: ?_wideFractionOf(value.wideExact),
      _decimalsKey: value.decimals,
      _padsDecimalsKey: value.padsDecimals,
    },
    Money() => {dimensionKey: value.dimension.name, valueKey: value.cents},
  };

  /// The quantity [json] holds; [where] names it in a [FormatException].
  static Quantity quantityFrom(Object? json, String where) {
    final map = object(json, where);
    return switch (map[dimensionKey]) {
      'length' => _length(map, where),
      'area' => Area(
        _real(map, where),
        unit: _unitOf(map, where, Dimension.area),
        firstMadeIn: _unitUnder(_firstMadeInKey, map, where, Dimension.area),
        exactSquareInches: _exact(
          map,
          where,
          perUnit: Area.squareTicksPerSquareInch,
        ),
      ),
      'volume' => Volume(
        _real(map, where),
        unit: _unitOf(map, where, Dimension.volume),
        firstMadeIn: _unitUnder(_firstMadeInKey, map, where, Dimension.volume),
        firstShownIn: _unitUnder(
          _firstShownInKey,
          map,
          where,
          Dimension.volume,
        ),
        exactCubicFeet: _exact(map, where),
      ),
      'weight' => Weight(
        _real(map, where),
        unit: _unitOf(map, where, Dimension.weight),
        exactHundredthsOfPound: _exact(map, where),
      ),
      'angle' => Angle(
        _real(map, where),
        spelling:
            optionalSpelling(map, where) ??
            (throw FormatException('Unreadable tape: $where.$spellingKey')),
      ),
      'scalar' => _scalar(map, where),
      'money' => Money(_real(map, where)),
      _ => throw FormatException('Unreadable tape: $where.$dimensionKey'),
    };
  }

  /// The JSON list of [entry]'s tokens.
  static List<Map<String, Object?>> entry(EntryBuffer entry) => [
    for (final token in entry.tokens)
      {
        _digitsKey: token.digits,
        _denominatorKey: token.denominator,
        unitKey: token.unit?.name,
        _powerKey: token.power,
        _minutesKey: token.minutes,
        _secondsKey: token.seconds,
        _typedAsKey: token.typedAs,
        if (token.startedWithPoint) _startedWithPointKey: true,
        if (token.unitAfterSpace) _unitAfterSpaceKey: true,
        if (token.groupsThousands) _groupsThousandsKey: true,
        _wordsKey: ?token.words,
      },
  ];

  /// The entry [json] holds; [where] names it in a [FormatException].
  static EntryBuffer entryFrom(Object? json, String where) => EntryBuffer([
    for (final (index, token) in list(json, where).indexed)
      _token(object(token, '$where[$index]'), '$where[$index]'),
  ]);

  static Token _token(Map<String, Object?> json, String where) => Token(
    digits: text(json, _digitsKey, where),
    denominator: optionalText(json, _denominatorKey, where),
    unit: optionalUnit(json, where),
    power: _power(json, where),
    minutes: optionalText(json, _minutesKey, where),
    seconds: optionalText(json, _secondsKey, where),
    typedAs: optionalText(json, _typedAsKey, where),
    startedWithPoint: optionalFlag(json, _startedWithPointKey, where),
    unitAfterSpace:
        json.containsKey(_unitAfterSpaceKey) &&
        flag(json, _unitAfterSpaceKey, where),
    groupsThousands:
        json.containsKey(_groupsThousandsKey) &&
        flag(json, _groupsThousandsKey, where),
    words: optionalText(json, _wordsKey, where),
  );

  static String _fraction(Rational exact) =>
      '${exact.numerator}/${exact.denominator}';

  static String? _fractionOf(Rational? exact) =>
      exact == null ? null : _fraction(exact);

  static Rational? _exact(
    Map<String, Object?> json,
    String where, {
    num perUnit = 1,
  }) {
    if (json[exactKey] == null) return null;
    final exact = _rational(json, exactKey, where);
    final value = _real(json, where);
    if ((exact.toDouble() * perUnit - value).abs() >
        value.abs() * _furthestFromExact) {
      throw FormatException('Unreadable tape: $where.$exactKey');
    }
    return exact;
  }

  static const double _furthestFromExact = 1e-9;

  static String? _wideFractionOf(WideFraction? exact) => switch (exact) {
    (final numerator, final denominator) => '$numerator/$denominator',
    null => null,
  };

  static WideFraction? _wideExact(Map<String, Object?> json, String where) {
    if (json[wideExactKey] == null) return null;
    final parts = text(json, wideExactKey, where).split('/');
    if (parts.map(BigInt.tryParse).toList() case [
      final numerator?,
      final denominator?,
    ] when denominator > BigInt.zero) {
      final value = _real(json, where);
      if ((numerator / denominator - value).abs() <=
          value.abs() * _furthestFromExact) {
        return (numerator, denominator);
      }
    }
    throw FormatException('Unreadable tape: $where.$wideExactKey');
  }

  static Rational _rational(
    Map<String, Object?> json,
    String key,
    String where,
  ) {
    if (text(json, key, where).split('/') case [
      final numerator,
      final denominator,
    ]) {
      final top = int.tryParse(numerator);
      final bottom = int.tryParse(denominator);
      if (top != null &&
          bottom != null &&
          bottom > 0 &&
          top >= -Rational.maxMagnitude &&
          top <= Rational.maxMagnitude &&
          bottom <= Rational.maxMagnitude) {
        return Rational(top, bottom);
      }
    }
    throw FormatException('Unreadable tape: $where.$key');
  }

  static Length _length(Map<String, Object?> json, String where) {
    final inches = _rational(json, inchesKey, where);
    final unit = _unitOf(json, where, Dimension.length);
    final isWorkedOut = optionalFlag(json, workedOutKey, where);
    final firstMadeIn = _unitUnder(
      _firstMadeInKey,
      json,
      where,
      Dimension.length,
    );
    return switch (json[unroundedTicksKey]) {
      null => Length.exact(
        inches,
        unit: unit,
        cameThroughDoubleMath: optionalFlag(json, doubleMathKey, where),
        isWorkedOut: isWorkedOut,
        firstMadeIn: firstMadeIn,
      ),
      final num ticks when ticks.abs() <= Length.maxTicks => Length.computed(
        ticks.toDouble(),
        unit: unit,
        isWorkedOut: isWorkedOut,
        firstMadeIn: firstMadeIn,
      ),
      _ => throw FormatException('Unreadable tape: $where.$unroundedTicksKey'),
    };
  }

  static double _real(Map<String, Object?> json, String where) =>
      switch (json[valueKey]) {
        final num value when value.isFinite => value.toDouble(),
        _ => throw FormatException('Unreadable tape: $where.$valueKey'),
      };

  static Scalar _scalar(Map<String, Object?> json, String where) {
    final value = _real(json, where);
    final decimals = _decimals(json, where);
    final padsDecimals = flag(json, _padsDecimalsKey, where);
    return Scalar(
      value,
      // A count saved before the decimals table carries decimals of its own.
      // Without them it equals the same count made today, so the strip does
      // not offer it again.
      decimals: padsDecimals ? null : decimals,
      padsDecimals: padsDecimals,
      exact: _exact(json, where),
      wideExact: _wideExact(json, where),
    );
  }

  static int? _decimals(Map<String, Object?> json, String where) =>
      switch (optionalInteger(json, _decimalsKey, where)) {
        null => null,
        final decimals when decimals >= 0 && decimals <= _mostDecimals =>
          decimals,
        _ => throw FormatException('Unreadable tape: $where.$_decimalsKey'),
      };

  static int _power(Map<String, Object?> json, String where) =>
      switch (optionalInteger(json, _powerKey, where)) {
        null => 1,
        final power when power >= 1 && power <= _highestPower => power,
        _ => throw FormatException('Unreadable tape: $where.$_powerKey'),
      };

  static Unit? _unitUnder(
    String key,
    Map<String, Object?> json,
    String where,
    Dimension dimension,
  ) => switch (json[key]) {
    null => null,
    final name => _unitOf({unitKey: name}, '$where.$key', dimension),
  };

  static Unit _unitOf(
    Map<String, Object?> json,
    String where,
    Dimension dimension,
  ) {
    final read = unit(json, where);
    final isSquaredOrCubedLength =
        (dimension == Dimension.area || dimension == Dimension.volume) &&
        read.dimension == Dimension.length &&
        read != Unit.footInch;
    if (read.dimension == dimension || isSquaredOrCubedLength) return read;
    throw FormatException('Unreadable tape: $where.$unitKey');
  }

  /// The unit named under [unitKey], which must be there.
  static Unit unit(Map<String, Object?> json, String where) =>
      optionalUnit(json, where) ??
      (throw FormatException('Unreadable tape: $where.$unitKey'));

  /// The unit named under [unitKey], or `null` when there is none.
  static Unit? optionalUnit(Map<String, Object?> json, String where) =>
      switch (json[unitKey]) {
        null => null,
        final name =>
          Unit.values.asNameMap()[name] ??
              (throw FormatException('Unreadable tape: $where.$unitKey')),
      };

  /// The spelling named under [spellingKey], or `null` when there is none.
  static AngleSpelling? optionalSpelling(
    Map<String, Object?> json,
    String where,
  ) => switch (json[spellingKey]) {
    null => null,
    final name =>
      AngleSpelling.values.asNameMap()[name] ??
          (throw FormatException('Unreadable tape: $where.$spellingKey')),
  };

  /// The boolean under [key], which must be there.
  static bool flag(Map<String, Object?> json, String key, String where) =>
      switch (json[key]) {
        final bool flag => flag,
        _ => throw FormatException('Unreadable tape: $where.$key'),
      };

  /// The boolean under [key], or false when there is none, as in a tape
  /// saved before the key was.
  static bool optionalFlag(
    Map<String, Object?> json,
    String key,
    String where,
  ) => json[key] != null && flag(json, key, where);

  /// The string under [key], which must be there.
  static String text(Map<String, Object?> json, String key, String where) =>
      optionalText(json, key, where) ??
      (throw FormatException('Unreadable tape: $where.$key'));

  /// The string under [key], or `null` when there is none.
  static String? optionalText(
    Map<String, Object?> json,
    String key,
    String where,
  ) => switch (json[key]) {
    null => null,
    final String text => text,
    _ => throw FormatException('Unreadable tape: $where.$key'),
  };

  /// The whole number under [key], or `null` when there is none.
  static int? optionalInteger(
    Map<String, Object?> json,
    String key,
    String where,
  ) => switch (json[key]) {
    null => null,
    final int value => value,
    _ => throw FormatException('Unreadable tape: $where.$key'),
  };

  /// [json] as the object it must be.
  static Map<String, Object?> object(Object? json, String where) =>
      switch (json) {
        final Map<String, Object?> object => object,
        _ => throw FormatException('Unreadable tape: $where'),
      };

  /// [json] as the list it must be.
  static List<Object?> list(Object? json, String where) => switch (json) {
    final List<Object?> list => list,
    _ => throw FormatException('Unreadable tape: $where'),
  };
}
