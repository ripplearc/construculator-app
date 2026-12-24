import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/token.dart';
import 'package:construculator/libraries/calculator_engine/models/typed_decimals.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:equatable/equatable.dart';

/// Why a key could not go into the number being typed. The app turns each
/// into the toast of UX Design Doc Section 5.1 or 5.2. Two of them answer
/// where the prototype swallowed the key: [decimalInDenominator] and the
/// unit key's [finishTheFraction].
enum EntryRefusal {
  /// [/] with no open number in front of it ("Type the top number first";
  /// Section 5.1). A second [/] on a finished fraction is
  /// [fractionNeedsUnit].
  fractionNeedsNumerator,

  /// [/] while the fraction still waits for its denominator ("Finish the
  /// fraction").
  fractionAlreadyOpen,

  /// A second [/] once the top and bottom numbers are typed (7 [/] 16 [/]):
  /// the fraction wants its unit key ("Finish the fraction. Press a unit
  /// key"; owner decision of 3 October 2026).
  fractionNeedsUnit,

  /// [/] on a number with a decimal point ("A decimal can't take a
  /// fraction").
  decimalCannotTakeFraction,

  /// A decimal point typed into a denominator.
  decimalInDenominator,

  /// A 0 typed as the first digit under the line (7 [/] 0): a fraction
  /// cannot have 0 underneath ("A fraction can't have 0 underneath"; owner
  /// decision of 3 October 2026). 10, 16, 20 and 100 are fine, inside and
  /// outside a bracket alike.
  zeroDenominator,

  /// A second decimal point, or the D:M:S key, on a number that cannot be an
  /// angle: under a key that takes a length, a grade or a ratio (Width,
  /// Slope, Arcsine), or on a number that continues a compound ("A second
  /// decimal point makes an angle"; Section 5.4). Only a bare number, a
  /// number under Pitch or one under a forward trig key reads as
  /// degrees:minutes:seconds.
  secondDecimalPoint,

  /// A unit key on an angle typed as degrees, minutes and seconds (38°30'
  /// then [Feet]): the value carries its unit in its own notation and has
  /// no length ("That value is already an angle"; Section 5.4).
  alreadyAnAngle,

  /// A third digit typed into the minutes of an angle (38 [D:M:S] 30 then
  /// 7): a bearing's minutes have two digits ("Minutes have two digits" /
  /// "Press . to type the seconds, or = to finish the angle."; rule 4.10,
  /// decision tree row 173).
  minutesHaveTwoDigits,

  /// The point, or the D:M:S key, that would close three decimals under 60
  /// as minutes ([Pitch] 30.059 then .): the key just refused is the one
  /// that would open the seconds, so the Alert names ⌫ instead ("Press ⌫
  /// to remove a digit"; rule 4.12, the body names the key to press next).
  /// A leading 0 counts as a minute digit (rule 4.10), so three or more
  /// decimals that start with 0 are this refusal whatever they read
  /// ([Pitch] 30.060 then . is 06 and a third digit); three decimals of 60
  /// or more that start with another digit are [partOfSixtyOrMore].
  minutesHaveAThirdDigit,

  /// A third digit typed into the seconds (30.5.12 then 3; "Seconds have
  /// two digits" / "Press = or an operator to finish the angle."; rule
  /// 4.10, decision tree row 174).
  secondsHaveTwoDigits,

  /// A digit, or the point that closes the minutes, that would make the
  /// minutes or the seconds 60 or more (38 [D:M:S] 7 then 5; 38.75 then a
  /// second point): the part is refused at the key that would make it, so
  /// 38°75' never reaches the tape and nothing carries ("Minutes must be
  /// under 60" / "Press ⌫ and type the minutes again."; rule 4.10, decision
  /// tree rows 172, 177 and 370, product manager 15 November 2026).
  partOfSixtyOrMore,

  /// A point, or the D:M:S key, once the seconds are open (30.5.12 then
  /// .): an angle has three parts ("An angle has three parts" / "Press =
  /// or an operator to finish the angle."; rule 4.10, decision tree row
  /// 176).
  angleHasThreeParts,

  /// A unit key while [/] still waits for its denominator ("Finish the
  /// fraction").
  finishTheFraction,

  /// A unit that cannot continue the compound while a tapped chip is being
  /// re-edited: a metric unit after feet, inches after ft² ("Can't append
  /// centimeters here").
  cannotAppendUnit,

  /// A weight unit on the number first typed under a key that takes lengths
  /// (Width 8 [Lbs]: "Width needs a length"; Section 5.2).
  needsLength,

  /// A weight unit on a number typed after a finished length under a key
  /// that takes lengths (Width 18ft 8 [Lbs]): the 8 stays typed and wants a
  /// length unit ("Width takes lengths and not pounds. Press a length unit
  /// for the 8, or backspace to remove it."; Section 5.2; owner decision of
  /// 3 October 2026). The two toasts of that row are two refusals.
  tailNeedsLength,

  /// A unit key with no open number to close; a finished value is the
  /// ladder's, an empty buffer is "Type a number first".
  nothingOpen,

  /// Backspace with nothing typed; the tape decides what to unwind.
  nothingToDelete,

  /// A unit key that cannot close the part of a compound still being typed:
  /// 10 [Feet] 8 then [Feet], [Yards] or any key but [Inch] and =, and a
  /// part typed after yards, metres or centimetres the same way. "8 has no
  /// unit yet" / "Press Inch or = for 10ft 8in. Or press ⌫, then + or ×."
  /// (Section 6; team decision of 3 November 2026, decision tree row 101;
  /// the words the product manager decided on 14 November 2026, the numbers
  /// following what the user typed). The part belongs to the compound, so
  /// it never starts a value of its own.
  compoundPartNeedsItsUnit,

  /// A digit that would push the number being typed above
  /// [Quantity.largestShown], the bottom number of a fraction included
  /// ("Too large": "A number cannot be above 19,999,999.99. Press ⌫ to
  /// change a number, or C to start again."). The tape answers the same
  /// way to a unit key that would carry a finished value or a result above
  /// the limit in the new unit (Section 5.1; CA-1365), and the value stays
  /// in the unit it had.
  tooLarge,

  /// A sixteenth digit typed into one number ([EntryBuffer.maxDigits];
  /// Section 5.1, "A number can have up to 15 digits."; owner decision of 28
  /// October 2026). The digit is refused and the number stays as typed; the
  /// message and its look are the caller's. The bottom number of a fraction
  /// never gets this far: it is [tooLarge] at eight digits.
  tooManyDigits,
}

/// What a key did to the buffer.
sealed class EntryOutcome extends Equatable {
  const EntryOutcome();
}

/// The buffer took the key.
final class EntryChanged extends EntryOutcome {
  /// The buffer after the key.
  final EntryBuffer buffer;

  const EntryChanged(this.buffer);

  @override
  List<Object?> get props => [buffer];
}

/// A unit that could not continue the compound closed a new value instead:
/// 2511ft³ then 45 [Inch] is a finished volume and a new 45in (rule 4.5).
/// Only a value that can take no part splits this way; a part typed after
/// whole feet or metres belongs to the compound and its wrong unit is
/// refused ([EntryRefusal.compoundPartNeedsItsUnit]).
final class EntrySplit extends EntryOutcome {
  /// The value that was already typed, now finished.
  final EntryBuffer finished;

  /// The new value the unit closed.
  final EntryBuffer started;

  const EntrySplit({required this.finished, required this.started});

  @override
  List<Object?> get props => [finished, started];
}

/// A unit key closed a part as large as the unit above it and carried it
/// up (UX Design Doc Section 6; owner decision of 3 October 2026): 18ft
/// then 13 [Inch] is 19ft 1in, 1m then 100 [cm] is 2m 0cm. The tape tells
/// the user, naming the spelling before and after the key.
final class EntryCarried extends EntryOutcome {
  /// The buffer after the key, with the carry done.
  final EntryBuffer buffer;

  const EntryCarried(this.buffer);

  @override
  List<Object?> get props => [buffer];
}

/// The key was refused and the buffer is untouched.
final class EntryRefused extends EntryOutcome {
  /// Why.
  final EntryRefusal reason;

  const EntryRefused(this.reason);

  @override
  List<Object?> get props => [reason];
}

/// The number being typed into the active chip, token by token (UX Design
/// Doc rule 4.1: function key, digits, unit; Section 4.3 and Section 6 for
/// compounds and fractions).
///
/// Every key returns a new buffer or a refusal; nothing is mutated, so the
/// tape can keep the buffer a tapped chip had before an edit. What the
/// buffer holds is spelling, not value: [QuantityParser] reads a finished
/// buffer as a quantity.
///
/// An angle is typed as degrees, minutes and seconds the way both reference
/// calculators type it, with no degree key (rule 4.10; Section 3.5): a
/// second decimal point, or the D:M:S key, re-reads the number as its
/// segments (23.16.45 is 23°16'45", 38 [D:M:S] 30 [D:M:S] 45 the same), one
/// segment closes when the next opens, and a segment is what a bearing can
/// hold: two digits, under 60. The digit that would make the minutes or
/// the seconds 60 or more is refused, as is a third digit and a point
/// after the seconds (rule 4.10; decision tree rows 172 to 177 and 370),
/// so 38°75' never reaches the tape and nothing ever carries into the
/// segment above. An angle is always written with its three fields
/// (Section 6, "Rounding at display"): 38 [D:M:S] 30 reads 38°30'00" with
/// the seconds still to come. The seal is the padding: a field that has
/// closed is written to two digits the way a bearing is, 45°02'00", and
/// one still being typed shows exactly what was typed, 38°5'00" and
/// 38°05'9", because a padded 38°05' would supply a zero the next digit
/// takes away again. The minutes close when the seconds open; the seconds
/// close when a key leaves the chip ([sealed]), as rule 4.10 has it: any
/// operator, =, a closing bracket or a function key closes the open field,
/// so 38°5' becomes 38°05'00" on the tape and on the chip at once.
class EntryBuffer extends Equatable {
  /// The tokens typed so far; the last one may still be open.
  final List<Token> tokens;

  const EntryBuffer([this.tokens = const []]);

  /// The most digits one typed number can have (Section 5.1; owner decision
  /// of 28 October 2026): every typed digit counts, the zeros that lead a
  /// number (0.5, 007) and the zeros after the point included, so that the
  /// number always fits a [Rational] and a difference typed in its last
  /// digit is never rounded away (Section 6). Only the 0 the tape writes in
  /// front of a leading point (.5 reads 0.5) was never typed and is not
  /// counted ([Token.startedWithPoint]).
  static const int maxDigits = 15;

  /// Whether nothing has been typed.
  bool get isEmpty => tokens.isEmpty;

  /// How many decimals the entry asks a result to keep (number display
  /// rules of 17 December 2026, part N3): 3 for 0.074 and 1 for 1.50. Only
  /// one plain decimal number counts; a fraction, a feet-inch entry and an
  /// angle in degrees, minutes and seconds give 0.
  int get typedDecimals => switch (tokens) {
    [final number]
        when number.denominator == null && !number.isDegreesMinutesSeconds =>
      TypedDecimals.countOf(number.digits),
    _ => 0,
  };

  /// Whether the buffer holds one angle typed as degrees, minutes and
  /// seconds, which reads as an angle whatever key it sits under and takes
  /// no unit key.
  bool get isDegreesMinutesSeconds =>
      tokens.length == 1 && tokens.first.isDegreesMinutesSeconds;

  /// Whether every token has its digits, its unit and a finite value, so
  /// the buffer can be read as a value; a fraction over zero (7/0in) is
  /// closed but never complete.
  bool get isComplete =>
      tokens.isNotEmpty &&
      tokens.every((token) => token.isComplete && token.value.isFinite);

  /// Whether the last token still waits for a unit.
  bool get isOpen => tokens.isNotEmpty && tokens.last.unit == null;

  /// Whether the last token is a finished fraction with no unit (1/2), which
  /// cannot be left: [+], [=] and [( )] answer "Finish the fraction. Press a
  /// unit key" (Section 6; owner decision of 4 October 2026).
  bool get endsWithUnitlessFraction =>
      tokens.isNotEmpty && _isUnitlessFraction(tokens.last);

  /// Whether the last token is a finished fraction typed right after whole
  /// inches (5ft 7in 1/2), which closes as inches by itself, the way the
  /// Construction Master Pro types it (Section 6; owner decision of 4
  /// October 2026). The exception is narrow: the token before it is in
  /// inches, whole, with no fraction and not raised; after feet, after a
  /// decimal inch or on its own the fraction still wants its unit key.
  bool get endsWithFractionAfterWholeInches =>
      tokens.length > 1 &&
      _isUnitlessFraction(tokens.last) &&
      _isWholeInches(tokens[tokens.length - 2]);

  /// Whether the buffer reads as [other] does, number for number, whichever
  /// way a ton is written: a 1 ton whose unit is deleted and pressed again
  /// reads 1ton and is still the same reading ([Token.unitAfterSpace]).
  bool readsAs(EntryBuffer other) => _asTyped == other._asTyped;

  EntryBuffer get _asTyped => EntryBuffer([
    for (final token in tokens) token.copyWith(unit: () => token.unit),
  ]);

  /// The buffer with a fraction typed right after whole inches closed as
  /// inches, the way every key that leaves the chip closes it (Section 6;
  /// [endsWithFractionAfterWholeInches]): 6in 1/2 becomes 6-1/2in. Any
  /// other buffer comes back as it is, a fraction after feet included.
  EntryBuffer get withFractionClosedAsInches {
    if (!endsWithFractionAfterWholeInches) return this;
    return switch (closeWith(Unit.inch)) {
      EntryChanged(:final buffer) => buffer,
      EntryOutcome() => this,
    };
  }

  /// Whether the number being typed is the inch part of a ft-in compound
  /// still waiting for its key: whole or decimal feet, then a plain number
  /// (12ft 5). = closes it as inches (Section 6; decision tree row 79).
  bool get endsWithOpenInchPart {
    if (tokens.length < 2) return false;
    final last = tokens.last;
    final previous = tokens[tokens.length - 2];
    return last.unit == null &&
        last.denominator == null &&
        !last.isDegreesMinutesSeconds &&
        previous.unit == Unit.foot &&
        previous.power == 1;
  }

  /// The unit key the part being typed waits for, when the number is the
  /// open part of a compound: Inch after whole or decimal feet (12ft 5),
  /// Feet after yards, cm after metres, mm after centimetres (Section 6; a
  /// part belongs to the compound, [EntryRefusal.compoundPartNeedsItsUnit]).
  /// `null` while nothing waits: a bare number, a part with its unit, a
  /// fraction, an angle.
  Unit? get openPartUnit {
    if (tokens.length < 2) return null;
    final last = tokens.last;
    final previous = tokens[tokens.length - 2];
    final above = previous.unit;
    if (above == null ||
        last.unit != null ||
        last.denominator != null ||
        last.isDegreesMinutesSeconds ||
        !_takesACompoundPart(previous)) {
      return null;
    }
    for (final unit in Unit.lengthUnits) {
      if (unit.isMetric == above.isMetric &&
          unit.compoundRank == above.compoundRank - 1) {
        return unit;
      }
    }
    return null;
  }

  /// Whether the open inch part fits under a foot, so that = closes it as
  /// inches without a carry (12ft 5, decision tree row 79) — false for 12ft
  /// 55, which only the Inch key closes, carrying it to 16ft 7in (row 77).
  /// The typed number decides, after whole or decimal feet alike (12.5ft 55
  /// waits for Inch too), as the prototype's check of the part under 12.
  bool get openInchPartFitsAFoot =>
      endsWithOpenInchPart && tokens.last.value < 12;

  /// Whether the last token is a fraction closed as inches by the Inch key
  /// (3/4in, 7-1/2in): nothing can follow it inside the value, so the next
  /// digit starts a chip of its own (rule 4.5; decision tree row 84). A
  /// fraction the tape closed by itself after whole inches keeps taking
  /// denominator digits ([Token.typedAs]).
  bool get endsWithClosedInchFraction =>
      tokens.isNotEmpty &&
      tokens.last.unit == Unit.inch &&
      tokens.last.typedAs == null &&
      (tokens.last.denominator?.isNotEmpty ?? false);

  /// Feet that a conversion wrote with zero inches (15ft 0in for 5yd)
  /// without those inches, so that the next number typed takes their place:
  /// 5 [Yards] [Feet] 2 [Inch] is 15ft 2in. Any other buffer comes back as
  /// it is.
  EntryBuffer get withoutZeroInches => switch (tokens) {
    [final feet, Token(digits: '0', unit: Unit.inch, denominator: null)]
        when feet.unit == Unit.foot =>
      EntryBuffer(List.unmodifiable([feet])),
    _ => this,
  };

  static bool _isUnitlessFraction(Token token) =>
      token.unit == null && (token.denominator?.isNotEmpty ?? false);

  static bool _isWholeInches(Token token) =>
      token.unit == Unit.inch &&
      token.power == 1 &&
      token.denominator == null &&
      !token.digits.contains('.');

  /// Whether a conversion wrote words in place of a number too small to show
  /// ([Token.words]).
  bool get holdsWords => tokens.isNotEmpty && tokens.last.words != null;

  /// The buffer exactly as the tape echoes it: "18ft 8", "7/16in", "2in³".
  /// A fraction closed in inches right after whole inches is written the
  /// way the trade writes it, 5ft 7-1/2in (Section 6), a zero whole part
  /// included, as the strip writes it: 0ft 0-7/16in accepted from the strip
  /// reads 0ft 0-7/16in on the tape (walkthrough 21.2, step 18). A ton
  /// made by a conversion keeps the space the strip writes (2.5 ton), where
  /// a typed ton reads 78ton ([Token.unitAfterSpace]), and a converted
  /// number of 1,000 or more its separator ([Token.groupsThousands]). A value
  /// too small to show is its words alone, "Under 1/16in" and never
  /// 0ft Under 1/16in ([holdsWords]). The text is for reading only; a value
  /// comes from the [tokens].
  String get text {
    if (holdsWords) return _spelled(tokens.last);
    final text = StringBuffer();
    for (final (index, token) in tokens.indexed) {
      final isWholeOfMixed =
          index + 1 < tokens.length && _isMixedNumber(token, tokens[index + 1]);
      if (text.isNotEmpty) {
        text.write(_isMixedNumber(tokens[index - 1], token) ? '-' : ' ');
      }
      text.write(isWholeOfMixed ? token.writtenDigits : _spelled(token));
    }
    return text.toString();
  }

  String _spelled(Token token) {
    if (token.isDegreesMinutesSeconds) return _degreesMinutesSeconds(token);
    return '${token.writtenDigits}'
        '${token.denominator == null ? '' : '/${token.denominator}'}'
        '${token.unitAfterSpace ? ' ' : ''}'
        '${token.unit?.suffix ?? ''}'
        '${_exponent(token.power)}';
  }

  String _degreesMinutesSeconds(Token token) {
    final minutes = token.minutes ?? '';
    final seconds = token.seconds;
    if (seconds == null) {
      return minutes.isEmpty
          ? '${token.digits}°'
          : "${token.digits}°$minutes'$_emptyField\"";
    }
    return "${token.digits}°${_twoDigits(minutes)}'"
        '${seconds.isEmpty ? _emptyField : seconds}"';
  }

  static const String _emptyField = '00';

  static String _twoDigits(String segment) => segment.padLeft(2, '0');

  /// The buffer as a key that leaves the chip seals it: an angle's open
  /// field closes, with the padding a closed field has (38°5' seals as
  /// 38°05'00", 38°05'9" as 38°05'09", and 38 [D:M:S] alone as
  /// 38°00'00"), so that the chip and the tape read the sealed angle at
  /// once (rule 4.10). Nothing carries: a part of 60 or more was refused
  /// at the digit that would have made it. Any other buffer,
  /// and an angle whose fields have all closed, is returned as it is, so
  /// sealing twice changes nothing and a chip keeps the exact value behind
  /// a spelling it already had.
  /// Only the seconds are padded in the token: the minutes keep what was
  /// typed, none included, and [text] pads them, so ⌫ that reopens them
  /// finds exactly the typed digits. A chip ⌫ makes active again loses the
  /// padding the seal gave its seconds ([reopened]).
  EntryBuffer get sealed {
    if (!isDegreesMinutesSeconds) return this;
    final angle = tokens.single;
    final token = angle.copyWith(
      seconds: () => _twoDigits(angle.seconds ?? ''),
    );
    return token == angle ? this : EntryBuffer(List.unmodifiable([token]));
  }

  /// The buffer as ⌫ makes its chip active again: the padding the seal gave
  /// the seconds goes, so the field shows what was typed into it and the
  /// next digit follows that, not the padding (38 [D:M:S] 75 + ⌫ 5 reads
  /// 39°15'5", not 39°15'005"; 38°30'05" comes back as 38°30'5"; Section 6,
  /// a field still open shows exactly what was typed). A zero typed ahead
  /// of a digit cannot be told from the padding and goes with it, worth the
  /// same. Any other buffer, and a field the seal left as typed, come back
  /// as they are.
  EntryBuffer get reopened {
    if (!isDegreesMinutesSeconds) return this;
    final angle = tokens.single;
    final typed = angle.seconds?.replaceFirst(_leadingZeros, '');
    if (typed == null || typed == angle.seconds) return this;
    return EntryBuffer(
      List.unmodifiable([angle.copyWith(seconds: () => typed)]),
    );
  }

  static bool _isMixedNumber(Token whole, Token fraction) =>
      _isWholeInches(whole) &&
      fraction.unit == Unit.inch &&
      fraction.power == 1 &&
      (fraction.denominator?.isNotEmpty ?? false);

  /// A digit or a decimal point.
  ///
  /// Digits go into the open number, or into its denominator once [/] was
  /// pressed; after a finished token they start a new one (18ft then 8). A
  /// leading point reads 0.; a second point makes an angle where
  /// [readsAngles] (23.16 then . reads 23°16'00" with the minutes closed,
  /// and the digits go on into the seconds) and is refused anywhere else. On an
  /// angle the point is the D:M:S key ([closeDegreesMinutesSeconds]): after
  /// 38 [D:M:S] 30 it opens the seconds, and a third point changes nothing,
  /// since an angle has three segments. An inch the Read-as pill read a
  /// bare number as ([Token.typedAs] behind the unit) is not a unit the
  /// user typed, so the key goes to the number as if the inch were not
  /// there, under the number's own rules: 6in then 5 is 65, and 8.45in then
  /// . is 8°45' with the seconds open, the second point of 8.45 (rule 4.10).
  /// Only the pill under Pitch writes such an inch, so no other key meets
  /// one; an [Inch] pressed on it raises it to a square the user typed,
  /// which the pill never wrote, so a digit after that starts a new token.
  EntryOutcome typeDigit(String digit, {bool readsAngles = false}) {
    final last = tokens.isEmpty ? null : tokens.last;
    if (last case Token(unit: Unit.inch, power: 1, typedAs: _?)) {
      return EntryBuffer(
        List.unmodifiable([
          ...tokens.sublist(0, tokens.length - 1),
          Token(digits: last.digits, startedWithPoint: last.startedWithPoint),
        ]),
      ).typeDigit(digit, readsAngles: readsAngles);
    }
    if (last == null || last.unit != null) {
      return _changed([
        ...tokens,
        digit == '.'
            ? const Token(digits: '0.', startedWithPoint: true)
            : Token(digits: digit),
      ]);
    }
    if (last.denominator case final denominator?) {
      if (digit == '.') {
        return const EntryRefused(EntryRefusal.decimalInDenominator);
      }
      if (denominator.isEmpty && digit == '0') {
        return const EntryRefused(EntryRefusal.zeroDenominator);
      }
      final digits = '$denominator$digit';
      if (_isTooLarge(digits)) return const EntryRefused(EntryRefusal.tooLarge);
      return _replaceLast(last.copyWith(denominator: () => digits));
    }
    if (last.isDegreesMinutesSeconds) {
      if (digit == '.') return closeDegreesMinutesSeconds();
      return _withSegmentDigit(last, digit);
    }
    if (digit == '.' && last.digits.contains('.')) {
      if (!readsAngles || tokens.length > 1) {
        return const EntryRefused(EntryRefusal.secondDecimalPoint);
      }
      return _promoted(last, closingMinutes: true);
    }
    final digits = '${last.digits}$digit';
    if (_hasTooManyDigits(digits, startedWithPoint: last.startedWithPoint)) {
      return const EntryRefused(EntryRefusal.tooManyDigits);
    }
    if (_isTooLarge(digits)) return const EntryRefused(EntryRefusal.tooLarge);
    return _replaceLast(last.copyWith(digits: digits, typedAs: () => null));
  }

  /// The D:M:S key (Section 3.5): closes the segment being typed and opens
  /// the next one. On a plain number it is the second decimal point made
  /// visible: 38 reads 38° with the minutes open, 38.3 reads 38°03'00"
  /// with the seconds open. Pressed with the seconds open it is refused,
  /// since an angle has three parts and a fourth press never eats the
  /// third (rule 4.10; decision tree row 176); the refusal keeps the key
  /// from being silent (rule 4.12). Minutes that would close at 60 or
  /// more, or with a third digit, are refused instead (38.75 then the
  /// point: "Minutes must be under 60"; 30.059 then the point:
  /// [EntryRefusal.minutesHaveAThirdDigit]). A fraction cannot be an angle.
  EntryOutcome closeDegreesMinutesSeconds() {
    final last = tokens.isEmpty ? null : tokens.last;
    if (last == null || last.unit != null) {
      return const EntryRefused(EntryRefusal.nothingOpen);
    }
    if (last.denominator != null) {
      return const EntryRefused(EntryRefusal.fractionNeedsUnit);
    }
    if (last.seconds != null) {
      return const EntryRefused(EntryRefusal.angleHasThreeParts);
    }
    if (last.minutes case final minutes?) {
      return _withMinutesClosed(
        last.digits,
        minutes,
        typedAs: last.typedAs,
        startedWithPoint: last.startedWithPoint,
      );
    }
    final closingMinutes =
        last.digits.contains('.') && !last.digits.endsWith('.');
    return _promoted(last, closingMinutes: closingMinutes);
  }

  EntryOutcome _promoted(Token plain, {required bool closingMinutes}) {
    final (degrees, decimals) = _wholeAndDecimals(plain.digits);
    final minutes = decimals.isEmpty ? '' : decimals.substring(1);
    final typedAs =
        plain.typedAs ?? (plain.digits.contains('.') ? plain.digits : null);
    if (!closingMinutes) {
      return _replaceLast(
        Token(
          digits: degrees,
          minutes: minutes,
          typedAs: typedAs,
          startedWithPoint: plain.startedWithPoint,
        ),
      );
    }
    return _withMinutesClosed(
      degrees,
      minutes,
      typedAs: typedAs,
      startedWithPoint: plain.startedWithPoint,
    );
  }

  EntryOutcome _withMinutesClosed(
    String degrees,
    String minutes, {
    required String? typedAs,
    required bool startedWithPoint,
  }) {
    if (_partRefusal(minutes, isSeconds: false, isClosing: true)
        case final refusal?) {
      return EntryRefused(refusal);
    }
    return _replaceLast(
      Token(
        digits: degrees,
        minutes: minutes,
        seconds: '',
        typedAs: typedAs,
        startedWithPoint: startedWithPoint,
      ),
    );
  }

  EntryOutcome _withSegmentDigit(Token angle, String digit) {
    final isSeconds = angle.seconds != null;
    final part = '${isSeconds ? angle.seconds : angle.minutes}$digit';
    if (_partRefusal(part, isSeconds: isSeconds) case final refusal?) {
      return EntryRefused(refusal);
    }
    return _replaceLast(
      isSeconds
          ? angle.copyWith(seconds: () => part, typedAs: () => null)
          : angle.copyWith(minutes: () => part, typedAs: () => null),
    );
  }

  static const int _partDigits = 2;

  static final RegExp _leadingZeros = RegExp('^0+');

  static EntryRefusal? _partRefusal(
    String part, {
    required bool isSeconds,
    bool isClosing = false,
  }) {
    final isSixtyOrMore = (int.tryParse(part) ?? 0) >= Token.minutesPerDegree;
    if (isClosing && part.length > _partDigits && part.startsWith('0')) {
      return EntryRefusal.minutesHaveAThirdDigit;
    }
    if (isClosing && isSixtyOrMore) return EntryRefusal.partOfSixtyOrMore;
    if (part.length > _partDigits) {
      return isSeconds
          ? EntryRefusal.secondsHaveTwoDigits
          : EntryRefusal.minutesHaveTwoDigits;
    }
    if (isSixtyOrMore) return EntryRefusal.partOfSixtyOrMore;
    return null;
  }

  static bool _isTooLarge(String digits) =>
      double.parse(digits) > Quantity.largestShown;

  static bool _hasTooManyDigits(
    String digits, {
    required bool startedWithPoint,
  }) => _countedDigits(digits, startedWithPoint: startedWithPoint) > maxDigits;

  static int _countedDigits(String digits, {required bool startedWithPoint}) =>
      _digit.allMatches(digits).length -
      (startedWithPoint && digits.startsWith('0.') ? 1 : 0);

  static final RegExp _digit = RegExp(r'\d');

  /// [/]: splits the open number into a fraction, 7 [/] 16 [Inch] → 7/16in.
  EntryOutcome typeFraction() {
    final last = tokens.isEmpty ? null : tokens.last;
    if (last == null || last.unit != null || last.digits.isEmpty) {
      return const EntryRefused(EntryRefusal.fractionNeedsNumerator);
    }
    if (last.denominator case final denominator?) {
      return EntryRefused(
        denominator.isEmpty
            ? EntryRefusal.fractionAlreadyOpen
            : EntryRefusal.fractionNeedsUnit,
      );
    }
    if (last.digits.contains('.') || last.isDegreesMinutesSeconds) {
      return const EntryRefused(EntryRefusal.decimalCannotTakeFraction);
    }
    return _replaceLast(last.copyWith(denominator: () => ''));
  }

  /// A unit key on the open number closes it.
  ///
  /// A second unit may only continue a compound by stepping down within one
  /// system (yd → ft → in, m → cm → mm: 18ft 8in, 1m 20cm) and never after a
  /// squared or cubed value, since there is no "2511ft³ 45in"; anything else
  /// starts a new value on fresh entry ([EntrySplit]) and is refused while
  /// [editing] a tapped chip. [holdsLengthOnly] is true under a key that
  /// takes lengths, which refuses a weight unit, on fresh entry as while
  /// editing: Width 18ft 8 [Lbs] needs a length and keeps the 8 typed
  /// (Section 5.2; owner decision of 3 October 2026), and Width 18ft 8
  /// [Feet] is refused too, since the 8 is the compound's inch part with no
  /// unit yet ([EntryRefusal.compoundPartNeedsItsUnit]; Section 6, decision
  /// tree row 101). A fraction after whole inches waits for Inch the same
  /// way: 3ft 3in 3/8 [Feet] is refused and never leaves a loose 3/8ft. A part
  /// as large as the unit above it is carried up on its whole parts when the
  /// unit closes it ([EntryCarried]): 18ft 13in reads 19ft 1in and 18ft 13.5in
  /// reads 19ft 1.5in (Section 6: any inch part as large as a foot), and the
  /// carry runs on up the ladder while the part above is as large as its own
  /// unit (1m 95cm 100mm reads 2m 5cm 0mm). A fraction (13/2 is a numerator
  /// over a line, not whole inches), a fraction above it (3/4ft 13in) or a
  /// decimal above it (18.5ft 13in) is left as typed. A carry that would
  /// push the part above the limit is refused like a digit that would
  /// ([EntryRefusal.tooLarge]; Section 5.1, "Too large"): 19999999ft 12
  /// then [In] stays as typed, where 19999999ft 11 [In] closes.
  EntryOutcome closeWith(
    Unit unit, {
    bool editing = false,
    bool holdsLengthOnly = false,
  }) {
    final last = tokens.isEmpty ? null : tokens.last;
    if (last == null || last.unit != null) {
      return const EntryRefused(EntryRefusal.nothingOpen);
    }
    if (last.isDegreesMinutesSeconds) {
      return const EntryRefused(EntryRefusal.alreadyAnAngle);
    }
    if (last.denominator == '') {
      return const EntryRefused(EntryRefusal.finishTheFraction);
    }
    final previous = tokens.length > 1 ? tokens[tokens.length - 2] : null;
    if (holdsLengthOnly && unit.dimension != Dimension.length) {
      return EntryRefused(
        previous == null
            ? EntryRefusal.needsLength
            : EntryRefusal.tailNeedsLength,
      );
    }
    if (previous != null &&
        !_stepsDownWithinOneSystem(previous, unit) &&
        !(unit == Unit.inch && endsWithFractionAfterWholeInches)) {
      if (editing) return const EntryRefused(EntryRefusal.cannotAppendUnit);
      // TODO: [CA-1719] Say in an Alert why the key does nothing after a
      // fraction: in 7in 1/2 the 1/2 belongs to the inches.
      // https://ripplearc.youtrack.cloud/issue/CA-1719
      if (_takesACompoundPart(previous) || endsWithFractionAfterWholeInches) {
        return const EntryRefused(EntryRefusal.compoundPartNeedsItsUnit);
      }
      return EntrySplit(
        finished: EntryBuffer(
          List.unmodifiable(tokens.take(tokens.length - 1)),
        ),
        started: EntryBuffer(
          List.unmodifiable([last.copyWith(unit: () => unit)]),
        ),
      );
    }
    final closed = last.copyWith(unit: () => unit);
    if (previous case Token(unit: final above?)) {
      return _carriedUp(previous, above, closed, unit);
    }
    return _replaceLast(closed);
  }

  EntryOutcome _carriedUp(Token previous, Unit above, Token closed, Unit unit) {
    final replaced = [...tokens.take(tokens.length - 1), closed];
    final carried = _carryInto(replaced, replaced.length - 1, above, unit);
    if (carried == null) return _replaceLast(closed);
    if (carried.any((part) => _isTooLarge(part.digits))) {
      return const EntryRefused(EntryRefusal.tooLarge);
    }
    return EntryCarried(EntryBuffer(List.unmodifiable(carried)));
  }

  List<Token>? _carryInto(
    List<Token> tokens,
    int index,
    Unit above,
    Unit unit,
  ) {
    final part = tokens[index];
    final previous = tokens[index - 1];
    final partsPerUnit = (above.ticksPerUnit / unit.ticksPerUnit).round();
    final (whole, decimals) = _wholeAndDecimals(part.digits);
    final parts = part.denominator == null ? int.tryParse(whole) : null;
    final wholeAbove = previous.denominator == null
        ? int.tryParse(previous.digits)
        : null;
    if (parts == null || wholeAbove == null || parts < partsPerUnit) {
      return null;
    }
    final carried = [
      ...tokens.take(index - 1),
      previous.copyWith(digits: '${wholeAbove + parts ~/ partsPerUnit}'),
      part.copyWith(digits: '${parts % partsPerUnit}$decimals'),
      ...tokens.skip(index + 1),
    ];
    final higher = index >= 2 ? tokens[index - 2].unit : null;
    if (higher == null) return carried;
    return _carryInto(carried, index - 1, higher, above) ?? carried;
  }

  static (String, String) _wholeAndDecimals(String digits) {
    final point = digits.indexOf('.');
    if (point < 0) return (digits, '');
    return (digits.substring(0, point), digits.substring(point));
  }

  /// ⌫: removes one token step, in the order it was typed — the power
  /// (in³ → in² → in), the unit, a denominator digit, the [/], a digit —
  /// and drops the token when its last digit goes. A leading point was
  /// typed as 0., so one ⌫ leaves the 0 the prototype leaves and a second
  /// clears it. On an angle it steps back through the segments: a seconds
  /// digit, the seconds (which reopens the minutes), a minutes digit, and
  /// then the minutes, which leaves the whole degrees as a plain number.
  /// A minutes digit removed clears the way back ([Token.typedAs]), as a
  /// digit typed does; reopening a segment keeps the digits, so it keeps
  /// the way back. (A seconds digit was typed, which already cleared it;
  /// the padding the seal wrote is gone by the time ⌫ steps into the
  /// field, [reopened].) The minutes the seconds reopen come back exactly
  /// as typed, since the seal never writes into them ([sealed]): 38
  /// [D:M:S] + ⌫ ⌫ leaves them empty, so 4 5 reads 38°45′, and 38 [D:M:S]
  /// 0 5 . ⌫ keeps 05, so a third digit is refused (Section 6; rule 4.10).
  EntryOutcome backspace() {
    final last = tokens.isEmpty ? null : tokens.last;
    if (last == null) return const EntryRefused(EntryRefusal.nothingToDelete);
    if (last.power > 1) {
      return _replaceLast(last.copyWith(power: last.power - 1));
    }
    if (last.unit != null) {
      return _replaceLast(last.copyWith(unit: () => null));
    }
    if (last.seconds case final seconds?) {
      if (seconds.isEmpty) {
        return _replaceLast(last.copyWith(seconds: () => null));
      }
      return _replaceLast(
        last.copyWith(seconds: () => seconds.substring(0, seconds.length - 1)),
      );
    }
    if (last.minutes case final minutes?) {
      if (minutes.isEmpty) return _replaceLast(Token(digits: last.digits));
      return _replaceLast(
        last.copyWith(
          minutes: () => minutes.substring(0, minutes.length - 1),
          typedAs: () => null,
        ),
      );
    }
    if (last.denominator case final denominator?) {
      if (denominator.isEmpty) {
        return _replaceLast(last.copyWith(denominator: () => null));
      }
      return _replaceLast(
        last.copyWith(
          denominator: () => denominator.substring(0, denominator.length - 1),
        ),
      );
    }
    if (last.digits.length <= 1) {
      return _changed(tokens.sublist(0, tokens.length - 1));
    }
    return _replaceLast(
      last.copyWith(
        digits: last.digits.substring(0, last.digits.length - 1),
        typedAs: () => null,
      ),
    );
  }

  bool _takesACompoundPart(Token previous) =>
      previous.power == 1 && (previous.unit?.compoundRank ?? 0) > 1;

  bool _stepsDownWithinOneSystem(Token previous, Unit unit) {
    final previousUnit = previous.unit;
    if (previousUnit == null || previous.power > 1) return false;
    return previousUnit.isMetric == unit.isMetric &&
        previousUnit.compoundRank > unit.compoundRank &&
        unit.compoundRank > 0;
  }

  EntryOutcome _replaceLast(Token token) =>
      _changed([...tokens.sublist(0, tokens.length - 1), token]);

  EntryOutcome _changed(List<Token> tokens) =>
      EntryChanged(EntryBuffer(List.unmodifiable(tokens)));

  String _exponent(int power) => switch (power) {
    2 => '²',
    3 => '³',
    _ => '',
  };

  @override
  List<Object?> get props => [tokens];
}
