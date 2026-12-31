import 'dart:math';

import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:equatable/equatable.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// Why a field of the size editor spells no size.
enum SizeEntryRefusal {
  /// Nothing typed, or a size of exactly zero ("Size must be more than
  /// zero."; UX Design Doc term 2.16).
  zero,

  /// A size above zero that shows as zero ("0.0001in rounds to 0in. Type a
  /// bigger size.").
  roundsToZero,

  /// A number with no unit ("48 has no unit yet. Press a unit key."). A
  /// number after feet is not one: Add closes it as inches (rule 4.5).
  noUnit,

  /// A value the calculator would not take as finished either: a fraction
  /// with no number under its line, or one above 19,999,999.99 there, a
  /// number after metres with no unit.
  unfinished,

  /// A fraction after a unit with no unit key of its own (4ft 1/2), which
  /// Add, the = key, does not close ("Finish the fraction. Press a unit
  /// key: 1 [/] 2 [Inch] → 1/2in."; Section 6).
  unitlessFraction,

  /// The unit the value already holds, pressed again ("Length has Feet
  /// twice. Press ⌫ to remove the second Feet. Then press Inch for 4ft
  /// 4in."; term 2.16).
  unitUsedTwice,

  /// A unit of the other system after the first ("Use feet and inches, or
  /// m and cm.").
  otherSystem,

  /// A larger unit after a smaller one of its system ("Type feet first,
  /// then inches.").
  largerUnitAfterSmaller,

  /// A number above 19,999,999.99 ("Over 19,999,999.99. Type a smaller
  /// size.").
  tooLarge,
}

/// What a field of the size editor spells.
sealed class SizeEntry extends Equatable {
  const SizeEntry();
}

/// The field spells a size.
final class SizeEntryLength extends SizeEntry {
  /// The length, exact as typed.
  final Length length;

  /// The length in the units it was typed in ("4ft"), or as the sheet table
  /// writes it ("48.5in" for 48-1/2in) when it was typed in the table's own
  /// unit alone.
  final String typed;

  /// The size [length], which the field spells as [typed].
  const SizeEntryLength(this.length, {required this.typed});

  @override
  List<Object?> get props => [length, typed];
}

/// The field spells no size.
final class SizeEntryRefused extends SizeEntry {
  /// Why.
  final SizeEntryRefusal reason;

  /// The unit whose key was refused, for [SizeEntryRefusal.unitUsedTwice]
  /// and [SizeEntryRefusal.largerUnitAfterSmaller].
  final Unit? unit;

  /// The face of [unit]'s key, as the field holds it ("Feet").
  final String unitFace;

  /// The smaller unit typed before [unit], for
  /// [SizeEntryRefusal.largerUnitAfterSmaller].
  final Unit? after;

  /// What the field spells, as the calculator writes it: the number of
  /// [SizeEntryRefusal.noUnit] ("48") and the size of
  /// [SizeEntryRefusal.roundsToZero] ("0.0001in").
  final String typed;

  /// How a size of [SizeEntryRefusal.roundsToZero] shows ("0in").
  final String shownAs;

  /// How many times the field holds [unitFace], for
  /// [SizeEntryRefusal.unitUsedTwice] (1 [M] [M] [M] holds it 3 times).
  final int timesPressed;

  /// The face of the key that finishes the number typed between the two
  /// presses of [unitFace] ("Inch" after 4 [Feet] 4 [Feet]), for
  /// [SizeEntryRefusal.unitUsedTwice]; empty when no number sits between
  /// them or no smaller unit follows [unit].
  final String nextFace;

  /// What the value reads once [nextFace] is pressed in place of the
  /// second [unitFace] ("4ft 4in"); empty with [nextFace].
  final String finishedAs;

  const SizeEntryRefused(
    this.reason, {
    this.unit,
    this.unitFace = '',
    this.after,
    this.typed = '',
    this.shownAs = '',
    this.timesPressed = 0,
    this.nextFace = '',
    this.finishedAs = '',
  });

  @override
  List<Object?> get props => [
    reason,
    unit,
    unitFace,
    after,
    typed,
    shownAs,
    timesPressed,
    nextFace,
    finishedAs,
  ];
}

/// Reads a field of the value editor back as a length (UX Design Doc term
/// 2.18) by the calculator's own entry rules. The editor's keys type their
/// faces into the field, so 4 [Feet] 6 [Inch] reads "4Feet6Inch"; the
/// faces are pressed again, in order, on the engine's [EntryBuffer], and
/// Add is the equals key. So a field takes what the tape takes — 4ft 6,
/// which Add closes as 4ft 6in (rule 4.5), a fraction after whole inches
/// (48in 1/2 is 48-1/2in), 1ft 1/16in exact (Section 6) — and refuses
/// what the tape refuses, a second Feet or centimetres after feet (Section
/// 5.2). A number with no unit is refused too, since nothing says whether
/// 8 is inches or feet (term 2.16), and each refusal says which mistake it
/// is, so that the field can say what to type next. A unit key on a
/// finished value converts it, as on the tape (rule 4.3: 4 [Feet] [Inch] is
/// 48in), and the size stored is the exact value the conversion kept, never
/// its rounded spelling, while no key follows it (4 [Feet] [Yards] is 48in,
/// not 1.33yd; rule 4.14). A space in the field ends a key, so "1 M M" is [M] pressed twice
/// while "1MM" is one millimetre. Unit letters that run on past one face are
/// read as the shortest faces, so "1MMM", which could be 1 [MM] [M], is [M]
/// pressed 3 times and refused, never stored as a size the user may not
/// have typed. A digit that takes the number above 19,999,999.99 makes the
/// size Too large, and a sixteenth digit changes nothing, as on the tape
/// (Section 5.1). Zeros in front of a number are no digits of it: sixteen
/// keys that spell 0000000000000012 are 12. A digit that takes the bottom
/// number of a fraction above the limit leaves the size unfinished and not
/// Too large, since such a size is a small one.
class SizeEntryParser {
  /// Creates a parser.
  const SizeEntryParser();

  static final Map<String, Unit> _unitsByKeyFace = {
    UnitType.yards.label: Unit.yard,
    UnitType.feet.label: Unit.foot,
    UnitType.inch.label: Unit.inch,
    UnitType.meter.label: Unit.metre,
    UnitType.centimeter.label: Unit.centimetre,
    UnitType.millimeter.label: Unit.millimetre,
  };

  static const String _fractionKeyFace = '/';

  static const String _zero = '0';

  static const List<List<Unit>> _largestFirst = [
    [Unit.yard, Unit.foot, Unit.inch],
    [Unit.metre, Unit.centimetre, Unit.millimetre],
  ];

  static final List<String> _facesShortestFirst = _unitsByKeyFace.keys.toList()
    ..sort((a, b) => a.length.compareTo(b.length));

  static final RegExp _keyFace = RegExp(
    [
      for (final face in _facesShortestFirst)
        '(?<![A-Za-z])${RegExp.escape(face)}(?![A-Za-z])',
      ..._facesShortestFirst.map(RegExp.escape),
      r'\d',
      r'\.',
      RegExp.escape(_fractionKeyFace),
    ].join('|'),
  );

  /// The key faces that spell [length] in a field under [system], which
  /// the editor of a stored size starts on, opened from a table row's
  /// pencil or from the pill of a count: 48in is "48 Inch" and 1200mm is "1200 MM", in the typing form of term 2.16
  /// (decision tree row 633), the number as the table writes it
  /// ([QuantityFormatter.formatStoredLength]), so that [read] takes the
  /// field back as what the row shows. A side the table writes as zero
  /// (under 0.005in, or under 0.5mm under Metric) is spelled as the
  /// smallest step the table writes, 0.01in or 1mm, since [read] refuses
  /// a size of zero. A side larger than [largestNumber] in the units of
  /// [system] is spelled as it is, and [read] refuses it as too large.
  String facesOf(Length length, MeasurementSystem system) {
    final (suffix, face, smallestStep) = switch (system) {
      MeasurementSystem.imperial => (
        Unit.inch.suffix,
        UnitType.inch.label,
        (1 / pow(10, QuantityFormatter.storedInchDecimals)).toString(),
      ),
      MeasurementSystem.metric => (
        Unit.millimetre.suffix,
        UnitType.millimeter.label,
        '1',
      ),
    };
    final writer = QuantityFormatter(
      preferences: CalculatorPreferences(system: system),
    );
    final shown = writer.formatStoredLength(length);
    final isShownAsZero =
        length.inches.toDouble() != 0 &&
        shown == writer.formatStoredLength(Length(0, unit: length.unit));
    return isShownAsZero
        ? '$smallestStep $face'
        : shown.replaceFirst(suffix, ' $face');
  }

  /// The length [text] spells under [system], or `null` when [read]
  /// refuses it.
  Length? lengthOf(String text, MeasurementSystem system) =>
      switch (read(text, system)) {
        SizeEntryLength(:final length) => length,
        SizeEntryRefused() => null,
      };

  /// What [text] spells under [system]: the length, or why it is none.
  SizeEntry read(String text, MeasurementSystem system) {
    final faces = [
      for (final key in text.split(' '))
        ..._keyFace.allMatches(key).map((match) => match[0]).nonNulls,
    ];
    if (faces.join() != text.replaceAll(' ', '')) {
      return const SizeEntryRefused(SizeEntryRefusal.unfinished);
    }
    var buffer = const EntryBuffer();
    ({Quantity value, EntryBuffer spelled})? converted;
    for (final (index, face) in faces.indexed) {
      if (_isALeadingZero(buffer, faces, index)) continue;
      final unit = _unitsByKeyFace[face];
      final outcome = switch (face) {
        _fractionKeyFace => buffer.typeFraction(),
        _ when unit != null => buffer.closeWith(unit, holdsLengthOnly: true),
        _ => buffer.typeDigit(face),
      };
      if (outcome
          case EntryChanged(buffer: final next) ||
              EntryCarried(buffer: final next)) {
        buffer = next;
        continue;
      }
      if (outcome case EntryRefused(reason: EntryRefusal.tooLarge)) {
        return SizeEntryRefused(
          buffer.tokens.last.denominator == null
              ? SizeEntryRefusal.tooLarge
              : SizeEntryRefusal.unfinished,
        );
      }
      if (outcome case EntryRefused(reason: EntryRefusal.tooManyDigits)) {
        continue;
      }
      final conversion = unit == null
          ? null
          : _convertedAsTheTapeWould(buffer, unit, converted);
      if (conversion == null) {
        return unit == null
            ? const SizeEntryRefused(SizeEntryRefusal.unfinished)
            : _refusedUnit(
                buffer,
                unit,
                face,
                faces.where((each) => each == face),
              );
      }
      converted = conversion;
      buffer = conversion.spelled;
    }
    if (buffer.isEmpty) return const SizeEntryRefused(SizeEntryRefusal.zero);
    final finished = buffer.withFractionClosedAsInches;
    if (finished.tokens case [final number] when finished.isOpen) {
      if (number.denominator == '') {
        return const SizeEntryRefused(SizeEntryRefusal.unfinished);
      }
      return number.value == 0
          ? const SizeEntryRefused(SizeEntryRefusal.zero)
          : SizeEntryRefused(SizeEntryRefusal.noUnit, typed: finished.text);
    }
    if (finished.endsWithUnitlessFraction) {
      return const SizeEntryRefused(SizeEntryRefusal.unitlessFraction);
    }
    final closed = _closedAsEqualsWould(finished);
    if (closed == null || !closed.isComplete) {
      return const SizeEntryRefused(SizeEntryRefusal.unfinished);
    }
    final length = _valueOf(closed, converted);
    if (length is! Length) {
      return const SizeEntryRefused(SizeEntryRefusal.unfinished);
    }
    final writer = QuantityFormatter(
      preferences: CalculatorPreferences(system: system),
    );
    if (closed.tokens.any((token) => token.value > Quantity.largestShown) ||
        _storedNumberOf(length, system) > Quantity.largestShown) {
      return const SizeEntryRefused(SizeEntryRefusal.tooLarge);
    }
    final shownAsZero = writer.formatStoredLength(Length(0, unit: length.unit));
    if (writer.formatStoredLength(length) == shownAsZero) {
      return length.inches.toDouble() == 0
          ? const SizeEntryRefused(SizeEntryRefusal.zero)
          : SizeEntryRefused(
              SizeEntryRefusal.roundsToZero,
              typed: closed.text,
              shownAs: shownAsZero,
            );
    }
    final tableUnit = switch (system) {
      MeasurementSystem.imperial => Unit.inch,
      MeasurementSystem.metric => Unit.millimetre,
    };
    return SizeEntryLength(
      length,
      typed: closed.tokens.every((token) => token.unit == tableUnit)
          ? writer.formatStoredLength(length)
          : closed.text,
    );
  }

  bool _isALeadingZero(EntryBuffer buffer, List<String> faces, int index) =>
      faces[index] == _zero &&
      index + 1 < faces.length &&
      int.tryParse(faces[index + 1]) != null &&
      switch (buffer.tokens.lastOrNull) {
        null || Token(unit: _?) => true,
        Token() => false,
      };

  ({Quantity value, EntryBuffer spelled})? _convertedAsTheTapeWould(
    EntryBuffer buffer,
    Unit unit,
    ({Quantity value, EntryBuffer spelled})? before,
  ) {
    final value = _valueOf(buffer, before);
    if (value == null) return null;
    return switch (const UnitLadder().press(
      tokens: buffer.tokens,
      value: value,
      key: unit,
      holdsLengthOnly: true,
    )) {
      UnitKeyConverted(:final value, :final tokens) => (
        value: value,
        spelled: EntryBuffer(tokens),
      ),
      UnitKeyRaised() || UnitKeyRefused() => null,
    };
  }

  Quantity? _valueOf(
    EntryBuffer buffer,
    ({Quantity value, EntryBuffer spelled})? converted,
  ) => converted != null && converted.spelled == buffer
      ? converted.value
      : const QuantityParser().parse(buffer.tokens);

  SizeEntryRefused _refusedUnit(
    EntryBuffer buffer,
    Unit unit,
    String face,
    Iterable<String> presses,
  ) {
    final before = buffer.tokens.map((token) => token.unit).nonNulls.lastOrNull;
    if (before == null) {
      return const SizeEntryRefused(SizeEntryRefusal.unfinished);
    }
    final system = _largestFirst.firstWhere(
      (units) => units.contains(before),
      orElse: () => const [],
    );
    if (before == unit) {
      final finished = presses.length == 2
          ? _finishedWithTheUnitAfter(unit, system, buffer)
          : null;
      return SizeEntryRefused(
        SizeEntryRefusal.unitUsedTwice,
        unit: unit,
        unitFace: face,
        timesPressed: presses.length,
        nextFace: finished?.face ?? '',
        finishedAs: finished?.text ?? '',
      );
    }
    if (!system.contains(unit)) {
      return const SizeEntryRefused(SizeEntryRefusal.otherSystem);
    }
    if (system.indexOf(unit) < system.indexOf(before)) {
      return SizeEntryRefused(
        SizeEntryRefusal.largerUnitAfterSmaller,
        unit: unit,
        unitFace: face,
        after: before,
      );
    }
    return const SizeEntryRefused(SizeEntryRefusal.unfinished);
  }

  ({String face, String text})? _finishedWithTheUnitAfter(
    Unit unit,
    List<Unit> system,
    EntryBuffer buffer,
  ) {
    final smaller = system.indexOf(unit) + 1;
    if (smaller == system.length) return null;
    return switch (buffer.closeWith(system[smaller], holdsLengthOnly: true)) {
      EntryChanged(buffer: final closed) ||
      EntryCarried(buffer: final closed) => (
        face: _unitsByKeyFace.entries
            .firstWhere((entry) => entry.value == system[smaller])
            .key,
        text: closed.text,
      ),
      EntrySplit() || EntryRefused() => null,
    };
  }

  EntryBuffer? _closedAsEqualsWould(EntryBuffer finished) {
    if (!finished.isOpen) return finished;
    if (finished.tokens case [..., Token(unit: Unit.foot), _]) {
      return switch (finished.closeWith(Unit.inch, holdsLengthOnly: true)) {
        EntryChanged(buffer: final closed) ||
        EntryCarried(buffer: final closed) => closed,
        EntrySplit() || EntryRefused() => null,
      };
    }
    return null;
  }

  double _storedNumberOf(Length length, MeasurementSystem system) =>
      switch (system) {
        MeasurementSystem.imperial => length.inches.toDouble().abs(),
        MeasurementSystem.metric =>
          (length.inches.toDouble() * QuantityFormatter.millimetresPerInch)
              .abs(),
      };
}
