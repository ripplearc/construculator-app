part of 'calculator_bloc.dart';

/// What the last key left to say in a red Alert (UX Design Doc Section 5):
/// the editing guards of 5.5 and the unit guards of 5.2 — "Finish this value
/// first", "needs a length" and "keeps" on a reopened chip and on fresh
/// entry alike, "Can't append" on a reopened chip only — and the results an
/// edit had to remove. The page draws it above the key sheet until its ✕ or
/// the next key closes it, and announces it every time a key raises it
/// ([CalculatorState.toastsRaised]); the words are the formatter's.
sealed class CalculatorToast extends Equatable {
  const CalculatorToast();
}

/// "Finish this value first" over [value], the incomplete number as the
/// value row shows it, or `''` for an empty chip.
final class CalculatorFinishValueToast extends CalculatorToast {
  /// The incomplete number, or `''` for an empty chip.
  final String value;

  const CalculatorFinishValueToast({required this.value});

  @override
  List<Object?> get props => [value];
}

/// "Type a new first value, or press C to start again": ⌫ again on the
/// emptied first chip of a chain, which nothing before it can stand in for
/// (rule 4.8).
final class CalculatorTypeNewFirstValueToast extends CalculatorToast {
  const CalculatorTypeNewFirstValueToast();

  @override
  List<Object?> get props => const [];
}

/// "`<Key>` removed — can't recompute from the new value" (Section 5.5);
/// two results are both named, and more than two the first and how many
/// more.
final class CalculatorResultRemovedToast extends CalculatorToast {
  /// The ids of the results that were removed, in tape order; never empty.
  final List<String> keys;

  const CalculatorResultRemovedToast({required this.keys});

  @override
  List<Object?> get props => [keys];
}

/// "Can't append `<unit>` here": [unit] cannot continue the reopened
/// compound [value] (Section 5.2). The doc's other sentence there, for a
/// unit on a squared or cubed value, has no toast: a unit key on one
/// converts it instead (Section 5.2, "`<Unit>` stops at cubic"), so the
/// tape never refuses it this way.
final class CalculatorCannotAppendUnitToast extends CalculatorToast {
  /// The compound as the value row shows it.
  final String value;

  /// The unit that was refused.
  final Unit unit;

  const CalculatorCannotAppendUnitToast({
    required this.value,
    required this.unit,
  });

  @override
  List<Object?> get props => [value, unit];
}

/// "`<Key>` takes a length, not `<kind>`": the [unit] that is not a length
/// under the dimension [key] (Section 5.2), on fresh entry as on a reopened
/// chip, and after a finished length (Width 18 [Feet] 8 [Lbs]) alike: one
/// message for both key orders, whose title names the kind of the unit
/// pressed, weight, area, volume or board feet (product decision of 13
/// November 2026).
final class CalculatorNeedsLengthToast extends CalculatorToast {
  /// The id of the dimension key.
  final String key;

  /// The unit that was refused.
  final Unit unit;

  const CalculatorNeedsLengthToast({required this.key, required this.unit});

  @override
  List<Object?> get props => [key, unit];
}

/// "Pitch cannot use `<kind>`": a weight or the lumber [unit] pressed under
/// the Pitch key, which is a rise per 12in of run or an angle and never a
/// length (rule 4.10). The body names the two keys that finish the [value]
/// typed: Inch for a rise, = for degrees; or, where the number already
/// reads as a rise ([readsRise]), says it stays one: "8 stays as 8in/12in.
/// Pounds is a weight, not a pitch." (product decision of 6 December 2026).
final class CalculatorPitchUnitToast extends CalculatorToast {
  /// The unit that was refused.
  final Unit unit;

  /// The number under Pitch as it was typed, without the degree sign the
  /// value row reads it with.
  final String value;

  /// Whether the number reads as inches of rise per 12in of run, as a
  /// plain 1 to 24 does on an Imperial phone.
  final bool readsRise;

  /// Creates the toast for [unit] refused under Pitch while it reads [value].
  const CalculatorPitchUnitToast({
    required this.unit,
    required this.value,
    this.readsRise = false,
  });

  @override
  List<Object?> get props => [unit, value, readsRise];
}

/// "Editing this group. Press ( ) to close it. If you type nothing,
/// everything stays as it was." — a closed bracket reopened, shown the first
/// three times only (Section 5.6; Section 7, "Editing a bracket").
final class CalculatorEditingGroupToast extends CalculatorToast {
  const CalculatorEditingGroupToast();

  @override
  List<Object?> get props => const [];
}

/// "`<Key>` keeps `<value>`": [unit] pressed again under the dimension
/// [key], which cannot hold an area or a volume (Section 5.2), on fresh
/// entry as on a reopened chip.
final class CalculatorKeepsLengthToast extends CalculatorToast {
  /// The id of the dimension key.
  final String key;

  /// The unit that was pressed again.
  final Unit unit;

  /// The length as the value row shows it.
  final String value;

  const CalculatorKeepsLengthToast({
    required this.key,
    required this.unit,
    required this.value,
  });

  @override
  List<Object?> get props => [key, unit, value];
}

/// "5 was not added to 3/4in" / "A fraction ends the number. Press ⌫ until
/// 3/4in is gone, then type the new size.": a digit pressed on a reopened
/// chip that ends in an inch fraction. The edit stays open on the chip (rule
/// 4.8; decision tree row 642; CA-1623).
final class CalculatorDigitNotAddedToast extends CalculatorToast {
  /// The digit that was refused, or `.` for the point.
  final String digit;

  /// The reopened value as the value row shows it.
  final String value;

  /// Creates the toast for [digit] refused on [value].
  const CalculatorDigitNotAddedToast({
    required this.digit,
    required this.value,
  });

  @override
  List<Object?> get props => [digit, value];
}

/// "Nothing to compute yet" / "18ft is a value, not a calculation. …": = on
/// [value] with no operator and no suggestion to land, on fresh entry
/// (decision tree row 304) and as the = that closes an edit (row 644;
/// CA-1623).
final class CalculatorNothingToComputeToast extends CalculatorToast {
  /// The value on the display, as the value row shows it.
  final String value;

  /// Creates the toast for = pressed on [value].
  const CalculatorNothingToComputeToast({required this.value});

  @override
  List<Object?> get props => [value];
}

/// "Already in square feet" / "Feet does not turn 120ft² into ft³. For a
/// volume, press ×, then type the depth.", or "Already in cubic feet" /
/// "450ft³ is already in cubic feet. Press Yards to see it in cubic yards.",
/// or "Already in feet" / "12ft 6in is already in feet and inches. Press Inch
/// to see it in inches.": the length key a result is already in, since a
/// result never raises its dimension (rule 4.15; decision tree rows 48, 59,
/// 141 and 653). A value still being typed raises instead, and stops at cubic
/// (row 310). Also "Already in pounds" / "6lbs is already in pounds.": the
/// weight or board-feet key a result is already in (row 303: no key is
/// silent). While a tap holds an earlier value or bracket open (rule 4.8)
/// the Alert names the value that is open, "11 m tons is already in metric
/// tons.", never the answer after it.
final class CalculatorAlreadyInUnitToast extends CalculatorToast {
  /// The value of the result, or of the chip a tap opened, in the unit
  /// pressed.
  final Quantity value;

  /// [value] as the display writes it ("120ft²", "12ft 6in").
  final String valueText;

  /// The unit pressed.
  final Unit unit;

  /// The unit whose key shows a volume in another cubic unit, or a length in
  /// feet in inches, which the body points at; `null` on an area, a weight or
  /// board feet, on a length in any other unit, and where that key would read
  /// Too large, since an Alert names only a key that works (row 741).
  final Unit? otherUnit;

  /// The Alert for [unit] pressed on [value], written as [valueText].
  const CalculatorAlreadyInUnitToast({
    required this.value,
    required this.valueText,
    required this.unit,
    this.otherUnit,
  });

  @override
  List<Object?> get props => [value, valueText, unit, otherUnit];
}

/// "Minutes must be under 60" / "Press ⌫ and type the minutes again.": the
/// digit, or the point closing the minutes, that would make the minutes or
/// the seconds of an angle 60 or more (rule 4.10; decision tree rows 172,
/// 177 and 370; CA-1372). The chip stays as it was.
final class CalculatorPartUnderSixtyToast extends CalculatorToast {
  const CalculatorPartUnderSixtyToast();

  @override
  List<Object?> get props => const [];
}

/// "Minutes have two digits" / "Press . to type the seconds, or = to finish
/// the angle.": a third digit typed into the minutes (rule 4.10; row 173).
final class CalculatorMinutesTwoDigitsToast extends CalculatorToast {
  const CalculatorMinutesTwoDigitsToast();

  @override
  List<Object?> get props => const [];
}

/// "Minutes have two digits" / "Press ⌫ to remove a digit.": the point, or
/// the D:M:S key, that would close three decimals under 60 as minutes
/// ([Pitch] 30.059 then .). The body names ⌫, not the key just refused
/// (rules 4.10 and 4.12).
final class CalculatorMinutesThirdDigitToast extends CalculatorToast {
  const CalculatorMinutesThirdDigitToast();

  @override
  List<Object?> get props => const [];
}

/// "Seconds have two digits" / "Press = or an operator to finish the
/// angle.": a third digit typed into the seconds (rule 4.10; row 174).
final class CalculatorSecondsTwoDigitsToast extends CalculatorToast {
  const CalculatorSecondsTwoDigitsToast();

  @override
  List<Object?> get props => const [];
}

/// "An angle has three parts" / "Press = or an operator to finish the
/// angle.": a point, or the D:M:S key, once the seconds are open (rule
/// 4.10; row 176).
final class CalculatorAngleThreePartsToast extends CalculatorToast {
  const CalculatorAngleThreePartsToast();

  @override
  List<Object?> get props => const [];
}

/// Which strip warning [CalculatorRangeWarningToast] repeats.
enum CalculatorRangeWarning {
  /// "A pitch must be under 90°": Pitch holds 90° or more.
  pitchUnderRightAngle,

  /// "A pitch must be 0° or more": Pitch holds less than 0°.
  pitchAtLeastZero,

  /// "A flat pitch has no run": Pitch 0° with a Rise alone.
  flatPitchHasNoRun,

  /// "Slope must be more than 0%": Slope holds 0% or less.
  slopeAboveZero,
}

/// The strip note's words again as a red Alert, title then body, when = is
/// pressed while a pitch or a slope the rules cannot use holds the strip
/// ("Pressing = while the note shows gives a red Alert with the words of
/// the note", UX Design Doc Section 1.8; decision tree row 375). The tape
/// does not change.
final class CalculatorRangeWarningToast extends CalculatorToast {
  /// The warning the strip shows.
  final CalculatorRangeWarning warning;

  const CalculatorRangeWarningToast(this.warning);

  @override
  List<Object?> get props => [warning];
}

/// "Type a number first" / "Type the number after +, then press %.": % on
/// an operator still waiting for its number (rule 4.12; CA-1376).
final class CalculatorPercentNeedsANumberToast extends CalculatorToast {
  /// The operator waiting for its number, as the key shows it: "+".
  final String operator;

  const CalculatorPercentNeedsANumberToast({required this.operator});

  @override
  List<Object?> get props => [operator];
}

/// "Type a number first" / "Type the number after ×, or press ⌫.": a strip
/// chip tapped while an operator waits for its number; the chip stays in
/// the strip and the operator stays (Section 5.1, row "Type a number
/// first"; CA-1515).
final class CalculatorTypeANumberFirstToast extends CalculatorToast {
  /// The operator waiting for its number, as the key shows it: "×".
  final String operator;

  const CalculatorTypeANumberFirstToast({required this.operator});

  @override
  List<Object?> get props => [operator];
}

/// "Type a divisor first" / "Or press + to change the ÷": a chip tapped
/// while ÷ waits for its divisor (10 ÷, then a tap on 10; 5 ÷ 0 =, then a tap
/// on 5); the ÷ stays (decision tree row 554; UX Design Doc Section 5.1).
final class CalculatorTypeADivisorFirstToast extends CalculatorToast {
  const CalculatorTypeADivisorFirstToast();

  @override
  List<Object?> get props => const [];
}

/// "Type a number first" / "Type the number after ×, then press =.": = on
/// an operator still waiting for its number, also when = would close a
/// bracket on it (( 12 × =); the operator stays (decision tree rows 108
/// and 115).
final class CalculatorEqualsNeedsANumberToast extends CalculatorToast {
  /// The operator waiting for its number, as the key shows it: "×".
  final String operator;

  const CalculatorEqualsNeedsANumberToast({required this.operator});

  @override
  List<Object?> get props => [operator];
}

/// "Type a number first" / "Type the number after ×, then press ( ).": the
/// bracket key closing a bracket on an operator still waiting for its
/// number; the operator stays and the bracket stays open (decision tree
/// row 154; Section 7).
final class CalculatorBracketNeedsANumberToast extends CalculatorToast {
  /// The operator waiting for its number, as the key shows it: "×".
  final String operator;

  const CalculatorBracketNeedsANumberToast({required this.operator});

  @override
  List<Object?> get props => [operator];
}

/// "Finish the edit first" / "Tap the chip again to finish the edit, then
/// press ( ).": the bracket key inside a chip edit, also when the value is
/// complete; the edit stays open (Section 5.5, row "Edit cannot be
/// abandoned"; CA-1514).
final class CalculatorFinishTheEditToast extends CalculatorToast {
  const CalculatorFinishTheEditToast();

  @override
  List<Object?> get props => const [];
}

/// "Add an operator first" / "Press +, −, × or ÷ first.": a digit right
/// after a value that is finished and takes no more digits, so nothing is
/// typed: a closed bracket, and in an open bracket or a reopened chip a
/// closed fraction or a converted length that was rounded (decision tree
/// rows 47 and 574).
final class CalculatorAddAnOperatorFirstToast extends CalculatorToast {
  /// The Alert, which names no value.
  const CalculatorAddAnOperatorFirstToast();

  @override
  List<Object?> get props => const [];
}

/// What history says of a tape it was asked to keep or give back: the "Saved
/// to history" card and the two red Alerts of a refusal (decision tree row
/// 600). A strip chip leaves each of them up and the next keypad key closes
/// it (rows 56, 600 and 609).
sealed class CalculatorHistoryToast extends CalculatorToast {
  /// A message about the history of a tape.
  const CalculatorHistoryToast();
}

/// The "Saved to history" card (Section 1.7, term 2.19): a session was
/// banked; the card names the result it took ("Calc 60ft²"), or the keys
/// and the error of a tape that ended in one ("9999999 × 9999999 = Over
/// 19,999,999.99", decision tree rows 35 and 153), or the named answer that
/// was Too large ("Area Over 19,999,999.99"), says "carried forward" when an
/// operator took the result into the new tape (rule 4.9), and offers Undo
/// and View. It has no timer: it stays until the next key press.
final class CalculatorSavedToHistoryToast extends CalculatorHistoryToast {
  /// The key of the banked tape's last result, of the named answer that was
  /// Too large there, or of the result an error tape went on from; `null`
  /// for a tape banked without one.
  final String? resultKey;

  /// The banked tape's last result as the tape rendered it ("60ft²"); for
  /// a tape that ended in an error, the steps of the chain that failed as
  /// they were typed ("9999999ft × 9999999"), led by the value of the result
  /// it went on from; `null` for a tape that names neither.
  final String? resultText;

  /// The error the banked tape ended in, named after [resultText]; `null`
  /// for a tape that did not end in one.
  final CalculationError? error;

  /// Whether [error] is a Too large below zero, "Below -19,999,999.99"
  /// (decision tree row 707).
  final bool isBelowTheLimit;

  /// Whether the result opened the new tape as a Calc chip.
  final bool carriedForward;

  const CalculatorSavedToHistoryToast({
    required this.resultKey,
    required this.resultText,
    required this.carriedForward,
    this.error,
    this.isBelowTheLimit = false,
  });

  @override
  List<Object?> get props => [
    resultKey,
    resultText,
    error,
    isBelowTheLimit,
    carriedForward,
  ];
}

/// "% needs an operator first": % on a number no operator leads, inside an
/// open bracket (( 12 then %, rule 4.12) or on its own (CA-1376).
final class CalculatorPercentNeedsAnOperatorToast extends CalculatorToast {
  /// Whether the number is inside an open bracket, so ) comes first.
  final bool insideABracket;

  const CalculatorPercentNeedsAnOperatorToast({required this.insideABracket});

  @override
  List<Object?> get props => [insideABracket];
}

/// "Already a percent" / "Press +, −, × or ÷ to go on, or ⌫ to remove the
/// %.": a second %, or a key that would type into the percent (rule 4.12;
/// CA-1376).
final class CalculatorAlreadyAPercentToast extends CalculatorToast {
  const CalculatorAlreadyAPercentToast();

  @override
  List<Object?> get props => const [];
}

/// "That number is a percent" / "A percent has no unit. Press +, −, × or ÷
/// to go on.": a unit key on a percent (rule 4.12; row 394; CA-1376).
final class CalculatorPercentTakesNoUnitToast extends CalculatorToast {
  const CalculatorPercentTakesNoUnitToast();

  @override
  List<Object?> get props => const [];
}

/// "A percent has no unit" / "Press ⌫ to remove the unit, then press %.":
/// % on a number with a unit (rule 4.12; row 394; CA-1376).
final class CalculatorPercentHasNoUnitToast extends CalculatorToast {
  const CalculatorPercentHasNoUnitToast();

  @override
  List<Object?> get props => const [];
}

/// "Cannot divide by zero" / "The bracket (2−2) is 0. Press ⌫ to change
/// the bracket.": % on a closed bracket a ÷ leads that is worth 0 (rule
/// 4.12; Section 5, "Division by zero"; CA-1376).
final class CalculatorPercentDividesByZeroToast extends CalculatorToast {
  /// The bracket as the tape writes it, "(2−2)".
  final String bracket;

  const CalculatorPercentDividesByZeroToast({required this.bracket});

  @override
  List<Object?> get props => [bracket];
}

/// "Division by zero" / "Press ⌫ until the 0 is gone. Type another number,
/// then press ( ).": = or the bracket key on an open bracket whose inside
/// divides by zero (( 1 ÷ 0 then =; Section 5, "An error inside a bracket";
/// decision tree row 303). The bracket stays open with everything typed.
final class CalculatorBracketDividesByZeroToast extends CalculatorToast {
  /// The Alert for a bracket that divides by zero.
  const CalculatorBracketDividesByZeroToast();

  @override
  List<Object?> get props => const [];
}

/// "Size not added" / "This size was not added. Try again.": the store
/// refused the size the size editor sent, for any reason but nobody being
/// signed in, which the app answers with the sign-in screen (CA-1095 3/3).
final class CalculatorSizeNotAddedToast extends CalculatorToast {
  const CalculatorSizeNotAddedToast();

  @override
  List<Object?> get props => const [];
}

/// "Area must be more than zero" / "This area has no count. Tap a chip to
/// change a number, or press C to start a new entry.": the Drywal, Msnry or
/// Cost key on an area of zero or less (Section 21.3, "Keys that must also
/// answer"; rows 457, 458, 459, 460; CA-1478, CA-1582).
final class CalculatorAreaMoreThanZeroToast extends CalculatorToast {
  const CalculatorAreaMoreThanZeroToast();

  @override
  List<Object?> get props => const [];
}

/// "No sheet sizes" / "Drag the keypad down and tap + Add size.": a trade
/// key on an area while the store [trade] counts by holds no size, "No
/// block or brick sizes" for masonry (Section 1.4: "A store may be empty";
/// rows 411 and 599; CA-1478).
final class CalculatorNoSizesToast extends CalculatorToast {
  /// The trade whose store is empty.
  final Trade trade;

  const CalculatorNoSizesToast(this.trade);

  @override
  List<Object?> get props => [trade];
}

/// "Length must be more than zero" / "This length has no footing, fence or
/// count. Tap a chip to change a number, or press C to start a new
/// entry.": the Footng, Fence or Qty@OC key on a length of zero or less
/// (Section 21.3, "Keys that must also answer"; rows 407 and 466; CA-1582).
final class CalculatorLengthMoreThanZeroToast extends CalculatorToast {
  /// Creates the Alert of a length of zero or less.
  const CalculatorLengthMoreThanZeroToast();

  @override
  List<Object?> get props => const [];
}

/// "Volume must be more than zero" / "This volume has no weight. Tap a
/// chip to change a number, or press C to start a new entry.": the Weight
/// or Cost key on a volume of zero or less (Section 21.3; row 407;
/// CA-1582).
final class CalculatorVolumeMoreThanZeroToast extends CalculatorToast {
  /// Creates the Alert of a volume of zero or less.
  const CalculatorVolumeMoreThanZeroToast();

  @override
  List<Object?> get props => const [];
}

/// "{Key} needs a length", "an area" or "a volume" (decision tree row 623):
/// a Materials key refused because the display shows another kind of value
/// or nothing. The body names [amount] with its kind, when there is one,
/// then the fix: "5lbs is a weight. Type a Length first, such as Length
/// 75ft." After ÷ 0 the body says how to go on: "Press C to start again.
/// Then type a Length, such as Length 75ft." (row 649).
final class CalculatorMaterialsKeyNeedsToast extends CalculatorToast {
  /// The key refused, with the kind it takes.
  final MaterialsKey key;

  /// The value on the display, read for its kind; `null` on an empty
  /// screen.
  final Quantity? amount;

  /// [amount] as the display writes it ("5lbs"); `null` on an empty screen.
  final String? amountText;

  /// Whether the display shows the divisor a ÷ 0 reopened (row 649).
  final bool afterDivisionByZero;

  /// The Alert for [key] on [amount], on an empty screen, or
  /// [afterDivisionByZero].
  const CalculatorMaterialsKeyNeedsToast({
    required this.key,
    this.amount,
    this.amountText,
    this.afterDivisionByZero = false,
  });

  @override
  List<Object?> get props => [key, amount, amountText, afterDivisionByZero];
}

/// "Calculation can't be processed" over one body built from the user's
/// own values (Section 5.3; decision tree row 598): "78lbs is a weight and
/// 12ft is a length. Tap 12ft to change it." — [left] is the running result
/// the step started from, [right] the value it tried to join, and the body
/// says how a value with no unit stands beside one with a unit ("1ft has a
/// unit and 2 has none."). The ending is "Press ⌫ to change [right]." for
/// a bracket that cannot close, which stays open (( 6 Feet + 2 Lbs then
/// [( )]; row 294), and "Tap [right] to change it." for the Dimension Error
/// chip a key landed (78 Lbs ÷ 12 Feet =; row 298). A unit key refused
/// inside a chip edit (row 416) ends "Press ⌫ to change [editedText].", and
/// when the edit breaks a later step the body says where [left] comes from
/// ([leftSource]): "6lbs × 2 is 12lbs, a weight. 3ft is a length."
final class CalculatorIncompatibleKindsToast extends CalculatorToast {
  /// The running result the step started from, read for its kind.
  final Quantity left;

  /// [left] as the Alert writes it: a typed value as the tape writes it, a
  /// worked-out one without a 0in part ("8ft", not "8ft 0in").
  final String leftText;

  /// The value the step tried to join, read for its kind.
  final Quantity right;

  /// [right] as the tape writes it, the chip the Alert asks to change.
  final String rightText;

  /// Whether the clash is inside a bracket that stays open, so ⌫ changes
  /// [right]; else the error chip is on the tape and a tap on [right]
  /// reopens it.
  final bool insideABracket;

  /// The reopened chip a unit key was refused on, as the key would have
  /// written it (5lbs), when the clash comes from a chip edit; `null`
  /// otherwise.
  final String? editedText;

  /// The chips [left] is worked out from, as the tape writes them ("6lbs ×
  /// 2"), when a chip edit breaks a later step; `null` otherwise.
  final String? leftSource;

  /// The Alert for a step that could not join [left] and [right].
  const CalculatorIncompatibleKindsToast({
    required this.left,
    required this.leftText,
    required this.right,
    required this.rightText,
    required this.insideABracket,
    this.editedText,
    this.leftSource,
  });

  @override
  List<Object?> get props => [
    left,
    leftText,
    right,
    rightText,
    insideABracket,
    editedText,
    leftSource,
  ];
}

/// A bare value refused its raise beside the named sizes on the tape
/// (decision tree rows 585, 586 and 619; CA-1581). The title names the unit
/// key: "Last Inch press did nothing". Beside two or more sizes the body
/// reads "Length 20in and Height 9in already make an area. 50 stays 50in."
/// (row 585) when Length, Width and Height hold two of them, and otherwise
/// "Rise 3in and Run 4in do not go with 2in². Press × to multiply." Beside
/// one size other than Height it reads "Length 3in does not go with 2in². 2
/// stays 2in. Press × to multiply." (row 619, Cases 1 and 3). A volume next to Height alone reads "Height 9in goes with 50in²,
/// not 50in³. Press = for the volume." (row 619, Case 2).
final class CalculatorBesideNamedSizesToast extends CalculatorToast {
  /// The unit key that was pressed again.
  final Unit unit;

  /// Whether the refused press would have made a volume next to Height
  /// alone (row 619, Case 2), not an area.
  final bool raisesToAVolume;

  /// Whether [sizeKeys] make an area two by two — Length, Width and Height
  /// do (row 585) — where Rise and Run, or Length and Diag, do not.
  final bool sizesMakeAnArea;

  /// The ids of the named sizes the Alert names, in tape order: the sides
  /// alone when [sizesMakeAnArea], else every named size on the tape.
  final List<String> sizeKeys;

  /// The named sizes as the tape writes them ("20in"), in the same order.
  final List<String> sizeValues;

  /// The number of the bare value without its unit ("50").
  final String number;

  /// The bare value as the value row shows it ("50in").
  final String value;

  /// The Alert for [unit] pressed again on the bare value [value].
  const CalculatorBesideNamedSizesToast({
    required this.unit,
    required this.sizeKeys,
    required this.sizeValues,
    required this.number,
    required this.value,
    this.raisesToAVolume = false,
    this.sizesMakeAnArea = false,
  });

  @override
  List<Object?> get props => [
    unit,
    sizeKeys,
    sizeValues,
    number,
    value,
    raisesToAVolume,
    sizesMakeAnArea,
  ];
}

/// "Last Length press did nothing" / "Only Height goes with 2in². Press
/// Height for a volume, or press × to multiply.": a named size other than
/// Height — Length, Width, Rise, Run, Radius, Diameter or Diag — pressed
/// while the tape holds a typed area on its own (decision tree rows 597 and
/// 619, Case 3; rule 4.5). The area stays with its strip offers.
final class CalculatorOnlyHeightGoesWithAnAreaToast extends CalculatorToast {
  /// The id of the key that did nothing ("Length").
  final String key;

  /// The typed area as the tape writes it ("2in²").
  final String area;

  /// The Alert for [key] pressed beside the typed [area].
  const CalculatorOnlyHeightGoesWithAnAreaToast({
    required this.key,
    required this.area,
  });

  @override
  List<Object?> get props => [key, area];
}

/// "Last Length press did nothing" / "Height 9in and 50in² already make a
/// volume. Press = for 450in³.": a named size other than Height pressed
/// while the tape holds a typed area and Height, in either order (review of
/// #1160, 18 December 2026). Without Height the Alert is
/// [CalculatorOnlyHeightGoesWithAnAreaToast].
final class CalculatorAreaAndHeightMakeAVolumeToast extends CalculatorToast {
  /// The id of the key that did nothing ("Length").
  final String key;

  /// The Height as the tape writes it ("9in").
  final String height;

  /// The typed area as the tape writes it ("50in²").
  final String area;

  /// The volume the two make ("450in³").
  final String volume;

  /// The Alert for [key] pressed beside [area] and [height], which make
  /// [volume].
  const CalculatorAreaAndHeightMakeAVolumeToast({
    required this.key,
    required this.height,
    required this.area,
    required this.volume,
  });

  @override
  List<Object?> get props => [key, height, area, volume];
}

/// "Last Length press did nothing" / "Length does not go with 2in². Press ×
/// to multiply, or C to start again.": a named size other than Height pressed
/// while the tape holds a typed area, Height and something else, a step or a
/// second area, so Height is taken and the two make no volume alone (review
/// of #1160, 24 December 2026).
final class CalculatorSizeDoesNotGoWithAnAreaToast extends CalculatorToast {
  /// The id of the key that did nothing ("Length").
  final String key;

  /// The typed area as the tape writes it ("2in²").
  final String area;

  /// The Alert for [key] pressed beside the typed [area] and Height.
  const CalculatorSizeDoesNotGoWithAnAreaToast({
    required this.key,
    required this.area,
  });

  @override
  List<Object?> get props => [key, area];
}

/// "Last Length press did nothing" / "Length does not go with 2in³. To use
/// Length, press C first.": a named size pressed while the tape holds a
/// volume on its own (rule 4.5; review of #1160, 24 December 2026). After
/// Height on a typed volume the body is "Height goes with 50in², not 50in³.
/// Press ⌫ for 50in², then press Height."
final class CalculatorSizeDoesNotGoWithAVolumeToast extends CalculatorToast {
  /// The id of the key that did nothing ("Length").
  final String key;

  /// The volume as the tape writes it ("2in³").
  final String volume;

  /// The area one ⌫ makes of [volume] ("2in²"), given when [key] is Height
  /// and ⌫ leaves an area it goes with; else `null`.
  final String? area;

  /// The Alert for [key] pressed beside [volume].
  const CalculatorSizeDoesNotGoWithAVolumeToast({
    required this.key,
    required this.volume,
    this.area,
  });

  @override
  List<Object?> get props => [key, volume, area];
}

/// "`<number>` has no unit yet" / "Press Inch for 12ft 5in. Or press ⌫,
/// then + or ×.": a key that cannot close a part still being typed (12ft 5
/// then Feet, an operator, a function, trig, D:M:S or bracket key) is
/// refused and the part stays (rule 4.5; Section 6; tree rows 101, 337 and
/// 547). "or =" only under a dimension key with an inch part under 12.
/// = on a part of a foot or more, which only the Inch key closes, is told
/// the same title with only the unit key: "55 has no unit yet" / "Press
/// Inch for 12ft 55in." (row 77, words of 1 December 2026).
final class CalculatorPartHasNoUnitYetToast extends CalculatorToast {
  /// The part as typed, without a unit ("5", "50", "5.5").
  final String number;

  /// The compound as the part's unit key would close it, no carry applied
  /// ("12ft 5in", "9ft 50in", "1m 5cm").
  final String value;

  /// The unit key the part waits for.
  final Unit unit;

  /// Whether = closes the part too: a named size whose inch part fits
  /// under a foot.
  final bool offersEquals;

  /// Whether the key refused was =, on a part too large for = to close.
  final bool refusedEquals;

  /// The Alert for the part [number] that waits for [unit].
  const CalculatorPartHasNoUnitYetToast({
    required this.number,
    required this.value,
    required this.unit,
    required this.offersEquals,
    this.refusedEquals = false,
  });

  @override
  List<Object?> get props => [number, value, unit, offersEquals, refusedEquals];
}

/// "1/2 has no unit yet" / "Press Inch for 5ft 1/2in. Or press ⌫ until the
/// 1/2 is gone.": an operator, = or any other key that would leave the chip,
/// pressed on a fraction typed after feet (decision tree row 186; Section
/// 6). The fraction stays typed.
final class CalculatorFractionHasNoUnitYetToast extends CalculatorToast {
  /// The fraction as typed ("1/2").
  final String fraction;

  /// The compound the Inch key would make ("5ft 1/2in").
  final String value;

  /// The Alert for the [fraction] that waits for the Inch key.
  const CalculatorFractionHasNoUnitYetToast({
    required this.fraction,
    required this.value,
  });

  @override
  List<Object?> get props => [fraction, value];
}

/// A weight key ("Can't add a weight here"), or a metric key after feet or
/// yards ("Can't append meters here"), on a part waiting for its unit.
final class CalculatorPartRefusesUnitToast extends CalculatorToast {
  /// The unit key that was pressed.
  final Unit refusedUnit;

  /// The value as typed ("12ft 5").
  final String typed;

  /// The compound the part's own unit key would make ("12ft 5in").
  final String value;

  /// The unit key the part waits for.
  final Unit unit;

  /// The Alert for [refusedUnit] pressed on a part that waits for [unit].
  const CalculatorPartRefusesUnitToast({
    required this.refusedUnit,
    required this.typed,
    required this.value,
    required this.unit,
  });

  @override
  List<Object?> get props => [refusedUnit, typed, value, unit];
}

/// "Last Lbs press did nothing" / "18ft is a length, so 8 needs Inch. Press
/// Inch for 18ft 8in.": Lbs, kg, a ton key or Bd Ft on a part waiting for its
/// unit under a key that takes lengths (Width 18ft 8; decision tree row 620).
final class CalculatorPartNeedsItsLengthUnitToast extends CalculatorToast {
  /// The unit key that was pressed.
  final Unit refusedUnit;

  /// The finished length typed before the part ("18ft").
  final String finished;

  /// The part as typed, without a unit ("8").
  final String number;

  /// The compound the part's own unit key would make ("18ft 8in").
  final String value;

  /// The unit key the part waits for.
  final Unit unit;

  /// The Alert for [refusedUnit] pressed on the part [number] after the
  /// length [finished].
  const CalculatorPartNeedsItsLengthUnitToast({
    required this.refusedUnit,
    required this.finished,
    required this.number,
    required this.value,
    required this.unit,
  });

  @override
  List<Object?> get props => [refusedUnit, finished, number, value, unit];
}

/// "Last Feet press did nothing" / "Sides is a count. 6 means 6 sides. For
/// the size, press Diameter.": a unit key under Sides, which takes a count
/// (decision tree row 595; Section 3, "Takes: A count"). With Diameter or
/// Radius already on the tape the body reads "Sides is a count. 6 means 6
/// sides, with no unit. Press = for the answer." The count stays typed.
final class CalculatorSidesTakesACountToast extends CalculatorToast {
  /// The unit key that was pressed.
  final Unit unit;

  /// The count as typed ("6").
  final String count;

  /// Whether Diameter or Radius is already on the tape, so = answers.
  final bool hasItsSize;

  /// The Alert for [unit] pressed on the count [count] under Sides.
  const CalculatorSidesTakesACountToast({
    required this.unit,
    required this.count,
    required this.hasItsSize,
  });

  @override
  List<Object?> get props => [unit, count, hasItsSize];
}

/// "Not saved to history" / "{name} is not in history. Write it down if you
/// need it.": history refused the tape a key after a result, C, ✕ or leaving
/// the page banked. The Alert carries no Undo, since no card shows, and the
/// next key closes it (CA-1555; decision tree row 600, case A).
final class CalculatorNotSavedToHistoryToast extends CalculatorHistoryToast {
  /// What the "Saved to history" card would have called the tape.
  final CalculatorTapeName name;

  /// The Alert over the tape [name].
  const CalculatorNotSavedToHistoryToast(this.name);

  // TODO: [CA-1518] Say "Tap Last tape to bring back {name}." where the
  // "Last tape" link shows (row 606).
  // https://ripplearc.youtrack.cloud/issue/CA-1518

  @override
  List<Object?> get props => [name];
}

/// "Still in history" / "{name} is back on screen. It is also still in
/// history.": Undo brought the banked tape back and history refused to take
/// its session out, so the next bank of it makes a second entry, which is
/// allowed (CA-1555; decision tree row 600, case B).
final class CalculatorStillInHistoryToast extends CalculatorHistoryToast {
  /// What the "Saved to history" card called the tape.
  final CalculatorTapeName name;

  /// The Alert over the tape [name].
  const CalculatorStillInHistoryToast(this.name);

  @override
  List<Object?> get props => [name];
}

/// What the history Alerts call a tape (decision tree row 600): the name the
/// "Saved to history" card shows, "Area 120ft²", or for a tape saved before
/// it was finished the whole tape as typed, "12 × 5 +".
final class CalculatorTapeName extends Equatable {
  /// The card of the tape, which names a tape that ends on a result or an
  /// error.
  final CalculatorSavedToHistoryToast card;

  /// The chips of the tape in order, which name a tape the card does not.
  final List<CalculatorTypedStep> steps;

  /// The name of the tape that has [card] and [steps].
  const CalculatorTapeName({required this.card, required this.steps});

  @override
  List<Object?> get props => [card, steps];
}

/// One chip of a tape as it was typed: the operator that leads it, the key
/// it stands under and its value.
final class CalculatorTypedStep extends Equatable {
  /// The operator in front of the chip, or `null`.
  final Operator? operator;

  /// The id of the key or the error the chip is named by, or `null`.
  final String? key;

  /// The value as typed, empty for a chip that still waits for its number.
  final String text;

  /// The step [operator] [key] [text].
  const CalculatorTypedStep({required this.text, this.operator, this.key});

  @override
  List<Object?> get props => [operator, key, text];
}

/// "Too large" / "A number cannot be above 19,999,999.99. Press ⌫ to change
/// a number, or C to start again.": a digit, or a unit key, that would take
/// a number past the limit (Section 5.1; decision tree rows 70, 74 and 149).
/// The number stays as typed, in the unit it had.
final class CalculatorTooLargeToast extends CalculatorToast {
  /// The Alert for a number that cannot grow past the limit.
  const CalculatorTooLargeToast();

  @override
  List<Object?> get props => const [];
}

/// "A number can have up to 15 digits" / "Press an operator or a unit key,
/// or ⌫ to change the number.": a sixteenth digit (Section 5.1; decision
/// tree rows 132 and 136).
final class CalculatorTooManyDigitsToast extends CalculatorToast {
  /// The Alert for a digit past the fifteenth.
  const CalculatorTooManyDigitsToast();

  @override
  List<Object?> get props => const [];
}

/// "Over 19,999,999.99" / "Press ⌫ to change the numbers in the bracket.":
/// a key pressed in a bracket whose inside is above the limit (Section 5.3;
/// decision tree row 46). A function, trig or D:M:S key is named instead:
/// "Last SIN press did nothing" / "The bracket is over 19,999,999.99. Press
/// ⌫ to change the numbers in it." (row 616). A bracket past the limit on the
/// side below zero reads "Below -19,999,999.99" and "The bracket is below
/// -19,999,999.99." instead (row 734).
final class CalculatorBracketTooLargeToast extends CalculatorToast {
  /// The id of the function, trig or D:M:S key that was pressed, or `null`
  /// for any other key.
  final String? key;

  /// Whether the inside is below -19,999,999.99, not above 19,999,999.99.
  final bool isBelow;

  /// The Alert for [key] pressed in a bracket past the limit.
  const CalculatorBracketTooLargeToast({this.key, this.isBelow = false});

  @override
  List<Object?> get props => [key, isBelow];
}
