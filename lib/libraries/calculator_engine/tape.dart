import 'package:construculator/libraries/calculator_engine/angle_memory.dart';
import 'package:construculator/libraries/calculator_engine/chain_arithmetic.dart';
import 'package:construculator/libraries/calculator_engine/chain_evaluator.dart';
import 'package:construculator/libraries/calculator_engine/cost.dart';
import 'package:construculator/libraries/calculator_engine/deterministic_rules.dart';
import 'package:construculator/libraries/calculator_engine/entry_buffer.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/chip.dart';
import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/read_as_offer.dart';
import 'package:construculator/libraries/calculator_engine/models/token.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:construculator/libraries/calculator_engine/quantity_formatter.dart';
import 'package:construculator/libraries/calculator_engine/quantity_parser.dart';
import 'package:construculator/libraries/calculator_engine/trades.dart';
import 'package:construculator/libraries/calculator_engine/trig.dart';
import 'package:construculator/libraries/calculator_engine/unit_ladder.dart';
import 'package:equatable/equatable.dart';

/// The function keys whose number is complete without a unit (Section 5.1:
/// "A bare number under a key that takes a plain number … is complete"), by
/// the id a [ValueChip.key] carries. The one list the screen and the tests
/// read to pass [Tape.pressFunctionKey] its `keyWantsUnit` and
/// `readsDegrees` and [Tape.pressUnit] its `takesAGrade`.
abstract final class PlainNumberKeys {
  /// A bare number under Pitch is degrees (rule 4.10).
  static const String pitch = 'Pitch';

  /// A bare number under Slope is a percent grade (rule 4.10).
  static const String slope = 'Slope';

  /// Sides takes a count.
  static const String sides = 'Sides';

  /// Every key that takes a plain number.
  static const Set<String> all = {pitch, slope, sides};
}

/// The function keys that take a length and nothing else (Section 3,
/// "Takes: A length"): a weight or an angle under them is refused, and a
/// unit pressed twice under them never raises to an area ([Tape.pressUnit],
/// `holdsLengthOnly`). Pitch, Slope and Sides take a plain number instead
/// ([PlainNumberKeys]), and the materials keys take an area or a volume.
abstract final class LengthOnlyKeys {
  /// Every key that takes a length only.
  static const Set<String> all = {
    'Width',
    'Length',
    'Height',
    'Run',
    'Rise',
    'Diag',
    'Diameter',
    'Radius',
    'Chord',
    'Qty@OC',
  };
}

/// The Materials keys whose refusals the tape reads before the key does its
/// job (Section 3.3): Footng, Fence and Qty@OC take a length, Weight a
/// volume, Cost the value on screen, and Msnry and Drywal an area. What
/// each reads, and what refuses it, is [Tape.pressMaterialsKey]'s.
enum MaterialsKey {
  /// Footng: concrete for a length at each stored cross-section.
  footing(Dimension.length),

  /// Fence: posts and rails along a length at the stored spacing.
  fence(Dimension.length),

  /// Qty@OC: members along a span at each stored spacing.
  quantityAtSpacing(Dimension.length),

  /// Weight: the volume on screen through a named density.
  weight(Dimension.volume),

  /// Cost: the value on screen, an area or a volume, at its stored rate.
  /// What it takes is the cost rule's (E1, CA-1067), so the tape refuses
  /// no value for its kind here.
  cost(null),

  /// Msnry: blocks or bricks over an area, read as [Tape.pressTradeKey]
  /// reads it for [Trade.masonry].
  masonry(Dimension.area),

  /// Drywal: sheets over an area, read as [Tape.pressTradeKey] reads it.
  drywall(Dimension.area);

  /// The kind of value the key takes, which "{Key} needs a length", "an
  /// area" or "a volume" names when the display shows another kind or
  /// nothing (decision tree row 623); `null` for a key whose kinds are not
  /// decided here.
  final Dimension? takes;

  /// A Materials key that takes [takes].
  const MaterialsKey(this.takes);
}

/// Why a key could not apply to the tape as a whole (Section 5.1). Refusals
/// of the number being typed are [EntryRefusal]s and of a finished value
/// [UnitKeyRefusal]s; these are the ones only the tape can see.
enum TapeRefusal {
  /// A unit key with nothing typed: on an empty or sealed tape, or on a
  /// chip ⌫ emptied, whether typed fresh or reopened by a tap ("Type a
  /// number first"; Section 5.1; decision tree row 162).
  typeANumberFirst,

  /// A unit key with nothing typed while a result with no unit (Calc 156)
  /// ends the tape, or a result sits earlier on it ("Units apply while
  /// typing"; the result's conversions are already on the strip). A result
  /// with a unit converts in place instead (Appendix D).
  unitsApplyWhileTyping,

  /// Any key that would leave the active chip while it holds a compound
  /// left open (18ft 8) or a fraction without a unit (7/16) ("Finish this
  /// value first"). A single bare number seals as a scalar instead.
  finishThisValueFirst,

  /// = on a compound whose inch part is a foot or more (12ft 55 then =):
  /// "55 has no unit yet" / "Press Inch for 12ft 55in." — = closes an
  /// inch part under 12 as inches, and leaves one of 12 or more as typed,
  /// since only the Inch key carries it up, to 16ft 7in (Section 6;
  /// decision tree rows 77 and 79; team decision R21).
  partTooLargeToClose,

  /// [/] with no chip being typed.
  nothingBeingTyped,

  /// ⌫ on an empty tape.
  nothingToDelete,

  /// ⌫ on an emptied chip that an error chip follows, or on the emptied
  /// first value of a chain that a chip an operator leads follows (rule
  /// 4.8, "Deleting the first value of a chain"): the empty chip "…" stays
  /// and the red Alert says "Type a new first value, or press C to start
  /// again." A chain starts at any chip with no operator, the first chip
  /// and one right after a Calc included, so the step after it never joins
  /// the chain or the Calc before it; a named value that follows with no
  /// operator (Length then Width) lets ⌫ remove the emptied chip. Every
  /// other key that would leave that empty chip (an operator, =, a function
  /// key, a tap) gets the same words (decision tree row 581).
  typeANewFirstValue,

  /// A chip tapped while ÷ still waits for its divisor (5 ÷ 0 =, then a tap
  /// on 5; 10 ÷, then a tap on 10; decision tree row 554), or an operator key
  /// on the empty divisor
  /// of a reopened ÷ chip (10 ÷ 4 =, tap ÷4, ⌫, then +): "Type a divisor
  /// first". On a fresh tape the body offers + to change the ÷; inside an
  /// edit, where every operator key is refused, it offers a number or ⌫
  /// (product decisions of 13 and 14 November 2026). The ÷ stays.
  typeADivisorFirst,

  /// ( while a chip is reopened for edit, filled or emptied (2 + 3 × 4 =,
  /// tap +3, then the bracket key): the edit stays open with its value and
  /// the red Alert names the key to press next (product decision of 13
  /// November 2026).
  noBracketInsideAnEdit,

  /// = while a step whose left value an edit removed stays on the tape
  /// (5 ÷ 8 = [ACOS] × 2 =, 5 edited to 9: the Arccosine and its Calc go,
  /// the ×2 stays with nothing to its left): nothing lands and the red Alert
  /// names the fix, ⌫ on the step. Editing the value back does not clear
  /// it, because the removed chip does not come back on its own (Section
  /// 5.5; product decision of 13 November 2026). A named answer or a trig answer
  /// that goes leaves such a step; a Calc that goes leaves its chain's
  /// value in place, so the step after it goes on from that value, as
  /// ( 2 + 3 ) = × 4 retyped as (5) reads (5) | ×4 | Calc 20 (Section 7).
  stepLostItsValue,

  /// An operator with no value before it ("Type a value first").
  typeAValueFirst,

  /// Any unit on a number under Slope, which takes a % grade (rule 4.10;
  /// Section 5.4, "A slope is a % grade, not a length": "[Slope] takes a
  /// bare number — 7 means a 7% grade"): Slope 6 [Feet] or [Lbs] would
  /// read 6ft or 6lbs, so the unit is refused and the 6 stays typed.
  slopeTakesAGrade,

  /// Any unit on a number under Sides, which takes a count (Section 3,
  /// "Takes: A count"): Sides 6 [Feet] would read 6ft, and a second press
  /// 6ft², so the unit is refused and the 6 stays typed.
  sidesTakesACount,

  /// A trig key or the D:M:S key on a count typed under Sides: "Sides is a
  /// count, not an angle." (Section 5.4). Sides 12 [SIN], [ASIN] or [D:M:S]
  /// opens no trig chip and the 12 stays typed.
  sidesIsNotAnAngle,

  /// A trig key on a value with a unit (38ft [SIN], 12ft ÷ 2 [ATAN]): "Sine
  /// needs a plain angle, not a length", "Arctangent needs a ratio, not a
  /// length" (Section 5.4). The caller names the function and the value
  /// from the tape.
  trigNeedsAPlainAngle,

  /// A unit key on the number of a trig chip ([SIN] 38 [Feet]): "Sine takes
  /// an angle, not a length", "Arcsine takes a ratio, not a length"
  /// (Section 5.4); the number stays bare.
  trigTakesAnAngle,

  /// The D:M:S key on a value with a unit (38ft [D:M:S], 18ft 8 [D:M:S]):
  /// "D:M:S is an angle format, not a length" (Section 5.4); nothing
  /// changes. The caller names the value from the tape.
  dmsNeedsAPlainAngle,

  /// ASIN or ACOS on a ratio beyond ±1 (2 [ASIN]): "Arcsine needs a ratio
  /// between −1 and 1 — 2 isn't one" (Section 5.4, "Ratio out of range");
  /// nothing lands and the number stays as typed. An inverse key on an
  /// angle still being typed under its key (Pitch 30°) or on an angle
  /// reached by a division is refused the same way (rule 4.11). The caller
  /// names the function and the value.
  ratioOutOfRange,

  /// [TAN] on an odd quarter turn (90 [TAN], 270 [TAN]): "The tangent of
  /// 90° is undefined" (Section 5.4); nothing lands and the number keeps
  /// no degree badge. The caller names the angle the user typed.
  tangentUndefined,

  /// An operator, =, a function key or the bracket key on a trig chip whose
  /// function has no value at its angle (Tangent 90°): "Tangent can't
  /// answer that" (Section 5.4); the digits are never used in its place.
  /// Also a trig key after a number too long to be an angle (309 digits and
  /// more read as infinity), for any of the three functions. A key that
  /// would close an edit of such a chip is refused the same way unless a
  /// step after the chip leans on its answer, which the edit then removes
  /// and names (Section 5.5, "Arcsine removed").
  trigCannotAnswer,

  /// = with no operator to apply and no value waiting for one ("Nothing to
  /// compute yet"); the strip's top suggestion, if any, is the caller's to
  /// land instead. After an error chip the prototype stays quiet (rule
  /// 4.12): [Tape.endsWithError] tells the caller when to.
  nothingToCompute,

  /// = on an operator still waiting for its number (20ft + =), also when
  /// [( )] or = would close a bracket on it (( 12 × =, 2 + (3 × then
  /// [( )]): "Type a number first", "Type the number after ×, then press
  /// =." (Section 7; decision tree rows 108 and 115; rule 4.12, a key is
  /// never silently dead). The operator stays, an open bracket stays open
  /// with it, and no Calc or strip answer lands over it. The caller names
  /// the operator from the tape.
  operatorNeedsANumber,

  /// [( )] closing a bracket on an operator still waiting for its number
  /// (2 + (3 × then [( )]): "Type a number first", "Type the number after
  /// ×, then press ( )." (decision tree row 154; Section 7). The operator
  /// stays and the bracket stays open. The caller names the operator from
  /// the tape.
  bracketNeedsANumber,

  /// A strip chip tapped while an operator waits for its number (12ft ×
  /// 10ft ×, then a tap on Area): "Type a number first" / "Type the number
  /// after ×, or press ⌫." (Section 5.1, row "Type a number first"; rule
  /// 4.12). The operator stays, and the chip stays in the strip. The
  /// caller names the operator from the tape.
  answerNeedsANumber,

  /// % on an operator still waiting for its number (12 + then %): "Type a
  /// number first", "Type the number after +, then press %." (rule 4.12).
  /// The caller names the operator from the tape.
  percentNeedsANumber,

  /// % on a number no operator leads, as ( 12 then %: "% needs an operator
  /// first" (rule 4.12; Section 7, "Percent"). A percent is a percent of
  /// the total before it, or a number ÷ 100 under × or ÷.
  percentNeedsAnOperator,

  /// A second % on a percent, or a key that would type into one (a digit,
  /// a point, D:M:S, a fraction, a function or trig key): "Already a
  /// percent" (rule 4.12; 200 × 10 % then %). 50 + 10 % + 10 % works,
  /// since the + starts a new number.
  alreadyAPercent,

  /// A unit key on a percent (50 + 10 % then Feet): "That number is a
  /// percent" (rule 4.12). The total keeps its unit; the percent has none.
  percentTakesNoUnit,

  /// % on a number with a unit, or an angle (5 Feet + 10 Feet then %): "A
  /// percent has no unit" (rule 4.12).
  percentHasNoUnit,

  /// % on a closed bracket a ÷ leads that is worth 0 (5 ÷ ( 2 − 2 ) then
  /// %): "Cannot divide by zero" (rule 4.12; Section 5, "Division by
  /// zero"). The caller names the bracket from the tape.
  percentDividesByZero,

  /// = straight after a result chip (Area = =): "Result already shown",
  /// "Tap a chip, or press an operator to keep going." (rule 2.15 and the
  /// 21.3 row; owner decision of 18 November 2026).
  /// Nothing lands; a strip chip tapped still lands its answer.
  resultAlreadyShown,

  /// A digit straight after a closed bracket ("Add an operator first"): it
  /// would join the group's value and the bracket would vanish (Section 5.1).
  /// So is one after a closed fraction or a converted length in an open
  /// bracket or a reopened chip ([Tape.typeDigit]).
  /// A trig key there works on the group when the bracket starts the tape,
  /// and is refused with [pressEqualsFirst] when the bracket follows an
  /// operator ([Tape.pressTrigKey]).
  addAnOperatorFirst,

  /// A trig key straight after a closed bracket that follows an operator
  /// (2 + (3) [ATAN]): "Press = first" / "Then press ATAN for the angle of
  /// the whole tape." for an inverse key, "Then press SIN on the whole
  /// tape." for a forward key, the body naming the key pressed (Section 7,
  /// "After a closed bracket"; product manager, 15 November 2026). Nothing
  /// is added and the tape stays as it was: an answer on the group alone
  /// would drop the 2 + from the total with no message, and a wrong angle
  /// that looks right is worse than one more press of =.
  pressEqualsFirst,

  /// A unit key straight after a closed bracket ("A group cannot take a
  /// unit yet").
  groupCannotTakeUnit,

  /// A function key while a bracket is open ("Brackets hold plain
  /// arithmetic").
  bracketsHoldPlainArithmetic,

  /// [( )] on an empty named chip (Length then ( )): a bracket holds
  /// numbers, units, fractions and operators only (Appendix D).
  bracketCannotTakeName,

  /// ( by a path other than the [( )] key while a bracket is open ("One
  /// bracket at a time").
  oneBracketAtATime,

  /// [( )] to close with nothing open.
  noBracketToClose,

  /// A digit, [/], a unit key, an operator, = or [( )] while the inside of
  /// the open bracket ends with the Too large chip (the red Alert "Over
  /// 19,999,999.99" / "Press ⌫ to change the numbers in the bracket.";
  /// Section 5.3, "An error inside a bracket", doc edit #83; rule 4.12:
  /// inside an open bracket a digit after Too large does not start a clean
  /// tape). ⌫ repairs the inside. A function key, a trig key or D:M:S is
  /// refused with it too, before [bracketsHoldPlainArithmetic], as soon as a
  /// step inside is above the limit, the chip landed or not (Section 5.1,
  /// "Too large"; decision tree row 616). [( )] and = are refused with it
  /// before [operatorNeedsANumber] when the bracket ends on an operator
  /// (row 742). Below zero the words are "Below -19,999,999.99"
  /// ([Tape.openBracketIsBelowTheLimit]; row 734).
  bracketHoldsTooLarge,

  /// The D:M:S key on a pitch answer, in any of its three spellings
  /// (Pitch-rise per 12in run 6in/12in, Pitch-degrees 26.57°, Pitch-grade
  /// 50%): nothing changes, and the strip note reads "Pitch has no D:M:S.
  /// Press Pitch for other readings." until the next key (Section 8; 1.8).
  /// D:M:S is not a pitch reading; the Pitch key cycles the three that are.
  pitchHasNoDms,

  /// A negative remembered angle tapped into Pitch (rule 4.16; decision tree
  /// rows 263 and 428): Pitch keeps its old value, and the strip note says
  /// "A pitch must be 0° or more. Edit the Pitch chip." (1.8). A forward
  /// trig key takes the same angle.
  pitchNeedsAnAngleOfZeroOrMore,

  /// A remembered angle of 90° or more tapped into Pitch: Pitch keeps its
  /// old value, and the strip note says a pitch must be under 90° (Section
  /// 1.8, "A pitch has to be under 90°"). A forward trig key takes the
  /// same angle.
  pitchNeedsAnAngleUnderARightAngle,

  /// The Read-as pill tapped while the tape offers no other reading; the
  /// pill shows only while [Tape.readAsOffer] has one.
  nothingToReInput,

  /// A remembered angle tapped with no empty chip under a key that takes
  /// an angle to type it into; the memory chip shows only then (rule 4.16).
  noChipToRecallInto,

  /// The "Pitch written as" pill tapped while the tape does not end on a
  /// pitch answer; the pill shows only under one (Section 8).
  noPitchToCycle,

  /// A tap on a chip that is not an input chip: a result is read, not
  /// edited (Section 1.1: "Tap an input chip to edit it; long-press a
  /// result chip to see where it came from"), an error chip is repaired
  /// with ⌫ (rule 4.12), and a tap off the tape names no chip.
  chipCannotBeEdited,

  /// The Drywal or Msnry key on an area of zero or less ("Area must be
  /// more than zero" / "This area has no count…"; Section 21.3, "Keys that
  /// must also answer"; decision tree rows 457, 458 and 460): the display
  /// keeps the area and the chip keeps its name.
  areaMustBeMoreThanZero,

  /// The Drywal key on an area while the sheet-size store holds no size
  /// ("No sheet sizes" / "Drag the keypad down and tap + Add size.";
  /// Section 1.4: "A store may be empty"; decision tree row 411).
  noSheetSizes,

  /// The Msnry key on an area while the masonry store holds no size ("No
  /// block or brick sizes", the same pattern; Section 1.4; row 599).
  noPieceSizes,

  /// The Footng, Fence or Qty@OC key on a length of zero or less ("Length
  /// must be more than zero" / "This length has no footing, fence or
  /// count…"; Section 21.3; decision tree rows 407 and 466): the display
  /// keeps the length.
  lengthMustBeMoreThanZero,

  /// The Weight or Cost key on a volume of zero or less ("Volume must be
  /// more than zero" / "This volume has no weight…"; Section 21.3; row
  /// 407): the display keeps the volume.
  volumeMustBeMoreThanZero,

  /// A unit key pressed again on a bare value while the tape holds named
  /// sizes it would sit beside (Length 20in Height 9in 50in then Inch;
  /// Length 3in 2in then Inch): a typed area never sits beside named
  /// sizes, so the press is refused and the value keeps its single unit,
  /// still a chip of its own ("Last Inch press did nothing" / "Length 20in
  /// and Height 9in already make an area. 50 stays 50in."; decision tree
  /// row 585, which replaces rule 4.5's "2in² next to Length 3in does
  /// nothing"). Beside one size other than Height the body reads "Length
  /// 3in does not go with 2in². 2 stays 2in. Press × to multiply." (row
  /// 619, Cases 1 and 3). Beside two sizes that make no area it reads "Rise
  /// 3in and Run 4in do not go with 2in². Press × to multiply." (review of
  /// 18 December 2026). Next to Height alone the area is accepted, since
  /// the two make a volume (row 586). A value an operator leads is
  /// multiplied, not raised beside the sizes, so it is not refused. A value
  /// reopened by a tap is refused as a fresh one is (review of 24 December
  /// 2026).
  areaBesideNamedSizes,

  /// A unit key pressed a third time on a typed area next to Height alone
  /// (Height 9in 50in² then Inch): Height goes with an area only, so the
  /// press is refused and the area stays ("Last Inch press did nothing" /
  /// "Height 9in goes with 50in², not 50in³. Press = for the volume.";
  /// decision tree row 619, Case 2, which narrows row 586 to an area).
  volumeBesideHeight,

  /// Length, Width, Rise, Run, Radius, Diameter or Diag pressed while the
  /// tape holds a typed area on its own ([typedAreaOnItsOwn]; 2in² then
  /// Length): only Height goes with a typed area, so the key is refused at
  /// once and the area stays with its strip offers ("Last Length press did
  /// nothing" / "Only Height goes with 2in². Press Height for a volume, or
  /// press × to multiply."; decision tree row 597, rule 4.5; row 619, Case
  /// 3 names Rise, Run, Radius, Diameter and Diag as named sizes too). With
  /// Height already beside the area the body names the volume they make
  /// ([volumeWithHeight]): "Height 9in and 50in² already make a volume.
  /// Press = for 450in³." With Height and something else on the tape it
  /// reads "Length does not go with 2in². Press × to multiply, or C to start
  /// again." (review of 24 December 2026).
  onlyHeightGoesWithAnArea,

  /// A named size, Height too, pressed while the tape holds a volume on its
  /// own ([volumeOnItsOwn]; 2in³ then Length): no named size goes with a
  /// volume, so the key is refused and the volume stays ("Last Length press
  /// did nothing" / "Length does not go with 2in³. To use Length, press C
  /// first."; rule 4.5; review of 24 December 2026). After Height the body
  /// names the area one ⌫ away ([areaOneBackspaceAway]): "Height goes with
  /// 50in², not 50in³. Press ⌫ for 50in², then press Height."
  noSizeGoesWithAVolume,
}

/// Something the tape did that the user should be told about, though
/// nothing was refused (Section 5.1 "Empty brackets"; Section 5.6; Section
/// 6, a carried compound part).
enum TapeNotice {
  /// A unit key closed a part as large as the unit above it and carried it
  /// up: 18ft 13in reads 19ft 1in (Section 6; owner decision of 3 October
  /// 2026). The notice carries no text: the caller names both spellings
  /// from the tapes it holds, the typed one as the active chip's text before
  /// the key plus the key's unit (18ft 13 then [Inch]), the carried one as
  /// the active chip's text after it.
  carriedOver,

  /// A bracket was closed, or = pressed, with nothing between ( and ), so
  /// the bracket was removed and the value or operator before it is active
  /// again. ⌫ on an empty bracket removes it the same way but silently, as
  /// the prototype does.
  emptyBracketsRemoved,

  /// A bracket reopened by ⌫ was emptied and then closed, so the edit was
  /// cancelled and the group is back as it was (Section 7, "Editing a
  /// bracket"; Section 5, "The group had nothing inside it, so your change
  /// was cancelled"). = brings the group back the same way, and then lands
  /// the Calc.
  bracketEditCancelled,

  /// = closed what the active chip had left open, as every leaving key
  /// does — a fraction typed right after whole inches, read as inches
  /// (Section 6), or an angle's open field, sealed with its carry (rule
  /// 4.10) — but then found nothing to compute: the tape holds 7-1/2in, or
  /// 39°15'00" for 38 [D:M:S] 75, and the toast is the one for
  /// [TapeRefusal.nothingToCompute], in the prototype's order (close, then
  /// refuse). Also when = finished an edit of a tape with no result and
  /// found nothing to compute (12 [Feet], a tap on 12ft, then =): the edit
  /// is closed, and the notice tells the user why nothing landed (rule 4.8;
  /// decision tree row 644).
  entryClosedNothingToCompute,

  /// = finished an edit of a tape with no result while an operator still
  /// waits for its number behind the edited chip or bracket: the edit is
  /// closed, the operator waits again, and nothing can land before its
  /// number is typed (rule 4.8; decision tree row 611). The caller says that
  /// there is nothing to compute when the values before the operator are no
  /// calculation (12 [Feet] +, a tap on 12ft, then =; row 644), and asks for
  /// the number otherwise (5 + 12 +, a tap on 5, then =; row 108).
  editClosedOperatorNeedsANumber,

  /// A strip answer was tapped in an edit while an operator still waits for
  /// its number (Length 12ft Width 10ft ×, a tap on 12ft, then on Area): the
  /// edit is closed, and the answer does not land over the operator, which
  /// waits again (decision tree rows 415 and 611). The caller names the
  /// operator from the tape.
  editClosedAnswerNeedsANumber,

  /// An edit left a result with no valid answer, so that one result chip
  /// was removed and every other chip kept tracking (Section 5.5, "A result
  /// that can no longer be computed"); [TapeChanged.removed] names it.
  resultRemoved,

  /// A closed bracket was reopened in place, by a tap on its chip or by ⌫
  /// straight after ) (Section 7, "Editing a bracket"): the toast says how
  /// to close it, the first three times (Section 5.6, "Editing this group").
  editingThisGroup,

  /// The key that would close the open bracket found a step inside it above
  /// the limit: the Too large chip landed inside and the bracket stays open
  /// ("Over 19,999,999.99" / "Press ⌫ to change the numbers in the
  /// bracket."; Section 5.3, "An error inside a bracket"; decision tree row
  /// 46). The keys after it are refused with
  /// [TapeRefusal.bracketHoldsTooLarge], in the same words.
  bracketWentTooLarge,
}

/// What a key did to the tape.
sealed class TapeOutcome extends Equatable {
  const TapeOutcome();
}

/// The tape took the key.
final class TapeChanged extends TapeOutcome {
  /// The tape after the key.
  final Tape tape;

  /// What the user should be told, when the change is not what the key
  /// usually does.
  final TapeNotice? notice;

  /// The keys of the result chips an edit removed, in tape order, with
  /// [TapeNotice.resultRemoved]; empty otherwise. One edit can remove more
  /// than one result (Section 5.5: the message names both, or the first
  /// and how many more).
  final List<String> removed;

  const TapeChanged(this.tape, {this.notice, this.removed = const []});

  @override
  List<Object?> get props => [tape, notice, removed];
}

/// Closing a bracket was refused because its inside cannot be computed; the
/// bracket stays open with everything typed in it, and ⌫ repairs it
/// (Section 5.3, "An error inside a bracket"). A step inside above the
/// limit is not refused this way: the Too large error chip lands inside the
/// bracket instead, as it does outside one ([Tape.closeBracket]).
final class TapeBracketFailed extends TapeOutcome {
  /// The step that failed, with both operands for the toast.
  final ChainFailed failure;

  const TapeBracketFailed(this.failure);

  @override
  List<Object?> get props => [failure];
}

/// A unit key inside a chip edit was refused because the chip's chain would
/// fail (10ft + 2ft =, tap 10ft, ⌫ ⌫ ⌫, 5, then Lbs): the number stays, the
/// edit stays open, and the red Alert "Calculation can't be processed"
/// names the step that would fail (product decision of 13 November 2026;
/// decision tree rows 416 and 598). Under a dimension key the key-named
/// guard speaks first ([EntryRefusal.needsLength]).
final class TapeEditFailed extends TapeOutcome {
  /// The step the edit would make fail, with both operands and the chips
  /// they were read from.
  final ChainFailed failure;

  /// The reopened chip as the unit key would have left it (5lbs), the value
  /// the Alert asks the user to change.
  final ValueChip edited;

  /// The chips the failing step's running result is worked out from when
  /// the edited chip is one of them and not the step's own value: 6 Feet ×
  /// 2 + 3 Feet =, 6ft edited into 6lbs, fails at +3ft on 12lbs worked out
  /// from 6lbs and ×2. Empty when the edited chip is one of the step's two
  /// values.
  final List<TapeChip> workedFrom;

  /// The refusal of the edit that would make [failure], on [edited].
  const TapeEditFailed(
    this.failure, {
    required this.edited,
    this.workedFrom = const [],
  });

  @override
  List<Object?> get props => [failure, edited, workedFrom];
}

/// A Materials key refused because the display shows a value of another
/// kind than the key takes, or nothing at all (decision tree row 623):
/// 5 Lbs then Fence is refused with "Fence needs a length" / "5lbs is a
/// weight. Type a Length first, such as Length 75ft.", and the tape stays
/// as it was. After ÷ 0 the key is refused the same way, and the divisor
/// the error reopened stays open ([afterDivisionByZero]; row 649).
final class TapeMaterialsKeyRefused extends TapeOutcome {
  /// The key refused; its [MaterialsKey.takes] is the kind it needs.
  final MaterialsKey key;

  /// The chip on the display whose [value] is of another kind; `null` on
  /// an empty screen.
  final TapeChip? shown;

  /// The value [shown] holds, read for its kind; `null` on an empty
  /// screen.
  final Quantity? value;

  /// Whether the display shows the empty divisor a ÷ 0 reopened, so there is
  /// no value to read and the way on is to start again: 5 ÷ 0 = then Fence
  /// (decision tree row 649).
  final bool afterDivisionByZero;

  /// The refusal of [key] on [value], shown in [shown], on an empty screen,
  /// or [afterDivisionByZero].
  const TapeMaterialsKeyRefused(
    this.key, {
    this.shown,
    this.value,
    this.afterDivisionByZero = false,
  });

  @override
  List<Object?> get props => [key, shown, value, afterDivisionByZero];
}

/// The key was refused by the tape and nothing changed.
final class TapeRefused extends TapeOutcome {
  /// Why.
  final TapeRefusal reason;

  const TapeRefused(this.reason);

  @override
  List<Object?> get props => [reason];
}

/// A function key was refused for the tape as a whole and nothing changed;
/// the Alert names the key that did nothing ("Last Length press did
/// nothing"; decision tree row 597).
final class TapeKeyRefused extends TapeOutcome {
  /// Why.
  final TapeRefusal reason;

  /// The id of the key that was pressed.
  final String key;

  /// The press of [key] refused for [reason].
  const TapeKeyRefused(this.reason, this.key);

  @override
  List<Object?> get props => [reason, key];
}

/// A digit, or the decimal point, was refused on a chip a tap reopened that
/// ends in an inch fraction, and nothing changed: nothing can follow the
/// fraction inside the value, and the edit has no end to start a new chip at
/// (3/4 [Inch] + 1 [Inch], a tap on 3/4in, then 5; rule 4.8; decision tree
/// row 642). On fresh entry the digit starts a chip of its own (row 84).
final class TapeDigitRefused extends TapeOutcome {
  /// The digit pressed, or `.` for the point, which the Alert names.
  final String digit;

  /// Creates the refusal of [digit].
  const TapeDigitRefused(this.digit);

  @override
  List<Object?> get props => [digit];
}

/// The key was refused by the number being typed and nothing changed.
final class TapeEntryRefused extends TapeOutcome {
  /// Why.
  final EntryRefusal reason;

  const TapeEntryRefused(this.reason);

  @override
  List<Object?> get props => [reason];
}

/// A unit key was refused on the finished value and nothing changed.
final class TapeUnitRefused extends TapeOutcome {
  /// Why, with the alternative reading a fourth press points at.
  final UnitKeyRefused refusal;

  const TapeUnitRefused(this.refusal);

  @override
  List<Object?> get props => [refusal];
}

/// The row of chips at the top of the display (term 2.1) and what the entry
/// keys do to it: a function key opens a named chip, digits and units fill
/// the active one, and ⌫ steps back through what was typed and then through
/// the chips themselves.
///
/// A new number typed straight after a finished value seals the chip on
/// its typed value and starts the new one beside it (rule 4.5). A converted
/// chip keeps its exact quantity for as long as its digits are still the
/// conversion's spelling, so 6.222yd stays 14,336 ticks through that split,
/// or through a digit typed and deleted again (rule 4.15).
///
/// Operators chain left to right (rule 4.6): an operator seals the active
/// chip and opens the next one under it, the running total is offered as
/// Calc after every operator with values on both sides, and = lands it as a
/// result chip or, when the dimension table refuses the step, as an error
/// chip (Section 5.3).
///
/// Brackets set the priority (Section 7): [( )] opens a bracket chip whose
/// inside is a tape of its own, every key types into it until [( )] closes
/// it, and the closed bracket takes one place in the chain with the exact
/// value its inside folds to. One level only: while one is open the key
/// closes it and [openNewBracket] is refused before any key is routed
/// inside, so the inner tape never sees a bracket.
///
/// The tape is a value; every key returns a new tape or a refusal. The
/// strip's answers are not the tape's.
///
/// The tape carries the calculator settings (Appendix C) so that one value
/// decides how its chips are read, re-spelled and rendered: the ton
/// definition is what a typed "78 ton" weighs when it is typed and what a
/// weight re-spells at, and every setting is what [formatter] renders a
/// chip by. A setting never changes a stored value (rule 4.14): a typed
/// ton remembers the definition it was typed under, and [withPreferences]
/// is the same values under new settings, which the caller re-renders; only
/// a result whose unit the System of units picked is written anew.
class Tape extends Equatable {
  /// The label of the result = lands.
  static const String calcKey = 'Calc';

  static final Set<String> _goesBesideATypedAreaOnly = {
    DimensionKey.length.id,
    DimensionKey.width.id,
    DimensionKey.rise.id,
    DimensionKey.run.id,
    DimensionKey.radius.id,
    DimensionKey.diameter.id,
    DimensionKey.diagonal.id,
  };

  static final Set<String> _sideKeys = {
    DimensionKey.length.id,
    DimensionKey.width.id,
    DimensionKey.height.id,
  };

  static final Set<String> _namedSizeKeys = {
    ..._goesBesideATypedAreaOnly,
    DimensionKey.height.id,
  };

  /// The chips, left to right, in the order they were made; at most one is
  /// active: the one being typed at the end, or one reopened in place by a
  /// tap ([editing]).
  final List<TapeChip> chips;

  /// The settings the chips are read, re-spelled and rendered by.
  final CalculatorPreferences preferences;

  const Tape({
    this.chips = const [],
    this.preferences = CalculatorPreferences.defaults,
  });

  /// How many pounds make a ton, as the parser and the ladder read a ton
  /// typed now. A ton typed earlier keeps the definition it was typed under
  /// ([ValueChip.poundsPerTon]), so a "78 ton" typed at 2,240 lb is never
  /// re-read at 2,000.
  int get poundsPerTon => preferences.poundsPerTon;

  /// Reads finished entries as quantities.
  QuantityParser get parser => QuantityParser(poundsPerTon: poundsPerTon);

  /// Renders a chip's value under the settings.
  QuantityFormatter get formatter =>
      QuantityFormatter(preferences: preferences);

  /// The same chips under new settings; a setting never changes a stored
  /// value (rule 4.14). A result keeps its value and renders anew: 22.28
  /// ton reads 19.89 ton under the long ton, the weight unchanged. A typed
  /// ton keeps the definition it was typed under ([ValueChip.poundsPerTon]):
  /// a 78 ton typed at 2,000 lb still weighs 156,000 lb under 2,240, with
  /// or without a digit still open after it, and only a ton typed after the
  /// change reads the new definition, a ton a split starts included (78ton
  /// 5 then [Ton] stamps the 5ton with the setting it was typed under). A
  /// ton converted from pounds keeps its exact weight while its digits are
  /// still the conversion's spelling (rule 4.15): 2000lbs then [Ton] reads
  /// 1ton worth 2,000 lb, and ⌫ then [Ton] after a change to the long ton
  /// still reads 2,000 lb, because the chip is still that conversion; a
  /// digit typed into it makes it a typed ton under the new setting. The
  /// chips are untouched, so going back to the first setting gives the
  /// first tape. The text stays as
  /// typed (Appendix C: "your entries keep their typed units"); whether it
  /// should re-spell to 69.64 ton is the doc owner's call.
  ///
  /// A new System of units re-renders every result whose unit the setting
  /// picked (rule 4.14; Section 6, a sum, difference, product or quotient
  /// that mixes imperial and metric follows the System of units): 12 ft +
  /// 1 m = reads Calc 15ft 3-3/8in under Imperial and Calc 4.66m once
  /// Metric arrives, and 12 ft² + 1 m² reads 22.76ft² or 2.11m². The result
  /// keeps its value and takes the unit its chain answers in under the new
  /// setting. A result whose unit the entries decided (12 ft + 6 in), or
  /// that a unit tap wrote in another unit, keeps the unit it has. A result
  /// that moved to a larger unit follows the setting too: 19999999 ft + 1 m =
  /// reads Calc 6,666,667.43yd under Imperial and 6,096,000.7m under Metric.
  /// One that no unit of the new system shows becomes Too large, with the
  /// answers that go on from it, and reads as a number again once a system
  /// that shows it arrives, as the same keys typed under that system would:
  /// 20000 ft × 20000 ft − 1 m² = is 9,182.7362acre under Imperial and Over
  /// 19,999,999.99 under Metric. While an edit is open the answer stays as
  /// it is until the edit closes, as when the edit itself takes it there.
  /// A mixed volume follows whatever its size: 10 m × 10 ft × 10 ft = reads
  /// 121.51yd³ and 92.9m³ (decision tree row 766), while 450ft³ from feet
  /// alone stays 16.67yd³ under Metric (row 662).
  /// A weight accepted from the strip renders in the ton of the new system,
  /// the weight unchanged (Appendix C).
  Tape withPreferences(CalculatorPreferences preferences) {
    final next = Tape(chips: chips, preferences: preferences);
    if (preferences.system == this.preferences.system) return next;
    return Tape(chips: _resultsFollowing(next), preferences: preferences);
  }

  /// This tape with each result above the limit in the larger unit that
  /// shows it, or as Too large where none does (Section 5.3), for a tape
  /// saved before the calculator had a limit: such a result can hold a
  /// number the formatter refuses to write.
  Tape get withTooLargeResultsMarked => _with([
    for (final chip in chips)
      chip is ResultChip
          ? _orTooLarge(chip.withValue(formatter.asOffered(chip.value)))
          : chip,
  ]);

  List<TapeChip> _resultsFollowing(Tape next) {
    final followed = <TapeChip>[];
    for (final (index, chip) in chips.indexed) {
      followed.add(
        next
            ._with(followed)
            ._following(chip, before: _with(chips.sublist(0, index))),
      );
    }
    return followed;
  }

  TapeChip _following(TapeChip chip, {required Tape before}) => switch (chip) {
    ResultChip(value: final Weight weight, density: _?, readIn: null) =>
      chip.withValue(
        weight.spelledIn(MaterialWeight.tonUnder(preferences.system)),
      ),
    ResultChip(:final value, readIn: null)
        when _isTheSameAnswer(before._totalLanded, value) =>
      switch (evaluator.fold(chips)) {
        ChainValue(value: final now) when before._totalIsIn(_unitOf(now)) =>
          chip,
        final ChainValue now => chip.withValue(
          _inTheUnitOf(_landed(now), value),
        ),
        ChainFailed(error: CalculationError.outOfRange) || ChainEmpty()
            when editing == null =>
          _tooLarge(chip, replacesAResult: false),
        ChainFailed() || ChainEmpty() => chip,
      },
    ResultChip(size: _?) when chips.lastOrNull is ErrorChip =>
      _rebuilt(chip, closesTheEdit: true) ?? chip,
    ErrorChip(error: CalculationError.outOfRange) =>
      _rebuiltError(chip, closesTheEdit: false) ?? chip,
    _ => chip,
  };

  bool _totalIsIn(Unit? unit) => switch (evaluator.fold(chips)) {
    ChainValue(:final value) => _unitOf(value) == unit,
    ChainFailed() || ChainEmpty() => false,
  };

  Quantity? get _totalLanded => switch (evaluator.fold(chips)) {
    final ChainValue total => _landed(total),
    ChainFailed() || ChainEmpty() => null,
  };

  Quantity _landed(ChainValue total) => total.isCalculation
      ? formatter.asLanded(total.value)
      : formatter.asOffered(total.value);

  static Quantity _inTheUnitOf(Quantity shown, Quantity stored) =>
      switch ((stored, shown)) {
        (final Length stored, Length(:final unit)) => stored.spelledIn(unit),
        (final Area stored, Area(:final unit)) => stored.spelledIn(unit),
        (final Volume stored, Volume(:final unit)) => stored.spelledIn(unit),
        (final Weight stored, Weight(:final unit)) => stored.spelledIn(unit),
        _ => stored,
      };

  static bool _isTheSameAnswer(Quantity? chained, Quantity stored) => switch ((
    chained,
    stored,
  )) {
    (final Area chained, final Area stored) =>
      chained.squareTicks == stored.squareTicks && chained.unit == stored.unit,
    (final Volume chained, final Volume stored) =>
      chained.cubicFeet == stored.cubicFeet && chained.unit == stored.unit,
    _ => chained == stored,
  };

  /// Converts and raises finished values.
  UnitLadder get ladder => UnitLadder(poundsPerTon: poundsPerTon);

  /// Folds the chips into the running total, refusing an answer that shows
  /// a number above the limit under the tape's own ton: 19,000,000 long
  /// tons is 21,280,000 short tons, and only the short ton is too large.
  ChainEvaluator get evaluator => ChainEvaluator(
    parser: parser,
    arithmetic: ChainArithmetic(system: preferences.system),
    formatter: QuantityFormatter(preferences: preferences),
  );

  /// Whether nothing has been typed.
  bool get isEmpty => chips.isEmpty;

  /// The chip the keyboard writes into, wherever it is: the chip being typed
  /// at the end of the tape, or a finished chip a tap reopened in place
  /// (rule 4.8); `null` when the tape ends on a result, an error or a
  /// sealed value and no chip is being edited.
  ValueChip? get active => switch (_activeIndex) {
    final index? => chips[index] as ValueChip,
    null => null,
  };

  int? get _activeIndex {
    for (var index = chips.length - 1; index >= 0; index--) {
      if (chips[index] case ValueChip(isActive: true)) return index;
    }
    return null;
  }

  /// The chip a tap reopened in place (rule 4.8: "every result after it
  /// recomputes live"), wherever it sits, or `null`: a chip being typed at
  /// the end of the tape is entry, not an edit, and so is one ⌫ reopened
  /// there. The record is the chip's own ([ValueChip.isEditing]), never its
  /// place, so the last chip of the tape is an edit when a tap reopened it.
  /// While an edit is open the display draws the results after it dashed,
  /// and a key that would leave the edit with the value broken is refused
  /// ([TapeRefusal.finishThisValueFirst], Section 5.5).
  ({int index, ValueChip chip})? get editing {
    final index = _activeIndex;
    if (index == null) return null;
    final chip = chips[index] as ValueChip;
    if (!chip.isEditing) return null;
    return (index: index, chip: chip);
  }

  /// The chip being typed wherever it is: the one inside the open bracket
  /// while a bracket is open, else [active]. What the display's value row
  /// and a key that asks which chip it lands on read.
  ValueChip? get beingTyped {
    if (openBracket case final bracket?) return _with(bracket.inner).active;
    return active;
  }

  /// Whether the tape ends on an answer, so that a digit, a function key
  /// or the bracket key starts a new session (rule 4.9); the session itself
  /// is the caller's to bank. A bracket opened here without banking starts
  /// a chain of its own beside the result.
  bool get endsWithResult => chips.isNotEmpty && chips.last is ResultChip;

  /// Whether the tape ends on an error chip. The prototype banks an error
  /// like a result when the next digit, function key or bracket key
  /// arrives, so typing starts a new session here too; only ⌫ acts on the
  /// chip in place (rule 4.12). A bracket opened here without banking still
  /// folds, because an error chip ends only its own chain.
  bool get endsWithError => chips.isNotEmpty && chips.last is ErrorChip;

  /// The step the error chip ending the tape stands for, with both
  /// operands and the chips they were read from — the two values the
  /// dimension table could not join (78lbs ÷ 12ft =), which the red Alert
  /// "Calculation can't be processed" names (Section 5.3; decision tree
  /// row 598) — or `null` while the tape ends on anything else, or on an
  /// error chip whose chain no longer holds the step (an edit removed it,
  /// rule 4.8).
  ChainFailed? get failedStep {
    if (!endsWithError) return null;
    return switch (_with(chips.sublist(0, chips.length - 1))._lastChainTotal) {
      final ChainFailed failure => failure,
      ChainValue() || ChainEmpty() => null,
    };
  }

  /// Whether the tape ends on an operator still waiting for its number
  /// (20ft +), so that = is refused with [TapeRefusal.operatorNeedsANumber]
  /// rather than landing a strip answer over the operator. Also while a tap
  /// has a chip before that operator open for an edit: the operator keeps
  /// its place and takes its number once the edit closes (decision tree row
  /// 611).
  bool get endsWithOperator =>
      _operatorWaitsBehindTheEdit ||
      switch (active) {
        ValueChip(operator: _?, :final entry) => entry.isEmpty,
        _ => false,
      };

  bool get _operatorWaitsBehindTheEdit => switch (chips.lastOrNull) {
    final last? => _isAnEmptyStep(last),
    null => false,
  };

  Tape _withOperatorSetAside(ValueChip waiting) =>
      _replaceLastWith(waiting.copyWith(isActive: false));

  Tape _withOperatorWaitingAgain() {
    if (active != null || !_operatorWaitsBehindTheEdit) return this;
    return _replaceLastWith((chips.last as ValueChip).copyWith(isActive: true));
  }

  bool get _hasResult => chips.any((chip) => chip is ResultChip);

  /// The bracket the keypad types into, or `null` when none is open: the
  /// one the key opened at the end of the tape, or a closed one reopened in
  /// place by a tap or by ⌫ (Section 7, "Editing a bracket"), with the chips
  /// after it waiting.
  BracketChip? get openBracket => switch (openBracketIndex) {
    final index? => chips[index] as BracketChip,
    null => null,
  };

  /// Where [openBracket] sits on the tape, or `null`.
  int? get openBracketIndex {
    for (var index = chips.length - 1; index >= 0; index--) {
      if (chips[index] case BracketChip(isOpen: true)) return index;
    }
    return null;
  }

  bool get _endsWithClosedBracket =>
      chips.isNotEmpty && chips.last is BracketChip && openBracket == null;

  /// The value under each function key, by chip key: the last readable
  /// value typed under the key wins, a bare number has no key, and a value
  /// still being typed is not a value yet. What the deterministic rules
  /// read (the prototype's `getDims`).
  Map<String, Quantity> get namedValues => {
    for (final chip in chips)
      if (chip case ValueChip(
        :final key?,
      ) when chip.isReadable && chip.trigFunction == null)
        key: ?chip.value(parser),
  };

  /// The named sizes on the tape (rule 4.5; decision tree rows 585, 586
  /// and 597 name Length, Width and Height, and row 619, Case 3 adds Rise,
  /// Run, Radius, Diameter and Diag): the finished length under each of
  /// those keys on the whole tape, the last value under a key winning, so
  /// Length 20in then Length 30in is one size, 30in; in the order the keys
  /// first appear. What a bare value raised to an area would sit beside.
  List<ValueChip> get namedSizes => {
    for (final chip in chips)
      if (chip case ValueChip(
        :final key?,
      ) when _namedSizeKeys.contains(key) && chip.value(parser) is Length)
        key: chip,
  }.values.toList();

  /// The [namedSizes] that make an area two by two: Length, Width and Height
  /// (decision tree row 585). Rise and Run make a slope, and a Diag or a
  /// Radius beside a Length makes no area.
  List<ValueChip> get sidesOfAnArea => [
    for (final chip in namedSizes)
      if (_sideKeys.contains(chip.key)) chip,
  ];

  /// The volume [typedAreaOnItsOwn] makes with Height, when those two are
  /// all the tape holds: 50in² beside Height 9in is 450in³, and 50ft²
  /// beside Height 9in 1.39yd³. An area typed in in² with a Height typed in
  /// inches, 9-1/2in as well as 9in, answers in in³ (decision tree row 589);
  /// every other pair in the unit it would land in, so 27ft³ or more reads
  /// in yd³ under Imperial ([landAnswer]). `null` with no such area, no
  /// finished Height, or anything else on the tape, since = may then answer
  /// that and not the volume: a step (5in × 3, or 5in × still waiting), a
  /// trig key's number, a Pitch or Sides, an earlier result. `null` too when
  /// the volume is above the limit, since no such number is shown.
  Quantity? get volumeWithHeight {
    final area = typedAreaOnItsOwn?.value(parser);
    final heightChip = namedSizes.firstOrNull;
    if (heightChip == null ||
        heightChip.key != DimensionKey.height.id ||
        chips.length != 2) {
      return null;
    }
    final height = heightChip.value(parser);
    if (area is! Area || height is! Length) return null;
    final inInches =
        area.unit == Unit.inch &&
        heightChip.entry.tokens.every((token) => token.unit == Unit.inch);
    final volume = switch (evaluator.arithmetic.combine(
      area,
      Operator.multiply,
      height,
    )) {
      ArithmeticValue(value: final Volume volume) =>
        inInches ? volume.spelledIn(Unit.inch) : formatter.asLanded(volume),
      _ => null,
    };
    return volume == null || formatter.isTooLarge(volume) ? null : volume;
  }

  /// The typed area that a named size other than Height would sit beside
  /// (rule 4.5; decision tree rows 597 and 619): a finished area typed with
  /// no key, standing alone in its chain — no operator before or after it —
  /// after the last result or error on the tape. An area worked into a chain
  /// (2in² × 3) or one before a result is not on its own, since a key after
  /// a result starts a new tape. `null` when there is none.
  ValueChip? get typedAreaOnItsOwn {
    for (final (:index, chip: _) in _standingAlone) {
      if (chips[index] case final ValueChip chip
          when chip.value(parser) is Area) {
        return chip;
      }
    }
    return null;
  }

  /// The volume that no named size goes with (rule 4.5; review of 24
  /// December 2026), and where its chip sits on the tape: a finished volume
  /// with no key, typed, converted (0.074yd³) or worked out in a bracket,
  /// standing alone as [typedAreaOnItsOwn] does. `null` when there is none.
  ({int index, Volume volume})? get volumeOnItsOwn {
    for (final (:index, :chip) in _standingAlone) {
      if (evaluator.fold([chip]) case ChainValue(value: final Volume volume)) {
        return (index: index, volume: volume);
      }
    }
    return null;
  }

  /// The area one ⌫ makes of [volumeOnItsOwn], as its chip would hold it:
  /// 50in² for a typed 50in³, also when a tap closed its chip, since ⌫ opens
  /// the last chip again. `null` when ⌫ does not reach that volume, when
  /// another volume still stands on its own after it (2in³ then 3in³), and
  /// for a volume from a bracket, one a unit key converted and one in board
  /// feet, where ⌫ leaves no such area.
  ValueChip? get areaOneBackspaceAway {
    final found = readForANewChip.volumeOnItsOwn;
    if (found == null || found.index != (_activeIndex ?? chips.length - 1)) {
      return null;
    }
    if (found.volume.firstMadeIn != found.volume.unit) return null;
    if (chips[found.index] case final ValueChip chip) {
      if (chip.entry.backspace() case EntryChanged(:final buffer)) {
        final lowered = chip.copyWith(entry: buffer);
        final after = _replaceChipAt(found.index, lowered).readForANewChip;
        if (lowered.value(parser) is Area && after.volumeOnItsOwn == null) {
          return lowered;
        }
      }
    }
    return null;
  }

  Iterable<({int index, TapeChip chip})> get _standingAlone sync* {
    for (var index = chips.length - 1; index >= 0; index--) {
      final chip = chips[index];
      if (chip is ResultChip || chip is ErrorChip) return;
      if (_joinsTheNext(index)) continue;
      if (chip
          case ValueChip(key: null, operator: null) ||
              BracketChip(operator: null)) {
        yield (index: index, chip: chip);
      }
    }
  }

  bool _joinsTheNext(int index) =>
      switch (index + 1 < chips.length ? chips[index + 1] : null) {
        ValueChip(operator: _?) || BracketChip(operator: _?) => true,
        _ => false,
      };

  /// The tape as a key that starts a new chip reads it: a fraction typed
  /// after whole inches closed as inches (9in 1/2 is 9-1/2in) and an open
  /// edit sealed, so a result the edit made stale is gone. What the words of
  /// [TapeRefusal.onlyHeightGoesWithAnArea] and of
  /// [TapeRefusal.noSizeGoesWithAVolume] are read from, since the key was
  /// refused on this tape.
  Tape get readForANewChip => _withFractionClosedAsInches()._sealed();

  /// The counts the tape ends on: the trade results accepted one after
  /// another from the area before them, last first (Section 9: "the other
  /// sizes stay on the strip"), one that is Too large included.
  List<ResultChip> get acceptedCounts => chips.reversed
      .map(_countIn)
      .takeWhile((count) => count != null)
      .nonNulls
      .toList();

  static ResultChip? _countIn(TapeChip chip) => switch (chip) {
    final ResultChip count || ErrorChip(answer: final count?)
        when Trade.values.any((trade) => trade.resultKey == count.key) =>
      count,
    _ => null,
  };

  /// The weights the tape ends on for the volume before them, last first
  /// (Section 9, "Weight": "after accepting, every other stored material
  /// answers the same volume"). [landAnswer] keeps one: another material
  /// accepted right after it takes its place (walkthrough 20.3). One that an
  /// edit took above the limit is among them.
  List<ResultChip> get acceptedWeights => chips.reversed
      .map(_weightIn)
      .takeWhile((weight) => weight != null)
      .nonNulls
      .toList();

  static ResultChip? _weightIn(TapeChip chip) => switch (chip) {
    final ResultChip weight || ErrorChip(answer: final weight?)
        when weight.key == MaterialWeight.key =>
      weight,
    _ => null,
  };

  /// The chip whose value the strip prices and weighs (rule 4.4, rung 4;
  /// Section 9, "Cost" and "Weight"): the one being typed, else the one the
  /// tape ends on. On a tape that ends on accepted weights it is the volume
  /// before them, so the other materials and the cost stay offered (decision
  /// tree row 509). While a chip before the end is reopened it is the end of
  /// the tape, the chain's answer the edit makes again (rule 4.8), so a cost
  /// or a weight already on the tape follows 2ft² + 3ft² = while 2ft² is
  /// edited; the strip offers neither until the edit closes
  /// ([isAnEarlierChipOpen]).
  TapeChip? get pricedChip {
    final weights = acceptedWeights.length;
    if (weights > 0) {
      final before = chips.length - weights - 1;
      return before < 0 ? null : chips[before];
    }
    return switch (editing) {
      (:final index, chip: _) when index < chips.length - 1 => chips.last,
      _ => beingTyped ?? chips.lastOrNull,
    };
  }

  /// Whether a tap reopened a chip that other chips follow, so the value at
  /// the end of the tape may still change: the strip offers no Cost and no
  /// Weight until the edit closes.
  bool get isAnEarlierChipOpen => switch (editing) {
    (:final index, chip: _) => index < chips.length - 1,
    null => false,
  };

  /// The area the trade follow-ons count (rule 4.4): the finished area on
  /// the display — an accepted Area or a typed 180ft², never a Calc — or,
  /// while the tape ends on counts accepted from it, the area before them.
  /// A key after the counts puts something else on the display, and the
  /// area leaves with it; `null` when nothing on the display is an area, or
  /// when it is a typed one above the limit, which only a tape saved before
  /// the calculator had a limit holds.
  Area? get countedArea => _finishedAreaIn(_countedChip);

  /// The trade [countedArea] is counted for: masonry for an area the Msnry
  /// key named ([Trade.coveredAreaKey]), drywall for any other (Section 9:
  /// a finished area gets its sheet counts).
  Trade get countedAreaTrade => switch (_countedChip) {
    ResultChip(:final key) when key == Trade.masonry.coveredAreaKey =>
      Trade.masonry,
    _ => Trade.drywall,
  };

  TapeChip? get _countedChip {
    final counts = acceptedCounts.length;
    if (counts == 0) return beingTyped ?? chips.lastOrNull;
    final before = chips.length - counts - 1;
    return before < 0 ? null : chips[before];
  }

  /// The Drywal or Msnry key on a tape that holds an area (Section 3.3:
  /// "Takes: An area on the tape"), which names the area for [trade] so
  /// that the strip counts it in that trade's pieces:
  ///
  /// - an Area or a Calc that is an area takes the name in place, "Drywall
  ///   covered area 180ft²" (walkthrough 19.1, step 9), and a covered area
  ///   takes the other trade's name;
  /// - a typed area lands as the covered area after it (Section 9: "A
  ///   typed area is as good as a computed one");
  /// - with no area yet, the one Area the named values make lands under
  ///   the name, no = needed (walkthrough 19.2, step 10).
  ///
  /// An area of zero or less has no count, and the key is refused with
  /// [TapeRefusal.areaMustBeMoreThanZero]; with [storeIsEmpty] an area the
  /// trade has no size to count by is refused with
  /// [TapeRefusal.noSheetSizes] or [TapeRefusal.noPieceSizes]. Refused, the
  /// tape stays as it was.
  ///
  /// An Area the named values make above the limit is named in the larger
  /// unit that shows it, 19999999ft by 2ft as 918.2736acre, and is refused with
  /// [EntryRefusal.tooLarge] (Section 5.3) when none does: 9999999yd by
  /// 9999999yd.
  ///
  /// When the count of the area is above the limit at every one of [sizes],
  /// the stored sizes of the trade, the strip has none to offer, so the
  /// first one lands as Too large after the named area: 99999ft × 99999ft
  /// then Drywal (Section 5.3; decision tree row 705).
  ///
  /// `null` when the key has nothing to name: no area, more than one the
  /// named values could mean (a room has a floor and walls), a chip
  /// reopened or a bracket open. The caller answers those.
  TapeOutcome? pressTradeKey(
    Trade trade, {
    bool storeIsEmpty = false,
    List<PieceSize> sizes = const [],
  }) {
    if (editing != null || openBracket != null) return null;
    final area = _areaATradeKeyNames;
    if (area == null) {
      return _areaTypedOrMadeByTheSides == null
          ? null
          : const TapeEntryRefused(EntryRefusal.tooLarge);
    }
    if (!area.squareTicks.isFinite || area.squareTicks <= 0) {
      return const TapeRefused(TapeRefusal.areaMustBeMoreThanZero);
    }
    if (storeIsEmpty) {
      return TapeRefused(switch (trade) {
        Trade.drywall => TapeRefusal.noSheetSizes,
        Trade.masonry => TapeRefusal.noPieceSizes,
      });
    }
    final named = trade.coveredAreaKey;
    final outcome = switch (beingTyped ?? chips.lastOrNull) {
      final ResultChip shown => _replaceLastChip(
        ResultChip(
          key: named,
          value: shown.value,
          operator: shown.operator,
          readIn: shown.readIn,
          namedFrom: shown.namedFrom ?? shown.key,
        ),
      ),
      ValueChip(:final value) when value(parser) is Area => landAnswer(
        named,
        area,
      ),
      _ => _landedNaming(named, area, DeterministicRules.areaKey),
    };
    return switch ((outcome, _countAboveTheLimit(trade, area, sizes))) {
      (TapeChanged(:final tape, :final notice, :final removed), final count?) =>
        TapeChanged(
          tape.append(_orTooLarge(count, replacesAResult: false)),
          notice: notice,
          removed: removed,
        ),
      _ => outcome,
    };
  }

  ResultChip? _countAboveTheLimit(
    Trade trade,
    Area area,
    List<PieceSize> sizes,
  ) {
    final counts = const Trades().countsFor(trade, area, sizes);
    if (counts.any((count) => !formatter.isTooLarge(count.value))) return null;
    return switch (counts.firstOrNull) {
      final first? => ResultChip(
        key: trade.resultKey,
        value: first.value,
        size: first.size,
      ),
      null => null,
    };
  }

  Area? get _areaATradeKeyNames {
    if (beingTyped ?? chips.lastOrNull case ResultChip(
      value: final Area area,
    )) {
      return area;
    }
    return _withinTheLimit(_areaTypedOrMadeByTheSides);
  }

  Area? get _areaTypedOrMadeByTheSides {
    if (beingTyped ?? chips.lastOrNull case final ValueChip shown
        when shown.operator == null) {
      return switch (shown.value(parser)) {
        final Area area => area,
        _ => switch (const DeterministicRules().onlyAreaOf(namedValues)) {
          final area? => _areaShown(area),
          null => null,
        },
      };
    }
    return null;
  }

  Area _areaShown(Area area) => switch (formatter.asOffered(area)) {
    final Area shown => shown,
    _ => area,
  };

  Area? _withinTheLimit(Area? area) =>
      area == null || formatter.isTooLarge(area) ? null : area;

  // [named] landed as the answer [from] of the named values, which it
  // keeps so that an edit before it finds that answer again.
  TapeOutcome _landedNaming(String named, Quantity value, String from) =>
      switch (landAnswer(named, value)) {
        TapeChanged(:final tape, :final notice, :final removed) => TapeChanged(
          tape._replaceLastWith(
            ResultChip(key: named, value: value, namedFrom: from),
          ),
          notice: notice,
          removed: removed,
        ),
        final refused => refused,
      };

  /// Whether [key] is the name a trade key gave an area
  /// ([Trade.coveredAreaKey]).
  static bool isACoveredAreaKey(String key) =>
      Trade.values.any((trade) => trade.coveredAreaKey == key);

  /// What the Footng, Fence, Qty@OC, Weight, Cost and Msnry keys read on
  /// the display, before any of them does its job (Section 3.3: "Takes: A
  /// Length on the tape", "A volume on screen", "The value on screen"),
  /// and what refuses it. The three length keys read the Calc or the typed
  /// length on the display; behind a value named with another side they
  /// read the Length on the tape instead (row 485: Fence uses the Length,
  /// never the Width). Behind an operator, a bare number, an area or a
  /// volume they read nothing, whatever Length the tape holds; Weight reads
  /// the volume shown; Cost the area or the volume shown; Msnry and Drywal
  /// the area [pressTradeKey] would name, or a closed bracket worth an
  /// area (row 641). A value of zero or less is refused —
  /// [TapeRefusal.lengthMustBeMoreThanZero],
  /// [TapeRefusal.volumeMustBeMoreThanZero], and for Cost, Msnry or Drywal on
  /// an area [TapeRefusal.areaMustBeMoreThanZero] (Section 21.3, "Keys that
  /// must also answer"; decision tree rows 407, 458, 459, 460, 466
  /// and 641).
  /// Refused, the tape stays as it was. A store with nothing to read the
  /// value by is not refused here: the cross-section, spacing and block
  /// tables its Alert points at are not built yet (Section 1.4).
  ///
  /// `null` when the key has nothing to refuse: a value above zero,
  /// nothing it reads (an operator in front of the shown value, a value
  /// it does not take, an error chip at the end), a chip reopened or a
  /// bracket open. What the key then lands is the caller's.
  ///
  /// A key that reads nothing is refused for its kind when the display
  /// shows a finished value of another kind, or the screen is empty
  /// ([TapeMaterialsKeyRefused]; decision tree row 623): 5 Lbs then Fence,
  /// 5 Feet then Msnry or Drywal, 5 Feet Feet then Weight, ( 2 Lbs + 3 Lbs )
  /// then Fence, a closed bracket being read as its value. It is refused on
  /// the empty divisor a ÷ 0 reopened too, which stays open: 5 ÷ 0 = then
  /// Fence never names the divisor "÷Fence" and never starts a clean tape
  /// (row 649), and so is Cost there. That holds also when the tape has a
  /// value the key reads: Length 20ft ÷ 0 = then Fence. A bare number, a value behind an
  /// operator and a value of the kind the key takes (Width 5ft then Fence,
  /// with no Length on the tape) are left to the caller, as is Cost on any
  /// other tape, whose kinds come with the cost rule.
  TapeOutcome? pressMaterialsKey(MaterialsKey key) {
    if (editing != null || openBracket != null) return null;
    if (_endsWithTheReopenedDivisor) {
      return TapeMaterialsKeyRefused(key, afterDivisionByZero: true);
    }
    return switch (quantityAMaterialsKeyReads(key)) {
      Length(:final preciseTicks) when preciseTicks <= 0 => const TapeRefused(
        TapeRefusal.lengthMustBeMoreThanZero,
      ),
      Volume(:final cubicFeet) when !cubicFeet.isFinite || cubicFeet <= 0 =>
        const TapeRefused(TapeRefusal.volumeMustBeMoreThanZero),
      Area(:final squareTicks) when !squareTicks.isFinite || squareTicks <= 0 =>
        const TapeRefused(TapeRefusal.areaMustBeMoreThanZero),
      null => _refusedForItsKind(key),
      _ => null,
    };
  }

  TapeOutcome? _refusedForItsKind(MaterialsKey key) {
    final takes = key.takes;
    if (takes == null) return null;
    if (chips.isEmpty) return TapeMaterialsKeyRefused(key);
    final shown = chips.last;
    final value = _valueShownBy(shown);
    if (value == null ||
        value.dimension == Dimension.scalar ||
        value.dimension == takes) {
      return null;
    }
    return TapeMaterialsKeyRefused(key, shown: shown, value: value);
  }

  /// The value [key] reads on the display ([pressMaterialsKey]), or `null`
  /// when nothing there is what it takes. An error chip ending the tape is
  /// no value, so nothing is read behind it: after it a key starts a clean
  /// tape (Section 5.3). A closed bracket ending the tape is read as its
  /// value, as a Calc is: ( 0 Feet − 5 Feet ) is -5ft.
  Quantity? quantityAMaterialsKeyReads(MaterialsKey key) {
    final shown = beingTyped ?? chips.lastOrNull;
    final value = _valueShownBy(shown);
    final isNamedOtherwise = switch (shown) {
      ValueChip(:final key?) => key != DimensionKey.length.id,
      _ => false,
    };
    return switch (key) {
      MaterialsKey.footing ||
      MaterialsKey.fence ||
      MaterialsKey.quantityAtSpacing => switch (value) {
        _ when isNamedOtherwise =>
          switch (namedValues[DimensionKey.length.id]) {
            final Length length => length,
            _ => null,
          },
        final Length length => length,
        _ => null,
      },
      MaterialsKey.weight => value is Volume ? value : null,
      MaterialsKey.cost => value is Area || value is Volume ? value : null,
      MaterialsKey.masonry || MaterialsKey.drywall =>
        _areaATradeKeyNames ?? (value is Area ? value : null),
    };
  }

  Quantity? _valueShownBy(TapeChip? shown) => switch (shown) {
    ResultChip(:final value) => value,
    ValueChip(operator: null) => shown.value(parser),
    BracketChip(operator: null, isOpen: false, :final inner) =>
      switch (evaluator.fold(inner)) {
        ChainValue(:final value) => value,
        ChainFailed() || ChainEmpty() => null,
      },
    _ => null,
  };

  Area? _finishedAreaIn(TapeChip? chip) => switch (chip) {
    final ValueChip chip => switch (chip.value(parser)) {
      final Area area => _withinTheLimit(area),
      _ => null,
    },
    ResultChip(value: final Area area, :final key) when key != calcKey => area,
    _ => null,
  };

  /// The answer a trig chip still being typed offers ([SIN] 38 offers Sine
  /// 0.615661, scenario S95; [ACOS] 0.5 offers Arccosine 60°): accepting it
  /// is landing it as a result chip with [append], which leaves the same
  /// tape as 38 [SIN] would (rule 4.11). `null` when no trig chip is
  /// active, before its number is typed, or when its function has no value
  /// there ([ValueChip.asksAnUndefinedTrig]).
  ///
  /// ÷ builds the ratio for ATAN (rule 4.11; Section 6, "Trig chips in a
  /// chain"; [ArctangentReach]): the operand of an Arctangent chip reaches
  /// across every ÷ and bare number typed after it, and the answer names
  /// the operand it took, so [ATAN] 16 ÷ 12 offers Arctangent(16 ÷ 12)
  /// 53.13° beside the Calc 1.33 of the same digits (scenario S111;
  /// walkthrough 23.3). A divisor of 0 leaves no ratio; a bracket closed
  /// right after ÷ is a divisor worth its value, so the answer is offered
  /// on it too ([ATAN] 16 ÷ (3 + 1) offers Arctangent(16 ÷ 4) 75.96°).
  Answer? get trigAnswer {
    if (active == null && chips.lastOrNull is! BracketChip) return null;
    final question = _trigQuestionAsked;
    if (question == null) return null;
    final (:function, :operand, :key) = question;
    final answer = function.of(operand);
    if (answer == null || formatter.isTooLarge(answer)) return null;
    return Answer(key: key, value: answer, sources: [function.key]);
  }

  /// Whether the trig chip [trigAnswer] is offered on continues a chain:
  /// it is the right side of an operator (5 × [SIN] 30), so the chain's
  /// Calc is what = lands (rule 4.6) and the strip puts Calc first (term
  /// 2.15). False when the chip stands alone or builds its own ratio
  /// across ÷ ([ATAN] 16 ÷ 12, walkthrough 23.3), where the answer leads.
  bool get trigAnswerContinuesAChain => _trigQuestion?.chip.operator != null;

  /// [answer], a trig answer an edit behind it left standing, rebuilt on
  /// this tape, the chips before it, so that it survives the edit (rule
  /// 4.8; scenario S102). It is rebuilt on the operand chip both orders
  /// land (Sine · degrees 40° rebuilds Sine 0.642788), on the Calc a
  /// postfix key answered (making the 78 of 78 ÷ 89 [ATAN] a 70 rebuilds
  /// Arctangent 38.19°), or on the ratio an Arctangent builds across ÷,
  /// named for its new digits (Arctangent(14 ÷ 12) 49.4°). `null` when the
  /// edit leaves no answer, and the chip is removed (Section 5.5, "A result
  /// that can no longer be computed"). Only a trig answer is rebuilt: the
  /// Calc of a chain an Arctangent continues (5 + [ATAN] 16 ÷ 12 = is Calc
  /// 58.13°) is the chain's to recompute, so for it the answer is `null`.
  /// Behind a step of a chain with no Calc between them, as while the
  /// divisor a ÷ 0 reopened is retyped, the answer is rebuilt on the chain's
  /// total and never on the step's own number: 2 ÷ 4 = [ASIN] with the
  /// divisor retyped as 8 is Arcsine 14.48°, the angle of 0.25, and as 0.2
  /// it has no answer, since 10 has no arcsine.
  ResultChip? rebuiltTrigAnswer(ResultChip answer) {
    if (_trigQuestionAsked case (
      :final function,
      :final operand,
      :final key,
    ) when key != function.key && _isAnswerOf(answer, function)) {
      final rebuilt = TrigFunction.rebuilt(
        ResultChip(
          key: function.key,
          value: answer.value,
          operator: answer.operator,
        ),
        Scalar(operand),
      );
      if (rebuilt == null) return null;
      return ResultChip(
        key: key,
        value: rebuilt.value,
        operator: rebuilt.operator,
      );
    }
    final operand = switch (chips.lastOrNull) {
      final ValueChip chip when chip.trigFunction != null => chip.trigOperand,
      ValueChip(operator: _?) => switch (_lastChainTotal) {
        ChainValue(:final value) => value,
        ChainOutcome() => null,
      },
      final ValueChip chip => chip.value(parser),
      ResultChip(:final value) => value,
      _ => null,
    };
    if (operand == null) return null;
    return TrigFunction.rebuilt(answer, operand);
  }

  static bool _isAnswerOf(ResultChip answer, TrigFunction function) =>
      answer.key == function.key || answer.key.startsWith('${function.key}(');

  ({TrigFunction function, double operand, String key})?
  get _trigQuestionAsked {
    final question = _trigQuestion;
    if (question == null) return null;
    final (:chip, :reach) = question;
    final function = chip.trigFunction;
    final number = chip.bareNumber;
    if (function == null || number == null) return null;
    if (reach == null) {
      final operand = switch (chip.trigOperand) {
        final Angle angle => angle.degrees,
        Scalar(:final value) => value,
        _ => number,
      };
      return (function: function, operand: operand, key: function.key);
    }
    final ratio = reach.ratio;
    if (ratio == null) return null;
    return (
      function: function,
      operand: ratio,
      key: '${function.key}(${reach.spelling})',
    );
  }

  ({ValueChip chip, ArctangentReach? reach})? get _trigQuestion {
    for (var index = chips.length - 1; index >= 0; index--) {
      final chip = chips[index];
      if (chip case ErrorChip(error: CalculationError.divisionByZero)) continue;
      if (chip case BracketChip(isOpen: false)) continue;
      if (chip is! ValueChip) return null;
      if (chip.trigFunction == null) continue;
      if (index == chips.length - 1) return (chip: chip, reach: null);
      final reach = ArctangentReach.from(chips, index, evaluator: evaluator);
      if (reach == null || reach.end != chips.length) return null;
      return (chip: chip, reach: reach);
    }
    return null;
  }

  /// A trig key (Section 3.5; rule 4.11), pressed after its number or
  /// before it.
  ///
  /// After a bare number with no key (38 [SIN]) it answers at once: the
  /// number becomes the trig chip [SIN] 38 would have opened, sealed, and
  /// the answer lands beside it as a result chip labelled by
  /// [TrigFunction.key] (scenario S57). Both orders land that one tape: the
  /// operand chip carries its unit, Sine · degrees 38°, and the result
  /// follows it (rule 4.11, which the prototype's S105 does not follow). On a
  /// value with a unit it is refused ([TapeRefusal.trigNeedsAPlainAngle]),
  /// and [TAN] on an odd quarter turn is refused with nothing landed
  /// ([TapeRefusal.tangentUndefined], scenario S94).
  ///
  /// Anywhere else it opens a trig chip the way a function key opens a
  /// named one ([SIN] then 38, scenario S95): on an empty chip it renames
  /// it, keeping its operator, so 5 × [SIN] 30 = is 2.5; a filled chip is
  /// sealed first, a named bare number (Sides 6) included; a fresh trig
  /// chip after a result starts a new calculation the caller banks, as a
  /// digit does (scenario S98; [endsWithResult]). The chip offers its
  /// answer as [trigAnswer], an operator seals it into the chain at its
  /// answer (Sine 89° × 56 = 55.99, scenarios S97 and S101), and a unit key
  /// on its number is refused ([TapeRefusal.trigTakesAnAngle]). Inside a
  /// bracket the key is refused, as a function key is, and so is every trig
  /// key on a count typed under Sides, which is not an angle
  /// ([TapeRefusal.sidesIsNotAnAngle]): Sides 12 [SIN] or [ASIN] keeps
  /// Sides 12.
  ///
  /// ASIN, ACOS and ATAN take a ratio and answer an angle. After a bare
  /// number they answer at once, and the number becomes the trig chip the
  /// prefix order lands, Arcsine · a ratio 0.5, so both orders land one
  /// tape (0.5 [ASIN] is Arcsine 30°, scenario S70; rule 4.11); after
  /// a division still being typed they land its Calc first and answer from
  /// it, 12 ÷ 23 [ATAN] is Calc 0.52 then Arctangent 27.55° (walkthroughs
  /// 16.2 and 16.3); on a finished tape they take a Calc that is a ratio,
  /// 12 ÷ 23 = [ASIN] is Arcsine 31.45° (Section 3.5). ASIN and ACOS
  /// refuse a ratio beyond ±1, and every inverse key refuses an angle,
  /// such as Pitch 30° still being typed ([TapeRefusal.ratioOutOfRange]).
  ///
  /// A forward key takes an angle the tape has answered (0.5 [ASIN] [SIN]
  /// is Sine 0.5, scenario S106), and a Calc that is a plain number, read
  /// as degrees: 12 + 18 = [SIN] is Sine 0.5 (rule 4.9, "a trig key after a
  /// result uses the result"). A trig key never takes the wrong kind of
  /// answer, nor the ratio a forward key answered: 38 [SIN] [COS] and 1800
  /// [COS] [ACOS] open a fresh chip instead (scenarios S96, S106), which
  /// the caller banks the tape for, as for any fresh chip after a result.
  /// When the key takes the answer the tape goes on. On the divisor ÷ 0
  /// reopened the key drops the Division by zero chip, as an operator does,
  /// since the division that failed is gone: 2 ÷ 0 = [SIN] reads 2 ÷ Sine…
  /// (Section 5, "Division by zero").
  ///
  /// Straight after a closed bracket that starts the tape the key works on
  /// the value of the bracket, as it does on a finished value (Section 7,
  /// "After a closed bracket", and walkthrough 12.9; owner decision of
  /// 28 October 2026): (12 ÷ 23) [ATAN] lands Calc 0.52 and then Arctangent
  /// 27.55°, the same as 12 ÷ 23 [ATAN], and (5) [SIN] answers with no Calc
  /// before it. A bracket that follows an operator is refused
  /// ([TapeRefusal.pressEqualsFirst]; product manager, 15 November 2026):
  /// 2 + (3) [ATAN] adds nothing and the tape stays 2 + (3), since an
  /// answer on the group alone would leave the 2 + out of the total with
  /// no message, and = first makes Calc 5 then Arctangent 78.69°. A group
  /// worth a value with a unit is refused as any such value is
  /// ([TapeRefusal.trigNeedsAPlainAngle]), a chain that failed lands its
  /// error chip and opens no trig chip, 5 ÷ (2 − 2) [ATAN] is Division by
  /// zero (rule 4.12), and a digit or a unit key in the same place is still
  /// refused ([TapeRefusal.addAnOperatorFirst],
  /// [TapeRefusal.groupCannotTakeUnit]).
  ///
  /// An answer above 19,999,999.99 is Too large, as any step of a chain is
  /// (Section 5.3; owner decision of 28 October 2026): 89.999999995 [TAN]
  /// lands the Too large error chip in place of its result, and [TAN]
  /// 89.999999995 offers nothing on the strip ([trigAnswer]) while = lands
  /// the same chip; ⌫ removes it and reopens the number, as after any error.
  TapeOutcome pressTrigKey(TrigFunction function) {
    if (editing != null) {
      return _leavingEdit((tape) => tape.pressTrigKey(function));
    }
    if (openBracket != null) return _namedKeyRefusedInABracket;
    if (_isTypingASidesCount) {
      return const TapeRefused(TapeRefusal.sidesIsNotAnAngle);
    }
    if (_refusedOnAPercent() case final refusal?) return refusal;
    if (_endsWithClosedBracket) return _answeredOnClosedBracket(function);
    final chip = active;
    if (chip != null && chip.entry.isEmpty) {
      return (_withDivisorRepaired ?? this)._replaceLast(
        _asTrigChip(chip, function),
      );
    }
    if (chip == null) {
      if (_answerTheKeyTakes(function) case final operand?) {
        return _answeredOn(this, function, operand);
      }
    } else if (function.isInverse) {
      if (_inverseKeyOn(chip, function) case final outcome?) return outcome;
    } else if (chip.key == null && chip.operator == null) {
      switch (chip.value(parser)) {
        case Scalar(value: final degrees) || Angle(:final degrees):
          return _answeredAfter(chip, function, degrees);
        case final Quantity _:
          return const TapeRefused(TapeRefusal.trigNeedsAPlainAngle);
        case null:
          break;
      }
    }
    final tape = _withFractionClosedAsInches();
    if (tape._unfinished case final refusal?) return refusal;
    return TapeChanged(
      tape._sealed().append(_asTrigChip(const ValueChip(), function)),
    );
  }

  TapeOutcome _answeredOnClosedBracket(TrigFunction function) {
    final total = runningTotal;
    if (total case ChainFailed(:final error)) {
      return TapeChanged(append(ErrorChip(error)));
    }
    final bracket = chips.last as BracketChip;
    if (bracket.operator != null) {
      return const TapeRefused(TapeRefusal.pressEqualsFirst);
    }
    return switch (evaluator.fold(bracket.inner)) {
      ChainValue(:final value, isCalculation: true) => _answeredOn(
        append(ResultChip(key: calcKey, value: value)),
        function,
        value,
      ),
      ChainValue(:final value) => _answeredOn(this, function, value),
      ChainFailed() ||
      ChainEmpty() => const TapeRefused(TapeRefusal.trigNeedsAPlainAngle),
    };
  }

  ValueChip _asTrigChip(ValueChip chip, TrigFunction function) => chip.copyWith(
    key: () => function.key,
    keyWantsUnit: false,
    readsDegrees: !function.isInverse,
  );

  Quantity? _answerTheKeyTakes(TrigFunction function) {
    if (chips.isEmpty || chips.last is! ResultChip) return null;
    final ResultChip(:key, :value) = chips.last as ResultChip;
    return switch (value) {
      Scalar() when TrigFunction.named(key) == null => value,
      Angle() when !function.isInverse => value,
      _ => null,
    };
  }

  TapeOutcome? _inverseKeyOn(ValueChip chip, TrigFunction function) {
    if (chip.operator == Operator.divide && chip.isReadable) {
      return switch (runningTotal) {
        ChainValue(value: final ratio, isCalculation: true) => _answeredOn(
          append(ResultChip(key: calcKey, value: ratio)),
          function,
          ratio,
        ),
        ChainFailed() => pressEquals(),
        ChainValue() || ChainEmpty() => null,
      };
    }
    if (chip.trigFunction != null) return null;
    final value = chip.value(parser);
    if (value is Angle) return const TapeRefused(TapeRefusal.ratioOutOfRange);
    if (chip.key != null || chip.operator != null || value == null) {
      return null;
    }
    return _answeredOn(
      _replaceActive(_asTrigChip(chip, function)),
      function,
      value,
    );
  }

  static TapeOutcome _answeredOn(
    Tape tape,
    TrigFunction function,
    Quantity operand,
  ) {
    if (function.answerTo(operand) case final answer?) {
      return TapeChanged(tape.append(tape._landedAnswer(function.key, answer)));
    }
    if (operand is! Scalar && operand is! Angle) {
      return const TapeRefused(TapeRefusal.trigNeedsAPlainAngle);
    }
    if (operand case Scalar(value: final number) || Angle(degrees: final number)
        when !number.isFinite) {
      return const TapeRefused(TapeRefusal.trigCannotAnswer);
    }
    return TapeRefused(
      function.isInverse
          ? TapeRefusal.ratioOutOfRange
          : TapeRefusal.tangentUndefined,
    );
  }

  TapeOutcome _answeredAfter(
    ValueChip chip,
    TrigFunction function,
    double degrees,
  ) {
    final answer = function.of(degrees);
    if (answer == null) {
      return TapeRefused(
        degrees.isFinite
            ? TapeRefusal.tangentUndefined
            : TapeRefusal.trigCannotAnswer,
      );
    }
    return TapeChanged(
      _replaceActive(
        _asTrigChip(chip, function),
      ).append(_landedAnswer(function.key, answer)),
    );
  }

  TapeChip _landedAnswer(String key, Quantity answer) =>
      _orTooLarge(ResultChip(key: key, value: answer), replacesAResult: false);

  String? get _keyOfATooLargeTrigAnswer =>
      _offersATooLargeTrigAnswer && !trigAnswerContinuesAChain
      ? _trigQuestionAsked?.key
      : null;

  bool get _chainIsTooLarge => switch (runningTotal) {
    ChainFailed(error: CalculationError.outOfRange) => true,
    _ => false,
  };

  bool get _offersATooLargeTrigAnswer {
    if (_trigQuestionAsked case (:final function, :final operand, key: _)) {
      if (function.of(operand) case final answer?) {
        return formatter.isTooLarge(answer);
      }
    }
    return false;
  }

  /// A function key opens a new active chip with that name (rule 4.1); on
  /// an empty active chip it renames it instead. A chip holding a compound
  /// left open (18ft 8), a fraction without a unit (7/16) or a bare number
  /// under a function key (Length 18) cannot be left (Section 5.1, "Finish
  /// this value first"; Appendix D): the guard runs on fresh entry too. A
  /// single bare number with no key seals as a scalar, and so does one under
  /// a key that takes a plain number — [keyWantsUnit] is false under Pitch,
  /// Slope and Sides (Section 5.1: "A bare number under a key that takes a
  /// plain number … is complete"), the caller's call the way [pressUnit]
  /// takes [holdsLengthOnly]. [readsDegrees] is true under Pitch, whose
  /// plain number is an angle (rule 4.10), and on an Imperial phone a plain
  /// Pitch number from 1 to 24 is a rise per 12in of run instead
  /// ([ValueChip.plainNumberReadsRise]; product decision of 6 December
  /// 2026). Every named size but Height — Length, Width, Rise, Run, Radius,
  /// Diameter and Diag — is refused while the tape holds [typedAreaOnItsOwn],
  /// since only Height goes with a typed area
  /// ([TapeRefusal.onlyHeightGoesWithAnArea]; rows 597 and 619, Case 3).
  /// Every named size, Height too, is refused while the tape holds a
  /// [volumeOnItsOwn] ([TapeRefusal.noSizeGoesWithAVolume]).
  ///
  /// Every key that leaves the chip — a function key, an operator, =, the
  /// bracket key — first closes a fraction typed right after whole inches as
  /// inches (5ft 7in 1/2 reads 5ft 7-1/2in) and refuses a fraction still
  /// waiting for its unit key with "Finish the fraction. Press a unit key"
  /// (Section 6; owner decisions of 4 October 2026).
  ///
  /// [Pitch] asks, then cycles (Section 3.1, the Pitch key; Section 8;
  /// walkthrough 17.2): pressed while the tape holds a pitch the rules can
  /// read — a finished Rise and Run, a bare number under Slope, a pitch
  /// typed under Pitch itself — it seals the chip and lands the pitch as
  /// inches of rise per 12in of run, 16in/12in, or the Too large error chip
  /// when that rise is past [Quantity.largestShown] (Section 5.3); pressed
  /// on a pitch answer
  /// it cycles the spelling, in/12in → degrees → % grade → in/12in, as
  /// [cyclePitchSpelling] does for the "Pitch written as" pill. Nothing is
  /// recomputed: one ratio is rendered three ways (rule 4.10).
  TapeOutcome pressFunctionKey(
    String key, {
    bool keyWantsUnit = true,
    bool readsDegrees = false,
  }) {
    if (editing != null) {
      return _leavingEdit(
        (tape) => tape.pressFunctionKey(
          key,
          keyWantsUnit: keyWantsUnit,
          readsDegrees: readsDegrees,
        ),
      );
    }
    if (openBracket != null) return _namedKeyRefusedInABracket;
    if (_refusedOnAPercent() case final refusal?) return refusal;
    if (_namedSizeKeys.contains(key) &&
        volumeOnItsOwn != null &&
        !_endsOnAHalfTypedValue) {
      return TapeKeyRefused(TapeRefusal.noSizeGoesWithAVolume, key);
    }
    if (_goesBesideATypedAreaOnly.contains(key) &&
        typedAreaOnItsOwn != null &&
        !_endsOnAHalfTypedValue) {
      return TapeKeyRefused(TapeRefusal.onlyHeightGoesWithAnArea, key);
    }
    final chip = active;
    final plainNumberReadsRise =
        key == PlainNumberKeys.pitch &&
        preferences.system == MeasurementSystem.imperial;
    if (chip != null && chip.entry.isEmpty) {
      return _replaceLast(
        chip.copyWith(
          key: () => key,
          keyWantsUnit: keyWantsUnit,
          readsDegrees: readsDegrees,
          plainNumberReadsRise: plainNumberReadsRise,
        ),
      );
    }
    if (key == PlainNumberKeys.pitch && chip == null && _endsOnAPitchAnswer) {
      return cyclePitchSpelling();
    }
    final tape = _withFractionClosedAsInches();
    if (tape._unfinished case final refusal?) return refusal;
    if (key == PlainNumberKeys.pitch) {
      if (tape._pitchTheRulesRead case final pitch?) {
        if (tape.chips.lastOrNull ==
            const ErrorChip(CalculationError.outOfRange)) {
          return const TapeRefused(TapeRefusal.noPitchToCycle);
        }
        return TapeChanged(
          tape.append(
            tape._landedAnswer(
              DeterministicRules.pitchRiseKey,
              pitch.spelledAs(AngleSpelling.risePerFoot),
            ),
          ),
        );
      }
    }
    return TapeChanged(
      tape._sealed().append(
        ValueChip(
          key: key,
          keyWantsUnit: keyWantsUnit,
          readsDegrees: readsDegrees,
          plainNumberReadsRise: plainNumberReadsRise,
        ),
      ),
    );
  }

  /// The "Pitch written as" pill (Section 8: "Pressing Pitch cycles the
  /// three spellings; the Pitch written as pill does the same on the
  /// result"): the pitch answer the tape ends on is re-spelled in place,
  /// in/12in → degrees → % grade → in/12in, under the label of the new
  /// spelling. Refused when the tape does not end on a pitch answer. A
  /// spelling the formatter cannot write, a grade or a rise per 12in past
  /// [Quantity.largestShown] for a pitch a hair under 90°, lands the Too
  /// large error chip in its place, as a trig answer past the limit does
  /// (Section 5.3), so the screen never draws a number it cannot write.
  TapeOutcome cyclePitchSpelling() {
    if (chips.lastOrNull case ResultChip(
      :final key,
      value: final Angle pitch,
      :final operator,
    ) when DeterministicRules.isPitchKey(key)) {
      final spelling = pitch.spelling.nextPitchSpelling;
      final spelled = pitch.spelledAs(spelling);
      if (formatter.isTooLarge(spelled)) {
        return _replaceLastChip(const ErrorChip(CalculationError.outOfRange));
      }
      return _replaceLastChip(
        ResultChip(
          key: DeterministicRules.pitchKeyFor(spelling),
          value: spelled,
          operator: operator,
        ),
      );
    }
    return const TapeRefused(TapeRefusal.noPitchToCycle);
  }

  bool get _endsOnAPitchAnswer => switch (chips.lastOrNull) {
    ResultChip(:final key, value: Angle()) => DeterministicRules.isPitchKey(
      key,
    ),
    _ => false,
  };

  Angle? get _pitchTheRulesRead {
    for (final answer in const DeterministicRules().answersFor(
      namedValues,
      formatter: formatter,
    )) {
      if (DeterministicRules.isPitchKey(answer.key)) {
        if (answer.value case final Angle pitch) return pitch;
      }
    }
    return null;
  }

  Tape _withInchPartClosed() {
    final chip = active;
    if (chip == null || !chip.entry.openInchPartFitsAFoot) return this;
    return switch (chip.entry.closeWith(Unit.inch)) {
      EntryChanged(:final buffer) => _replaceActive(
        chip.copyWith(entry: buffer),
      ),
      EntryOutcome() => this,
    };
  }

  Tape _withFractionClosedAsInches() {
    final chip = active;
    if (chip == null) return this;
    final closed = chip.entry.withFractionClosedAsInches;
    if (identical(closed, chip.entry)) return this;
    return _replaceActive(chip.copyWith(entry: closed));
  }

  TapeOutcome? get _unfinished {
    final chip = active;
    if (chip != null && chip.asksAnUndefinedTrig && !_stepsFollowTheEdit) {
      return const TapeRefused(TapeRefusal.trigCannotAnswer);
    }
    if (editing case (
      :final index,
      chip: ValueChip(:final operator, entry: EntryBuffer(isEmpty: true)),
    ) when _nextStepNeedsTheChipAt(index, hasOperator: operator != null)) {
      return const TapeRefused(TapeRefusal.typeANewFirstValue);
    }
    if (chip == null || chip.isReadable) return null;
    if (chip.entry.endsWithFractionAfterFeet) {
      return const TapeEntryRefused(EntryRefusal.fractionAfterFeetNeedsInch);
    }
    if (chip.entry.endsWithUnitlessFraction) {
      return const TapeEntryRefused(EntryRefusal.fractionNeedsUnit);
    }
    return const TapeRefused(TapeRefusal.finishThisValueFirst);
  }

  bool get _endsOnAHalfTypedValue => switch (active) {
    final chip? when !chip.entry.isEmpty =>
      _withFractionClosedAsInches()._unfinished != null,
    _ => false,
  };

  bool get _takesTheNextDigit => switch (active) {
    ValueChip(exactValue: Angle()) => false,
    final chip? => !chip.entry.isEmpty && !_takesNoMoreDigits(chip),
    null => false,
  };

  bool _takesNoMoreDigits(ValueChip chip) =>
      chip.entry.endsWithClosedInchFraction || _isARoundedLength(chip);

  bool _isARoundedLength(ValueChip chip) =>
      switch ((chip.exactValue, parser.parse(chip.entry.tokens))) {
        (Length(:final inches), Length(inches: final shown)) => inches != shown,
        _ => false,
      };

  bool get _stepsFollowTheEdit => switch (editing) {
    (:final index, chip: _) =>
      index < chips.length - 1 &&
          !_isAnEmptyStep(chips[index + 1]) &&
          (chips[index + 1] is ResultChip ||
              _needsAValueBefore(chips[index + 1])),
    null => false,
  };

  /// A digit or a decimal point goes into the active chip, or starts a bare
  /// one when nothing is active. A second decimal point types degrees,
  /// minutes and seconds (rule 4.10: 23.16.45 is 23°16'45") where the chip
  /// takes an angle ([ValueChip.takesAnAngle]), and is refused under a key
  /// that does not (Section 5.4, "A second decimal point makes an angle").
  /// An angle recalled from the drawer is a finished value, never a typed
  /// start that later digits join (rule 4.16): the digit seals it and
  /// starts a chip of its own, as a digit after any finished value does;
  /// reopened in place by a tap it has no end to start that chip at, so
  /// the digit is refused ([EntryRefusal.alreadyAnAngle]) and ⌫ retypes it.
  /// A digit after a fraction the Inch key closed starts a chip of its own
  /// too (3/4in then 5 is two chips; rule 4.5, decision tree row 84), where
  /// a digit after whole feet or whole inches goes on with the compound
  /// (12ft 5, 7in 1/2); reopened in place by a tap it has no end to start
  /// that chip at, so the digit is refused ([TapeDigitRefused] after an inch
  /// fraction, [TapeRefusal.addAnOperatorFirst] after a rounded length) and
  /// the edit stays open (rule 4.8; row 642). A digit after a converted length
  /// that was rounded starts a chip of its own the same way, because joined
  /// to the number on screen it would lose the stored value: Width 18 Feet
  /// 8 Inch Yards, then 22 Feet is Width 6.222yd and 22ft, not one value of
  /// 40ft 8in (decision tree rows 335 and 755; "Two values never combine on
  /// their own"). A last value a tap sealed takes the
  /// next digit as if it were still typed, as ⌫ reopens it: 5 + 3, a tap on +3
  /// twice, then 4 reads 5 | +34, and ⌫ takes the 4 back; one that ends in an
  /// inch fraction, was rounded or holds an angle still starts a chip of its
  /// own. A closed bracket at the end of the tape takes no digit
  /// ([TapeRefusal.addAnOperatorFirst]) unless a chip before it is being
  /// edited, which the digit goes into.
  TapeOutcome typeDigit(String digit) {
    if (openBracketIndex case final index?) {
      final bracket = chips[index] as BracketChip;
      if (_with(bracket.inner).active case final chip?
          when _takesNoMoreDigits(chip)) {
        return const TapeRefused(TapeRefusal.addAnOperatorFirst);
      }
      return _typedInside(index, (inner) => inner.typeDigit(digit));
    }
    if (_refusedOnAPercent() case final refusal?) return refusal;
    if (editing == null && _endsWithClosedBracket) {
      return const TapeRefused(TapeRefusal.addAnOperatorFirst);
    }
    if (editing == null && active == null) {
      if (chips.lastOrNull case final ValueChip sealed) {
        final reopened = _with([
          ...chips.sublist(0, chips.length - 1),
          _reactivated(sealed),
        ]);
        if (reopened._takesTheNextDigit) return reopened.typeDigit(digit);
      }
    }
    if (active case ValueChip(exactValue: Angle())) {
      if (editing != null) {
        return const TapeEntryRefused(EntryRefusal.alreadyAnAngle);
      }
      return _sealed().typeDigit(digit);
    }
    // TODO: [CA-1719] Say in an Alert why the digit is refused in an edit,
    // and name a key that works there, as ⌫ does.
    // https://ripplearc.youtrack.cloud/issue/CA-1719
    if (active case final chip? when _takesNoMoreDigits(chip)) {
      if (editing != null) {
        return chip.entry.endsWithClosedInchFraction
            ? TapeDigitRefused(digit)
            : const TapeRefused(TapeRefusal.addAnOperatorFirst);
      }
      return _sealed().typeDigit(digit);
    }
    final chip = active ?? const ValueChip();
    return _entry(
      chip,
      chip.entry.typeDigit(digit, readsAngles: chip.takesAnAngle),
    );
  }

  /// The D:M:S key (Section 3.5), one segment per press: 38 [D:M:S] 30
  /// [D:M:S] 45 types 38°30'45", the second decimal point made visible
  /// (walkthrough 16.3). It reads the number being typed under the same
  /// keys the point does ([ValueChip.takesAnAngle]); a value with a unit is
  /// refused ([TapeRefusal.dmsNeedsAPlainAngle]: "D:M:S is an angle format,
  /// not a length"), and with nothing typed the key asks for a number.
  ///
  /// On a finished angle answer the same key converts: Arcsine 31.45° reads
  /// 31°26'56" and back, the value untouched (Section 6, "Conversions
  /// offered": angle answers offer their D:M:S spelling). A pitch answer,
  /// whichever of its three spellings is on the display, is left as it is
  /// and the key says why ([TapeRefusal.pitchHasNoDms]): D:M:S is not a
  /// pitch reading, and the Pitch key cycles the three that are (Section
  /// 8). Inside a bracket the key is refused, as a function key is, and on
  /// a count typed under Sides it is refused as a trig key is there
  /// ([TapeRefusal.sidesIsNotAnAngle]). An angle whose other spelling is
  /// above the limit keeps the one it has, as a unit key leaves a length:
  /// 19,999,999°59'59" would read 20,000,000°.
  TapeOutcome pressDmsKey() {
    if (openBracket != null) return _namedKeyRefusedInABracket;
    if (_refusedOnAPercent() case final refusal?) return refusal;
    final chip = active;
    if (chip == null) {
      return switch (chips.lastOrNull) {
        ResultChip(:final key) when DeterministicRules.isPitchKey(key) =>
          const TapeRefused(TapeRefusal.pitchHasNoDms),
        ResultChip(value: final Angle angle)
            when formatter.isTooLarge(_respelledAngle(angle)) =>
          const TapeEntryRefused(EntryRefusal.tooLarge),
        ResultChip(value: final Angle angle, :final key, :final operator) =>
          _replaceLastChip(
            ResultChip(
              key: key,
              value: _respelledAngle(angle),
              operator: operator,
            ),
          ),
        _ => const TapeRefused(TapeRefusal.typeANumberFirst),
      };
    }
    if (chip.entry.isEmpty) {
      return const TapeRefused(TapeRefusal.typeANumberFirst);
    }
    if (chip.exactValue case final Angle recalled) {
      final angle = _respelledAngle(recalled);
      if (formatter.isTooLarge(angle)) {
        return const TapeEntryRefused(EntryRefusal.tooLarge);
      }
      final entry = AngleMemory.spelledAnswer(angle, formatter: formatter);
      if (entry == null) return TapeChanged(this);
      return _replaceLast(
        chip.copyWith(
          entry: entry,
          exact: () => (value: angle, spelled: entry),
        ),
      );
    }
    if (chip.entry.tokens.any((token) => token.unit != null)) {
      return const TapeRefused(TapeRefusal.dmsNeedsAPlainAngle);
    }
    if (_isTypingASidesCount) {
      return const TapeRefused(TapeRefusal.sidesIsNotAnAngle);
    }
    if (!chip.takesAnAngle) {
      return const TapeEntryRefused(EntryRefusal.secondDecimalPoint);
    }
    return _entry(chip, chip.entry.closeDegreesMinutesSeconds());
  }

  bool get _isTypingASidesCount => switch (active) {
    final chip? => chip.key == PlainNumberKeys.sides && !chip.entry.isEmpty,
    null => false,
  };

  /// A remembered angle tapped on the strip (rule 4.16; S118): typed into
  /// the empty chip the key opened, spelling intact, so [Pitch] after
  /// [SIN] 38 [D:M:S] 03 = reads Pitch 38°03'00". A recalled answer keeps its
  /// full precision behind the digits on screen, the way a converted value
  /// does ([ValueChip.exact]). The chip must be empty and under a key that
  /// takes an angle ([AngleMemory.keyTakesAnAngle]); anywhere else the tap
  /// is refused, since the memory chip is not shown there. A negative angle
  /// is refused into Pitch, which keeps its old value
  /// ([TapeRefusal.pitchNeedsAnAngleOfZeroOrMore]), where 0° goes in
  /// (decision tree rows 263 and 428); a forward trig key takes both. A
  /// recalled value is finished: a digit after it starts a new chip rather
  /// than joining it ([typeDigit]), a unit key is refused on it
  /// ([pressUnit]), and ⌫ removes it whole ([backspace]).
  TapeOutcome recall(RememberedAngle angle) {
    final chip = active;
    if (chip != null && chip.entry.isEmpty) {
      if (chip.key case final key? when AngleMemory.keyTakesAnAngle(key)) {
        if (key == PlainNumberKeys.pitch) {
          if (angle.value.degrees < 0) {
            return const TapeRefused(TapeRefusal.pitchNeedsAnAngleOfZeroOrMore);
          }
          if (angle.value.degrees >= _degreesInARightAngle) {
            return const TapeRefused(
              TapeRefusal.pitchNeedsAnAngleUnderARightAngle,
            );
          }
        }
        return _replaceLast(
          chip.copyWith(
            entry: angle.entry,
            exact: () => (value: angle.value, spelled: angle.entry),
          ),
        );
      }
    }
    return const TapeRefused(TapeRefusal.noChipToRecallInto);
  }

  /// The Read-as pill (term 2.14; rule 4.10): the other reading of a bare
  /// number that could reasonably be read two ways, or `null` when nothing
  /// asks. The pill shows the reading the calculator chose and names where
  /// the next tap goes; [reInput] takes it.
  ///
  /// A number being read as degrees offers its D:M:S reading, 38.30 as
  /// 38°30' (walkthrough 16.4): the number under a forward trig key, after
  /// an operator too (5 × [SIN] 12.1 offers 12°01'), and the number a
  /// postfix trig key answered, where the pill reads "Re-input" because the
  /// answer is rebuilt (S91). The pill offers readings only for the number
  /// on the display (term 2.14): once ÷ has moved on from the 12.1 of [SIN]
  /// 12.1 ÷ 3.5 the display shows 3.5, so no pill names the 12.1, and a
  /// plain number added to an angle answer ([ACOS] 0.5 + 12.1) gets no
  /// pill, because it can only be degrees. An open keypad is not context: a
  /// bare 38.30 with no key offers nothing, and an inverse trig key never
  /// asks, since a ratio has no minutes. A D:M:S reading offers the way
  /// back while its seconds are still empty; once they are typed the
  /// reading is settled. The pill shows only when the other reading gives
  /// an answer under the key, and a D:M:S reading of 90° or more is never
  /// offered, under any forward key (owner decision of 18 October 2026):
  /// 89.60 would read 90°00', which has no tangent, and under SIN or COS
  /// the same reading is not offered either; nothing says so (term 2.14).
  /// A decimal with only zeros after the point (12.00, 0.0) has no other
  /// reading, since 12°00' is 12°, so it gets no pill either.
  ///
  /// Under Slope the pill offers the ratio where both readings are
  /// realistic, between 0 and 2 (0.65 → 65%; above 2 it never asks), and
  /// then the way back. Under Pitch it offers the other plausible reading,
  /// degrees or inches of rise per 12in of run, and then the way back
  /// (8.45° → 8.45in/12in → 8.45°); it never offers D:M:S, which is not a
  /// pitch reading (decision tree rows 197 and 260), nor the roof nobody
  /// could frame (over 24in/12in, the same line Slope draws at a ratio of
  /// 2; a number the Inch key made that steep gets no pill either). A D:M:S
  /// opened by a
  /// second point keeps the way back to the degrees its digits were typed
  /// as (8.45. offers 8.45°). A number still ending in its point, an angle
  /// typed with the D:M:S key, a fraction, a squared inch, or a length in
  /// feet or metres asks nothing. The rise the pill reads a bare number as is not a unit the
  /// user typed: a digit after the tap continues the number (6in/12in then
  /// 5 is 65, read by default as 65°).
  ///
  /// On a Pitch chip typed on an Imperial phone a plain number from 1 to
  /// 24 already reads as a rise ([ValueChip.readsPlainNumberAsRise]), so
  /// the pill offers degrees first, 8in/12in → 8°, and then walks the same
  /// readings, where degrees come back as the pill's own reading, not the
  /// rise the plain number would read as again; a digit or ⌫ after a tap
  /// gives the number its default reading back. The pill hides while a
  /// later chip is typed and shows again when a tap reopens the Pitch
  /// chip, with the text it had (product decision of 6 December 2026). A
  /// reopened chip asks only when its number is a plain 1 to 24 with no
  /// unit typed, as typed or as the pill re-read it; no other reopened
  /// chip asks (Pitch 0.5, Pitch 6 Inch or Pitch 25 asks nothing).
  ReadAsOffer? get readAsOffer {
    if (openBracket != null) return null;
    if (editing case (:final index, :final chip)) {
      if (!_holdsAPlainRise(chip) || _holdsARecalledAngle(chip)) {
        return null;
      }
      return _pitchOffer(index, chip);
    }
    if (_chipReadAsDegrees case (:final index, :final chip)) {
      return _holdsARecalledAngle(chip) ? null : _angleOffer(index, chip);
    }
    final chip = active;
    if (chip == null || _holdsARecalledAngle(chip)) return null;
    final index = chips.length - 1;
    return switch (chip.key) {
      PlainNumberKeys.slope => _slopeOffer(index, chip),
      PlainNumberKeys.pitch => _pitchOffer(index, chip),
      _ => null,
    };
  }

  /// Takes the Read-as pill ([readAsOffer]): the chip is re-read from the
  /// digits as they were typed, never converted (30.45 becomes 30°45', a
  /// different angle, not 30°27'), so a full lap comes home to exactly what
  /// was typed. A trig answer standing after the chip was computed from
  /// the old reading and is rebuilt on the new one (38.30 [SIN] 0.619779
  /// becomes 0.622515); the pill is never offered where the new reading
  /// has no answer, so the rebuild never removes a chip ([readAsOffer]).
  /// On a reopened chip the edit stays open and every result after it
  /// recomputes, as a digit typed there does (rule 4.8).
  TapeOutcome reInput() {
    final offer = readAsOffer;
    if (offer == null) return const TapeRefused(TapeRefusal.nothingToReInput);
    final index = offer.chipIndex;
    if (chips[index] case final ValueChip chip) {
      if (editing != null) {
        return _changedActive(
          chip.copyWith(entry: offer.next, exact: () => null),
        );
      }
      final before = _with([
        ...chips.sublist(0, index),
        chip.copyWith(
          entry: offer.next,
          exact: () => null,
          poundsPerTon: () => null,
        ),
      ]);
      if (offer.rebuildsAnAnswer) {
        if (chips.lastOrNull case final ResultChip answer) {
          return TapeChanged(
            _with([...before.chips, ?before.rebuiltTrigAnswer(answer)]),
          );
        }
      }
      return TapeChanged(before);
    }
    return const TapeRefused(TapeRefusal.nothingToReInput);
  }

  ({int index, ValueChip chip})? get _chipReadAsDegrees {
    final chip = active;
    if (chip == null) {
      if (chips.length < 2 || !_answersForwardTrig(chips.length - 1)) {
        return null;
      }
      return switch (chips[chips.length - 2]) {
        final ValueChip operand when _isSoloForwardTrig(operand) => (
          index: chips.length - 2,
          chip: operand,
        ),
        _ => null,
      };
    }
    final index = chips.length - 1;
    return _isSoloForwardTrig(chip) ? (index: index, chip: chip) : null;
  }

  bool _isSoloForwardTrig(ValueChip chip) =>
      _isSolo(chip) && chip.trigFunction?.isInverse == false;

  bool _answersForwardTrig(int index) =>
      index < chips.length &&
      switch (chips[index]) {
        ResultChip(:final key) => switch (TrigFunction.named(key)) {
          TrigFunction(isInverse: false) => true,
          _ => false,
        },
        _ => false,
      };

  static bool _isSolo(ValueChip chip) =>
      chip.entry.tokens.length == 1 &&
      chip.entry.tokens.single.unit == null &&
      chip.entry.tokens.single.denominator == null &&
      chip.entry.tokens.single.digits.isNotEmpty;

  ReadAsOffer? _angleOffer(int index, ValueChip chip) {
    final token = chip.entry.tokens.single;
    final rebuilds = _answersForwardTrig(index + 1);
    if (token.isDegreesMinutesSeconds) {
      if (token.typedAs case final typed?) {
        return _answered(
          chip,
          ReadAsOffer(
            chipIndex: index,
            from: NumberReading.degreesMinutesSeconds,
            to: NumberReading.degrees,
            next: _plain(typed, startedWithPoint: token.startedWithPoint),
            rebuildsAnAnswer: rebuilds,
          ),
        );
      }
      return null;
    }
    if (token.digits.endsWith('.')) return null;
    if (_decimalsAreAllZeros(token.digits)) return null;
    final promoted = _readAsDegreesMinutesSeconds(
      token.digits,
      startedWithPoint: token.startedWithPoint,
    );
    if (promoted == null) return null;
    if (promoted.tokens.single.value >= _degreesInARightAngle) return null;
    return _answered(
      chip,
      ReadAsOffer(
        chipIndex: index,
        from: NumberReading.degrees,
        to: NumberReading.degreesMinutesSeconds,
        next: promoted,
        rebuildsAnAnswer: rebuilds,
      ),
    );
  }

  ReadAsOffer? _answered(ValueChip chip, ReadAsOffer offer) {
    final reRead = chip.copyWith(entry: offer.next, exact: () => null);
    if (reRead.asksAnUndefinedTrig) return null;
    return offer;
  }

  static const int _degreesInARightAngle = 90;

  static bool _decimalsAreAllZeros(String digits) {
    final point = digits.indexOf('.');
    if (point < 0) return false;
    final decimals = digits.substring(point + 1);
    return decimals.isNotEmpty &&
        decimals.split('').every((digit) => digit == '0');
  }

  ReadAsOffer? _slopeOffer(int index, ValueChip chip) {
    if (!_isSolo(chip)) return null;
    final token = chip.entry.tokens.single;
    if (token.isDegreesMinutesSeconds || token.digits.endsWith('.')) {
      return null;
    }
    if (token.typedAs case final typed?) {
      return ReadAsOffer(
        chipIndex: index,
        from: NumberReading.ratio,
        to: NumberReading.grade,
        next: _plain(typed, startedWithPoint: token.startedWithPoint),
      );
    }
    final grade = token.value;
    if (grade <= 0 || grade > ReadAsOffer.largestSlopeRatio) return null;
    return ReadAsOffer(
      chipIndex: index,
      from: NumberReading.grade,
      to: NumberReading.ratio,
      next: EntryBuffer(
        List.unmodifiable([
          Token(
            digits: _shiftedByAHundred(token.digits),
            typedAs: token.digits,
            startedWithPoint: token.startedWithPoint,
          ),
        ]),
      ),
    );
  }

  ReadAsOffer? _pitchOffer(int index, ValueChip chip) {
    if (chip.entry.tokens.length != 1) return null;
    final token = chip.entry.tokens.single;
    if (token.denominator != null || token.digits.isEmpty) return null;
    if (token.unit != null && (token.unit != Unit.inch || token.power != 1)) {
      return null;
    }
    if (token.isDegreesMinutesSeconds) {
      if (token.typedAs case final typed?) {
        return ReadAsOffer(
          chipIndex: index,
          from: NumberReading.degreesMinutesSeconds,
          to: NumberReading.degrees,
          next: _plain(typed, startedWithPoint: token.startedWithPoint),
        );
      }
      return null;
    }
    final raw = token.typedAs ?? token.digits;
    if (chip.readsPlainNumberAsRise) {
      return ReadAsOffer(
        chipIndex: index,
        from: NumberReading.risePerFoot,
        to: NumberReading.degrees,
        next: _readAsDegrees(raw, startedWithPoint: token.startedWithPoint),
      );
    }
    if (raw.endsWith('.') || !_isARoofSomeoneCouldFrame(raw)) return null;
    if (token.unit == Unit.inch) {
      return ReadAsOffer(
        chipIndex: index,
        from: NumberReading.risePerFoot,
        to: NumberReading.degrees,
        next: chip.plainNumberReadsRise
            ? _readAsDegrees(raw, startedWithPoint: token.startedWithPoint)
            : _plain(raw, startedWithPoint: token.startedWithPoint),
      );
    }
    return ReadAsOffer(
      chipIndex: index,
      from: NumberReading.degrees,
      to: NumberReading.risePerFoot,
      next: EntryBuffer(
        List.unmodifiable([
          Token(
            digits: raw,
            unit: Unit.inch,
            typedAs: raw,
            startedWithPoint: token.startedWithPoint,
          ),
        ]),
      ),
    );
  }

  bool _isARoofSomeoneCouldFrame(String raw) {
    final rise = double.tryParse(raw);
    if (rise == null || rise <= 0 || rise > ReadAsOffer.largestRisePerFoot) {
      return false;
    }
    final length = parser.parse([Token(digits: raw, unit: Unit.inch)]);
    return length is Length && length.ticks > 0;
  }

  static bool _holdsARecalledAngle(ValueChip chip) => chip.exactValue is Angle;

  static bool _holdsAPlainRise(ValueChip chip) {
    if (!chip.plainNumberReadsRise || chip.entry.tokens.length != 1) {
      return false;
    }
    final token = chip.entry.tokens.single;
    if (token.unit != null && token.typedAs == null) return false;
    final rise = double.tryParse(token.typedAs ?? token.digits);
    return rise != null &&
        rise >= ValueChip.smallestPlainRise &&
        rise <= ReadAsOffer.largestRisePerFoot;
  }

  static EntryBuffer _plain(String digits, {bool startedWithPoint = false}) =>
      EntryBuffer(
        List.unmodifiable([
          Token(digits: digits, startedWithPoint: startedWithPoint),
        ]),
      );

  static EntryBuffer _readAsDegrees(
    String digits, {
    required bool startedWithPoint,
  }) => EntryBuffer(
    List.unmodifiable([
      Token(
        digits: digits,
        typedAs: digits,
        startedWithPoint: startedWithPoint,
      ),
    ]),
  );

  static EntryBuffer? _readAsDegreesMinutesSeconds(
    String digits, {
    required bool startedWithPoint,
  }) {
    if (!digits.contains('.')) return null;
    final typed = _plain(digits, startedWithPoint: startedWithPoint);
    return switch (typed.typeDigit('.', readsAngles: true)) {
      EntryChanged(:final buffer) => buffer,
      EntryOutcome() => null,
    };
  }

  static String _shiftedByAHundred(String digits) {
    final point = digits.indexOf('.');
    final whole = point < 0 ? digits : digits.substring(0, point);
    final fraction = (point < 0 ? '' : digits.substring(point + 1)).padRight(
      2,
      '0',
    );
    final shifted = '$whole${fraction.substring(0, 2)}'.replaceFirst(
      RegExp(r'^0+(?=\d)'),
      '',
    );
    final rest = fraction.substring(2);
    return rest.isEmpty ? shifted : '$shifted.$rest';
  }

  Angle _respelledAngle(Angle angle) => switch (angle.spelling) {
    AngleSpelling.degreesMinutesSeconds => angle.spelledAs(
      AngleSpelling.degrees,
    ),
    AngleSpelling.degrees ||
    AngleSpelling.risePerFoot ||
    AngleSpelling.grade => angle.spelledAs(AngleSpelling.degreesMinutesSeconds),
  };

  /// [/] goes into the active chip. A recalled angle is a finished value
  /// (rule 4.16), so the key is refused on it as the unit keys are: 45
  /// recalled under Pitch never becomes the typed start of 45/2in.
  TapeOutcome typeFraction() {
    if (openBracketIndex case final index?) {
      return _typedInside(index, (inner) => inner.typeFraction());
    }
    if (_refusedOnAPercent() case final refusal?) return refusal;
    final chip = active;
    if (chip == null) return const TapeRefused(TapeRefusal.nothingBeingTyped);
    if (_holdsARecalledAngle(chip)) {
      return const TapeEntryRefused(EntryRefusal.alreadyAnAngle);
    }
    return _entry(chip, chip.entry.typeFraction());
  }

  /// A unit key closes the number being typed, or converts and raises a
  /// finished value (rule 4.3). Straight after a result with a unit it
  /// converts the result in place, and keeps its dimension: Calc 10ft then
  /// [Feet] is refused rather than raised, and so is the key an area or a
  /// volume result is already in, Calc 120ft² then [Feet]
  /// ([UnitLadder.pressOnResult]; decision tree row 653). A conversion that
  /// would carry the result above [Quantity.largestShown] in the new unit is
  /// refused as Too large and the result keeps its unit (Section 5.1): Calc
  /// 9,007,200m³ then [mm] stays in m³. [holdsLengthOnly] is true under
  /// a key that can only hold a length. [takesAGrade] is true under
  /// Slope, whose bare number is a % grade (rule 4.10), so every unit is
  /// refused there (Section 5.4, "A slope is a % grade, not a length") and
  /// [Slope] 6 [Feet] or [Lbs] never reads 6ft or 6lbs. [takesACount] is
  /// true under Sides, which takes a count, so every unit is refused there
  /// and Sides 6 [Feet] [Feet] never reads 6ft². Pitch takes a
  /// length as inches of rise per 12in of run (rule 4.10), and [Inch] on a
  /// rise in 12 closed with Inch is refused as on [Pitch] 6 [Inch]
  /// ([UnitKeyRefusal.keepsLength]): [Pitch] 6/12 [Inch] [Inch] keeps
  /// 6in/12in, never 6in² (Section 5, a unit pressed again "at any time
  /// under Pitch"; decision tree rows 456 and 622). An angle typed
  /// as degrees, minutes and seconds is refused a unit under any key
  /// (Section 5.4, "That value is already an angle"), and so is an angle
  /// recalled from the drawer in either spelling: a recalled value is
  /// finished, and a unit would make it a typed start (rule 4.16). A
  /// closed bracket at the end of the tape takes no unit
  /// ([TapeRefusal.groupCannotTakeUnit]) unless a chip before it is being
  /// edited, which the unit goes onto. A unit key that would carry the
  /// number above [Quantity.largestShown] in the new unit is refused as Too
  /// large, like a typed digit, and the value stays as it was (Section 5.1;
  /// CA-1365): 15000000 [Ft] then [In] keeps 15000000ft, and 19999999 [Ft]
  /// 13 then [In] keeps 19999999ft 13, since the carry would read 20000000ft
  /// 1in ([EntryBuffer.closeWith] refuses the carry itself).
  TapeOutcome pressUnit(
    Unit unit, {
    bool holdsLengthOnly = false,
    bool takesAGrade = false,
    bool takesACount = false,
  }) {
    if (openBracketIndex case final index?) {
      return _typedInside(
        index,
        (inner) => inner.pressUnit(
          unit,
          holdsLengthOnly: holdsLengthOnly,
          takesAGrade: takesAGrade,
          takesACount: takesACount,
        ),
      );
    }
    if (_refusedOnAPercent(isUnit: true) case final refusal?) return refusal;
    if (editing == null && _endsWithClosedBracket) {
      return const TapeRefused(TapeRefusal.groupCannotTakeUnit);
    }
    final chip = active;
    if (chip != null && chip.entry.isEmpty) {
      return const TapeRefused(TapeRefusal.typeANumberFirst);
    }
    if (chip == null) {
      final last = chips.isEmpty ? null : chips.last;
      if (last is ResultChip && last.value is! Scalar) {
        return _convertResult(last, unit);
      }
      return TapeRefused(
        _hasResult
            ? TapeRefusal.unitsApplyWhileTyping
            : TapeRefusal.typeANumberFirst,
      );
    }
    if (_holdsARecalledAngle(chip)) {
      return const TapeEntryRefused(EntryRefusal.alreadyAnAngle);
    }
    if (chip.entry.isDegreesMinutesSeconds) {
      return const TapeEntryRefused(EntryRefusal.alreadyAnAngle);
    }
    if (chip.trigFunction != null) {
      return const TapeRefused(TapeRefusal.trigTakesAnAngle);
    }
    if (takesAGrade) return const TapeRefused(TapeRefusal.slopeTakesAGrade);
    if (takesACount) return const TapeRefused(TapeRefusal.sidesTakesACount);
    if (chip.entry.isOpen) {
      return _keptWhileTheChainHolds(
        _entry(
          chip,
          chip.entry.closeWith(
            unit,
            editing: editing != null,
            holdsLengthOnly: holdsLengthOnly,
          ),
        ),
      );
    }
    if (chip.readsRiseInTwelve && chip.entry.tokens.single.unit == unit) {
      return const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.keepsLength));
    }
    final value = chip.value(parser);
    if (value == null) {
      return const TapeUnitRefused(
        UnitKeyRefused(UnitKeyRefusal.cannotConvert),
      );
    }
    final outcome = ladder.press(
      tokens: chip.entry.tokens,
      value: value,
      key: unit,
      holdsLengthOnly: holdsLengthOnly,
    );
    if (outcome case UnitKeyRaised(
      :final value,
    ) when chip.key == null && chip.operator == null) {
      if (_refusedBesideNamedSizes(value) case final refusal?) return refusal;
    }
    return switch (outcome) {
      UnitKeyConverted(:final value) when formatter.isTooLarge(value) =>
        const TapeEntryRefused(EntryRefusal.tooLarge),
      UnitKeyConverted(:final value, :final tokens) ||
      UnitKeyRaised(:final value, :final tokens) => _keptWhileTheChainHolds(
        _replaceLast(_respelled(chip, value, tokens)),
      ),
      UnitKeyRefused() => TapeUnitRefused(outcome),
    };
  }

  TapeOutcome? _refusedBesideNamedSizes(Quantity raised) {
    final sizes = namedSizes;
    final besideHeightAlone =
        sizes.length == 1 && sizes.single.key == DimensionKey.height.id;
    return switch (raised) {
      Area() when sizes.isNotEmpty && !besideHeightAlone => const TapeRefused(
        TapeRefusal.areaBesideNamedSizes,
      ),
      Volume() when besideHeightAlone => const TapeRefused(
        TapeRefusal.volumeBesideHeight,
      ),
      _ => null,
    };
  }

  TapeOutcome _keptWhileTheChainHolds(TapeOutcome outcome) {
    if (editing == null) return outcome;
    if (outcome case TapeChanged(:final tape)) {
      if (tape.editing case (:final index, :final chip)) {
        final start = tape._chainOf(index + 1).last;
        final chain = tape._chainAround(start, index);
        if (evaluator.fold(chain)
            case ChainFailed(error: CalculationError.dimensionError) &&
                final failure) {
          return TapeEditFailed(
            failure,
            edited: chip,
            workedFrom: _workedFromAnEdit(chain, index - start),
          );
        }
      }
    }
    return outcome;
  }

  List<TapeChip> _chainAround(int start, int index) {
    var end = index;
    while (end + 1 < chips.length &&
        _leadsOn(chips[end + 1]) &&
        !_isAnEmptyStep(chips[end + 1])) {
      end++;
    }
    return chips.sublist(start, end + 1);
  }

  List<TapeChip> _workedFromAnEdit(List<TapeChip> chain, int edited) {
    var failsAt = 1;
    while (evaluator.fold(chain.sublist(0, failsAt)) is! ChainFailed) {
      failsAt++;
    }
    final left = chain.sublist(0, failsAt - 1);
    return edited < left.length && left.length > 1 ? left : const [];
  }

  static bool _leadsOn(TapeChip chip) => switch (chip) {
    ValueChip(:final operator) ||
    BracketChip(:final operator) ||
    ResultChip(:final operator) => operator != null,
    ErrorChip() => false,
  };

  static bool _lostItsLeftValue(TapeChip chip) => switch (chip) {
    ValueChip(followsARemovedResult: true) ||
    BracketChip(followsARemovedResult: true) => true,
    _ => false,
  };

  static bool _isMarkedCopyOf(TapeChip chip, TapeChip original) => switch ((
    chip,
    original,
  )) {
    (ValueChip(followsARemovedResult: true) && final copy, ValueChip()) =>
      copy.copyWith(followsARemovedResult: false) == original,
    (BracketChip(followsARemovedResult: true) && final copy, BracketChip()) =>
      copy.copyWith(followsARemovedResult: false) == original,
    _ => false,
  };

  static TapeChip _markedAsLost(TapeChip chip) => switch (chip) {
    ValueChip(operator: _?) => chip.copyWith(followsARemovedResult: true),
    BracketChip(operator: _?) => chip.copyWith(followsARemovedResult: true),
    _ => chip,
  };

  /// A conversion accepted from the strip (term 2.14; walkthrough 14.2)
  /// presses [shown]'s unit key and then reads the chip the way the strip
  /// chip was written ([QuantityFormatter.tokens]): 1m accepted as
  /// 3ft 3-3/8in reads 3ft 3-3/8in, accepted as 39-3/8in reads 39-3/8in,
  /// and 10bf accepted as 0.83ft³ reads 0.83ft³, where the unit key alone
  /// would read them as 3ft 3.37in, 39.37in and 0.8333ft³
  /// ([QuantitySpeller]; decision tree row 201; walkthrough 14.2: tapping
  /// "264in" turns the active chip into Length 264in, the text the chip
  /// showed, never a respelling of the same value). The exact value stays
  /// beside the reading (rule 4.15).
  TapeOutcome acceptConversion(
    Quantity shown, {
    bool holdsLengthOnly = false,
    bool takesAGrade = false,
  }) {
    final unit = switch (shown) {
      Length(:final unit) ||
      Area(:final unit) ||
      Volume(:final unit) ||
      Weight(:final unit) => unit,
      Scalar() || Angle() || Money() => null,
    };
    if (unit == null) return TapeChanged(this);
    final outcome = pressUnit(
      unit,
      holdsLengthOnly: holdsLengthOnly,
      takesAGrade: takesAGrade,
    );
    if (outcome case TapeChanged(:final tape, :final notice)) {
      if (tape.active
          case ValueChip(exact: (value: final value, spelled: _)) &&
              final chip) {
        return TapeChanged(
          tape._replaceActive(
            tape._respelled(chip, value, tape.formatter.tokens(shown)),
          ),
          notice: notice,
        );
      }
    }
    return outcome;
  }

  /// The running total of the tape as far as it can be computed: the Calc
  /// the strip offers when it is a calculation, the error the strip goes
  /// silent for, or nothing.
  ChainOutcome get runningTotal => evaluator.answerOf(chips);

  /// % marks the number being typed as a percent (UX Design Doc Section
  /// 7, "Percent"): after + or − it is that percent of the running total
  /// (1,000 + 500 + 10 % = 1,650; inside an open bracket, of the bracket's
  /// own total), after × or ÷ the number ÷ 100 (200 ÷ 10 % = 2,000), and
  /// the chain is still worked left to right, so 2 + 3 × 10 % is 0.5. A
  /// closed bracket an operator leads takes it too, worth the percent of
  /// what it folds to. The percent is a plain number and the total keeps
  /// its unit: 5ft + 10 % = 5ft 6in. Refused with the tape unchanged (rule
  /// 4.12) on an operator with no number yet
  /// ([TapeRefusal.percentNeedsANumber]), on a percent
  /// ([TapeRefusal.alreadyAPercent]), on a number with a unit or an angle
  /// ([TapeRefusal.percentHasNoUnit]), on a number no operator leads or a
  /// named one, as ( 12 then % ([TapeRefusal.percentNeedsAnOperator]), and
  /// on a bracket worth 0 after ÷ ([TapeRefusal.percentDividesByZero]).
  ///
  /// On a chip a tap reopened the key is judged against that chip, so the
  /// reason fits it: 50 + 10 + 2 with +10 reopened takes the %, and a
  /// reopened +10% answers "Already a percent". A percent stays finished
  /// while it is reopened: a digit, a point, D:M:S or a unit on it is
  /// refused as on a fresh one, ⌫ takes the % off first, and a chip that
  /// ÷ 0 empties loses the mark with its number.
  TapeOutcome pressPercent() {
    if (openBracketIndex case final index?) {
      return _typedInside(index, (inner) => inner.pressPercent());
    }
    final chip = active;
    if (chip == null) return _percentOfTheLastChip;
    if (chip.isPercent) return const TapeRefused(TapeRefusal.alreadyAPercent);
    if (chip.entry.isEmpty) {
      return TapeRefused(
        chip.operator == null
            ? TapeRefusal.percentNeedsAnOperator
            : TapeRefusal.percentNeedsANumber,
      );
    }
    if (chip.entry.isDegreesMinutesSeconds ||
        chip.entry.tokens.any((token) => token.unit != null)) {
      return const TapeRefused(TapeRefusal.percentHasNoUnit);
    }
    if (chip.operator == null || chip.key != null) {
      return const TapeRefused(TapeRefusal.percentNeedsAnOperator);
    }
    if (_unfinished case final refusal?) return refusal;
    return _replaceLast(chip.copyWith(isPercent: true));
  }

  TapeOutcome get _percentOfTheLastChip {
    final last = chips.lastOrNull;
    if (last is! BracketChip) {
      return const TapeRefused(TapeRefusal.percentNeedsAnOperator);
    }
    if (last.isPercent) return const TapeRefused(TapeRefusal.alreadyAPercent);
    if (last.operator == null) {
      return const TapeRefused(TapeRefusal.percentNeedsAnOperator);
    }
    return switch (evaluator.fold(last.inner)) {
      ChainValue(value: Scalar(value: 0))
          when last.operator == Operator.divide =>
        const TapeRefused(TapeRefusal.percentDividesByZero),
      ChainValue(value: Scalar()) => _replaceLastChip(
        last.copyWith(isPercent: true),
      ),
      ChainValue() ||
      ChainFailed() ||
      ChainEmpty() => const TapeRefused(TapeRefusal.percentHasNoUnit),
    };
  }

  TapeOutcome? _refusedOnAPercent({bool isUnit = false}) {
    if (active case ValueChip(isPercent: true)) {
      return TapeRefused(
        isUnit ? TapeRefusal.percentTakesNoUnit : TapeRefusal.alreadyAPercent,
      );
    }
    return null;
  }

  /// An operator seals the active chip and opens the next one under it; on
  /// an operator chip still waiting for its number it changes the operator,
  /// and on the divisor ÷ 0 reopened it also drops the error chip, since the
  /// division that failed is gone (5 ÷ 0 = × 2 = is Calc 10 on a clean
  /// tape, where the prototype refuses the key). After a result, or a
  /// sealed value, the operator chains off it. With nothing before it the
  /// press explains itself ("Type a value first"). On a trig chip whose
  /// answer is above the limit ([TAN] 89.999999995 then ÷) the operator
  /// lands the Too large chip instead of a step, as = does (Section 5.3:
  /// "any step of a chain on the way to it"), so the chip never becomes a
  /// running total.
  TapeOutcome pressOperator(Operator operator) {
    if (editing case (
      chip: final chip,
      index: _,
    ) when _waitsForItsDivisor(chip)) {
      return const TapeRefused(TapeRefusal.typeADivisorFirst);
    }
    if (editing != null) {
      return _leavingEdit((tape) => tape.pressOperator(operator));
    }
    if (openBracketIndex case final index?) {
      return _typedInside(index, (inner) => inner.pressOperator(operator));
    }
    final chip = active;
    if (chip != null) {
      if (chip.operator != null && chip.entry.isEmpty) {
        return (_withDivisorRepaired ?? this)._replaceLast(
          chip.copyWith(operator: () => operator),
        );
      }
      if (chip.entry.isEmpty) {
        return const TapeRefused(TapeRefusal.typeAValueFirst);
      }
      final tape = _withFractionClosedAsInches();
      if (tape._unfinished case final refusal?) return refusal;
      if (tape._offersATooLargeTrigAnswer && tape._chainIsTooLarge) {
        return TapeChanged(
          tape.append(
            ErrorChip(
              CalculationError.outOfRange,
              trigKey: tape._keyOfATooLargeTrigAnswer,
            ),
          ),
        );
      }
      return TapeChanged(tape._sealed().append(ValueChip(operator: operator)));
    }
    final last = chips.isEmpty ? null : chips.last;
    final hasLeftHandSide = switch (last) {
      ResultChip() || BracketChip() => true,
      ValueChip() => last.isReadable,
      ErrorChip() || null => false,
    };
    if (!hasLeftHandSide) {
      return const TapeRefused(TapeRefusal.typeAValueFirst);
    }
    return TapeChanged(append(ValueChip(operator: operator)));
  }

  /// = lands the running total as a Calc result chip, or a Dimension Error
  /// (or Division by zero) chip when a step is refused. A closed bracket on
  /// its own is a calculation, so ( 12 ) = and ( 1/3cm = land Calc 12 and
  /// Calc 0.33cm (Section 7; decision tree rows 66 and 107), while a bare
  /// value keeps its "Nothing to compute yet". The inch part of a compound
  /// still being typed is closed as inches first, and only a lone unnamed
  /// compound then lands as Calc: 12 [Feet] 5 = is Calc 12ft 5in (Section
  /// 6; decision tree row 79). An inch part of 12 or more is not closed, so
  /// 12 [Feet] 55 = is refused with the part as typed until Inch carries it
  /// (row 77), and inside an open bracket = stays refused until Inch closes
  /// the part (row 28). [Width] 10 [Feet] 8 = closes the 8 as inches and
  /// then acts as on the closed tape, "Nothing to compute yet" with named
  /// values. Only a closed bracket that is the whole chain lands this way:
  /// 12ft × 2 ( 3 ) = keeps "Nothing to compute yet" (rows 66, 107).
  /// With no operator applied it says there is nothing to compute; on an
  /// operator still waiting for its number it asks for the number and keeps
  /// the operator ([TapeRefusal.operatorNeedsANumber]), and = closing a
  /// bracket on such an operator is refused the same way (decision tree row
  /// 108); straight after a result it says the result is already shown
  /// ([TapeRefusal.resultAlreadyShown]), since a second = would land one
  /// more chip the user did not ask for; a number with no unit cannot be
  /// left. With a bracket open it closes the bracket first (Section 7) and
  /// then lands the Calc: a
  /// reopened bracket the edit emptied is brought back as it was and the
  /// Calc lands on the restored group, with the notice kept. What the
  /// active chip left open is closed before anything is refused, as every
  /// leaving key closes it: 38 [D:M:S] 75 = reads 39°15'00" and then says
  /// there is nothing to compute ([TapeNotice.entryClosedNothingToCompute];
  /// rule 4.10).
  ///
  /// A lone bracket or compound is alone in the chain after the last
  /// result, since a value or a bracket after a result starts a new session
  /// (rule 4.9): 5 + 3 = ( 12 ) = lands Calc 12. Its Calc reads a length in
  /// feet and inches, as every length answer does: ( 18 [Inch] ) = is Calc
  /// 1ft 6in, the same as ( 18 [Inch] + 0 [Inch] ) =.
  ///
  /// ÷ 0 as the last step lands its error chip and reopens the divisor
  /// empty after it, keeping its operator (Section 5, "Division by zero";
  /// Appendix D): the next number typed is the new divisor and = computes
  /// the chain, since the reopened divisor is the chip being typed. A
  /// second 0 under
  /// the reopened divisor keeps the one error chip (5 ÷ 0 = 0 = is still
  /// 5 | Division by zero | ÷ _), so the tape never holds two in a row. A
  /// ÷ 0 earlier in the chain, or a bracket worth zero, lands the error chip
  /// at the end the way a Dimension Error does.
  ///
  /// An Arctangent that starts the tape and reaches across a ÷ lands its
  /// angle, not the Calc of its digits: [ATAN] 16 ÷ 12 = is Arctangent(16 ÷
  /// 12) 53.13° (walkthrough 23.3; [trigAnswer]). One that continues a
  /// chain lands the chain, with the ratio sealed into its angle (rule
  /// 4.6): 5 + [ATAN] 16 ÷ 12 = is Calc 58.13°.
  ///
  /// During an edit = finishes the edit, and lands the Calc only when the
  /// tape has no result yet; over a result it lands nothing new (rule 4.8).
  /// With no result and nothing to compute either (12 [Feet], a tap on 12ft,
  /// then =) the edit closes and says so, as = does on fresh entry
  /// ([TapeNotice.entryClosedNothingToCompute]; decision tree row 644). With
  /// an operator waiting behind the edited chip or bracket, = closes the
  /// edit, the operator waits again, and the notice is
  /// [TapeNotice.editClosedOperatorNeedsANumber] (rows 611 and 644).
  /// On a tape with no result yet, an edited trig value its function cannot
  /// answer is refused ([TapeRefusal.trigCannotAnswer]) and the chip stays
  /// open, since no later step would remove and name it: [TAN] 45 + 1, a
  /// tap on Tangent 45, ⌫ ⌫ 9 0 = (rule 4.12).
  ///
  /// Under Imperial a Calc volume in feet of [Volume.cubicFeetPerCubicYard]
  /// or more lands in yd³ as a strip answer does ([landAnswer]): 50 Feet
  /// Feet × 9 Feet = is Calc 450ft³ shown as 16.67yd³, the feet kept as the
  /// unit it was made in (decision tree row 589 Case 4, updated 11
  /// December 2026; CA-1073, product decision of 6 December 2026, item 2:
  /// "Row U shows on every volume answer"). A Calc made again after an edit
  /// follows the same rule, unless a unit tap chose its unit (rule 4.8). A
  /// lone closed bracket holding a typed volume is no calculation and keeps
  /// its unit on = and after a remake alike: ( 50 Feet Feet Feet ) = is Calc
  /// 50ft³ (Section 6: "Entries keep their typed unit").
  TapeOutcome pressEquals() {
    if (editing != null) {
      if (!_hasResult && (active?.asksAnUndefinedTrig ?? false)) {
        return const TapeRefused(TapeRefusal.trigCannotAnswer);
      }
      final closed = _withFractionClosedAsInches();
      if (closed._unfinished case final refusal?) return refusal;
      final (:tape, :removed) = closed._sealedReporting();
      if (removed.isNotEmpty) {
        return _changed(tape, removed: removed);
      }
      return switch (tape.pressEquals()) {
        final TapeChanged landed when !_hasResult => landed,
        TapeRefused(reason: TapeRefusal.nothingToCompute) when !_hasResult =>
          TapeChanged(tape, notice: TapeNotice.entryClosedNothingToCompute),
        TapeRefused(reason: TapeRefusal.operatorNeedsANumber)
            when !_hasResult =>
          TapeChanged(tape, notice: TapeNotice.editClosedOperatorNeedsANumber),
        TapeOutcome() => TapeChanged(tape),
      };
    }
    if (chips.any(_lostItsLeftValue)) {
      return const TapeRefused(TapeRefusal.stepLostItsValue);
    }
    if (openBracketIndex case final index? when index < chips.length - 1) {
      // the close recomputed the answers after the bracket; a step still
      // pending at the end is landed as well, an answer there stands
      return switch (closeBracket()) {
        TapeChanged(:final tape, removed: [])
            when tape.endsWithOperator && !tape._hasResult =>
          TapeChanged(tape, notice: TapeNotice.editClosedOperatorNeedsANumber),
        final TapeChanged closed when closed.tape.endsWithOperator => closed,
        TapeChanged(:final tape, notice: null) when tape._hasAStepToLand =>
          _landedAfterClose(tape),
        TapeChanged(:final tape, notice: TapeNotice.bracketEditCancelled)
            when tape._hasAStepToLand =>
          _landedAfterClose(tape, notice: TapeNotice.bracketEditCancelled),
        // the close took an old answer with it, so the step left pending
        // at the end is landed as well (Section 7: "= closes the bracket
        // first and then lands the Calc")
        TapeChanged(
          :final tape,
          notice: TapeNotice.resultRemoved,
          :final removed,
        )
            when tape._hasAStepToLand =>
          _landedAfterClose(
            tape,
            notice: TapeNotice.resultRemoved,
            removed: removed,
          ),
        final outcome => outcome,
      };
    }
    if (openBracket case final bracket?) {
      if (_with(bracket.inner).active case ValueChip(
        operator: _?,
        :final entry,
      ) when entry.isEmpty) {
        if (_openBracketIsTooLarge) {
          return const TapeRefused(TapeRefusal.bracketHoldsTooLarge);
        }
        return const TapeRefused(TapeRefusal.operatorNeedsANumber);
      }
      return switch (closeBracket()) {
        TapeChanged(:final tape, notice: null) => _landedAfterClose(tape),
        TapeChanged(:final tape, notice: TapeNotice.bracketEditCancelled) =>
          _landedAfterClose(tape, notice: TapeNotice.bracketEditCancelled),
        final TapeChanged removed => removed,
        final TapeOutcome refused => refused,
      };
    }
    if (endsWithResult) {
      return const TapeRefused(TapeRefusal.resultAlreadyShown);
    }
    if (endsWithOperator) {
      return const TapeRefused(TapeRefusal.operatorNeedsANumber);
    }
    final closedInchPart = active?.entry.endsWithOpenInchPart ?? false;
    final tape = _withFractionClosedAsInches()
        ._withInchPartClosed()
        ._withFieldClosed();
    if (tape.active case final chip? when chip.entry.endsWithOpenInchPart) {
      return const TapeRefused(TapeRefusal.partTooLargeToClose);
    }
    if (tape.active case final chip? when !chip.entry.isEmpty) {
      if (tape._unfinished case final refusal?) return refusal;
    }
    if (tape._trigQuestion case (
      chip: ValueChip(operator: null),
      reach: ArctangentReach(),
    )) {
      if (tape.trigAnswer case final answer?) {
        return TapeChanged(
          tape.append(ResultChip(key: answer.key, value: answer.value)),
        );
      }
    }
    return switch (tape.runningTotal) {
      ChainValue(:final value, isCalculation: true) => TapeChanged(
        tape.append(ResultChip(key: calcKey, value: formatter.asLanded(value))),
      ),
      ChainValue(:final value)
          when tape._isALoneClosedBracket ||
              closedInchPart && tape._isALoneUnnamedValue =>
        TapeChanged(
          tape.append(_landedAnswer(calcKey, _spelledAsAnAnswer(value))),
        ),
      ChainFailed(error: CalculationError.divisionByZero)
          when tape._endsOnTheFailedDivisor =>
        TapeChanged(tape._withDivisorReopened()),
      ChainFailed(:final error) => TapeChanged(
        tape.append(ErrorChip(error, trigKey: tape._keyOfATooLargeTrigAnswer)),
      ),
      ChainValue() || ChainEmpty() when !identical(tape, this) => TapeChanged(
        tape,
        notice: TapeNotice.entryClosedNothingToCompute,
      ),
      ChainValue() ||
      ChainEmpty() => const TapeRefused(TapeRefusal.nothingToCompute),
    };
  }

  List<TapeChip> get _chipsSinceLastResult => chips.sublist(
    chips.lastIndexWhere((chip) => chip is ResultChip || chip is ErrorChip) + 1,
  );

  bool get _isALoneClosedBracket => switch (_chipsSinceLastResult) {
    [BracketChip()] => true,
    _ => false,
  };

  bool get _isALoneUnnamedValue => switch (_chipsSinceLastResult) {
    [ValueChip(key: null, operator: null)] => true,
    _ => false,
  };

  Quantity _spelledAsAnAnswer(Quantity value) => formatter.asOffered(
    switch (value) {
      Length(:final unit) when !unit.isMetric => value.spelledIn(Unit.footInch),
      _ => value,
    },
  );

  /// Lands an answer the strip offered (Section 1.2) as a result chip
  /// labelled [key]: the chip being typed is closed the way = closes it — a
  /// fraction typed after whole inches read as inches, an angle's open
  /// field sealed — and sealed before the answer; a chip
  /// nothing was typed into is dropped, since the key that opened it asked
  /// for the answer; and an unfinished chip keeps the answer out with the
  /// reason = gives it (Section 5.1, "Finish this value first"; a bare
  /// fraction; a trig chip its function cannot answer). Inside a bracket
  /// nothing is offered, so the key is refused as a function key is. While
  /// an operator waits for its number the tap is refused as = is
  /// ([TapeRefusal.answerNeedsANumber], walkthrough 21.3; product
  /// decision of 13 November 2026), and the operator stays: Length 12ft
  /// Width 10ft × then a tap on Area keeps the × rather than landing Area
  /// over it. In an edit of a chip before that operator the tap closes the
  /// edit and says the same ([TapeNotice.editClosedAnswerNeedsANumber]).
  /// On a pitch answer a tap on another pitch reading rewrites
  /// that answer, as pressing Pitch again does, and adds no new chip
  /// (Section 8: "a tap on one of them rewrites the last tape entry, like
  /// pressing Pitch again, and adds no new entry"; decision tree row 255).
  ///
  /// A count lands with the stored [size] it was made at
  /// ([ResultChip.size]; rule 4.7), so that an edit before it counts the
  /// new area at the same size, and a cost with the stored [rate] it was
  /// priced at ([ResultChip.rate]), so that its pills state it and an edit
  /// before it prices the new value at the same rate; a weight with the
  /// stored [density] it was weighed as ([ResultChip.density]), so that an
  /// edit before it weighs the new volume as the same material. A weight
  /// landed right after a weight takes its place, so the tape holds one
  /// material (walkthrough 20.3: 11yd³ | Weight 16.5 ton).
  ///
  /// Under Imperial a volume answer in feet of
  /// [Volume.cubicFeetPerCubicYard] or more — the box's Volume, a Column, a
  /// Cone — lands in yd³, the feet it was made in kept as its first unit,
  /// as a tap on yd³ would write it: Width 30ft, Length 4ft, Height 4in,
  /// then =, lands Volume 1.48yd³ (CA-1073, product decision of 6 December
  /// 2026, item 2). The number the screen writes is compared, as for Too
  /// large, so 26.9997ft³, written 27, lands as 1yd³ and never as 27ft³
  /// (decision tree row 647), while a negative volume stays in feet: 10ft³ −
  /// 50ft³ = is -40ft³ (row 646). A Calc follows the same rule
  /// ([pressEquals]; decision tree row 589 Case 4), while a typed volume
  /// keeps its unit (Section 6: "Entries keep their typed unit"). An edit
  /// before the answer makes it again by the same rule, unless a unit tap
  /// chose its unit (rule 4.8).
  ///
  /// An answer above the limit lands in the larger unit that shows it, and
  /// one that no unit shows, or a count above the limit, lands as the Too
  /// large error chip (Section 5.3; decision tree rows 147, 368 and 522).
  TapeOutcome landAnswer(
    String key,
    Quantity value, {
    PieceSize? size,
    CostRate? rate,
    NamedDensity? density,
  }) {
    if (editing != null) {
      return _leavingEdit(
        (tape) => tape.endsWithOperator
            ? TapeChanged(tape, notice: TapeNotice.editClosedAnswerNeedsANumber)
            : tape.landAnswer(
                key,
                value,
                size: size,
                rate: rate,
                density: density,
              ),
      );
    }
    if (openBracket != null) {
      return const TapeRefused(TapeRefusal.bracketsHoldPlainArithmetic);
    }
    if (chips.lastOrNull
        case ResultChip(key: final answered, value: Angle(), :final operator)
        when DeterministicRules.isPitchKey(answered) &&
            DeterministicRules.isPitchKey(key)) {
      return _replaceLastChip(
        ResultChip(key: key, value: value, operator: operator),
      );
    }
    final tape = _withFractionClosedAsInches()._withFieldClosed();
    final answer = _orTooLarge(
      ResultChip(
        key: key,
        value: formatter.asLanded(value),
        size: size,
        rate: rate,
        density: density,
      ),
      replacesAResult: false,
    );
    if (tape.endsWithOperator) {
      return const TapeRefused(TapeRefusal.answerNeedsANumber);
    }
    if (tape.active case final chip? when chip.entry.isEmpty) {
      return TapeChanged(
        tape._with(tape.chips.sublist(0, tape.chips.length - 1)).append(answer),
      );
    }
    if (tape._unfinished case final refusal?) return refusal;
    if (key == MaterialWeight.key) {
      final weighed = tape.chips.length - tape.acceptedWeights.length;
      return TapeChanged(
        tape._with(tape.chips.sublist(0, weighed)).append(answer),
      );
    }
    return TapeChanged(tape.append(answer));
  }

  /// The tape with the count it ends on made again at [size] (rule 4.7:
  /// "Editing the pill recomputes the result in place from the values the
  /// chip holds"): the count keeps its place and its key, and carries
  /// [size] from now on. A count above the limit stays in place as Too
  /// large (decision tree row 522), and so does a count whose area an edit
  /// takes above the limit (row 665). When the area before it has no count
  /// at [size], the count goes and is named, as it is when an edit takes the
  /// area to zero or less. `null` when the tape does not end on a count that
  /// carries a size.
  TapeOutcome? withLastCountAt(PieceSize size) {
    if (chips.lastOrNull
        case final ResultChip count || ErrorChip(answer: final count?)
        when count.size != null) {
      final recount = _recounted(count, size);
      return _changed(
        _with([...chips.sublist(0, chips.length - 1), ?recount]),
        removed: [if (recount == null) count.key],
      );
    }
    return null;
  }

  /// The tape with the cost it ends on priced again at [rate] (rule 4.7:
  /// "editing the pill recomputes the result in place and updates the
  /// store"; walkthroughs 20.1 and 20.2): the cost keeps its place and its
  /// key, and carries [rate] from now on. `null` when the tape does not end
  /// on a cost, or when the value before it has no cost at [rate] — a rate
  /// per another unit, or one that can price nothing.
  Tape? withLastCostAt(CostRate rate) => switch (chips.lastOrNull) {
    ResultChip(rate: final was?) && final cost when was.unit == rate.unit =>
      switch (_with(chips.sublist(0, chips.length - 1))._recosted(cost, rate)) {
        final recost? => _with([...chips.sublist(0, chips.length - 1), recost]),
        null => null,
      },
    _ => null,
  };

  TapeRefused get _namedKeyRefusedInABracket => TapeRefused(
    _openBracketIsTooLarge
        ? TapeRefusal.bracketHoldsTooLarge
        : TapeRefusal.bracketsHoldPlainArithmetic,
  );

  bool get _openBracketIsTooLarge =>
      _with(_openBracketAsFarAsTyped)._chainIsTooLarge;

  /// Whether the open bracket is past the limit on the side below zero, so
  /// that the Alert reads "Below -19,999,999.99" and not "Over
  /// 19,999,999.99" (decision tree row 734).
  bool get openBracketIsBelowTheLimit =>
      evaluator.isBelowTheLimit(_openBracketAsFarAsTyped);

  /// Whether the tape ends on a Too large error of a chain that went below
  /// the limit, 0 − 19999999 × 2, so that the page reads "Below
  /// -19,999,999.99" there and never "Over 19,999,999.99" (Section 5.3;
  /// decision tree row 707).
  bool get endsBelowTheLimit =>
      chips.isNotEmpty &&
      chips.last is ErrorChip &&
      evaluator.isBelowTheLimit(chips.sublist(0, chips.length - 1));

  List<TapeChip> get _openBracketAsFarAsTyped {
    final inner = openBracket?.inner ?? const [];
    return switch (inner.lastOrNull) {
      ErrorChip() => inner.sublist(0, inner.length - 1),
      ValueChip(operator: _?, :final entry) when entry.isEmpty => inner.sublist(
        0,
        inner.length - 1,
      ),
      _ => inner,
    };
  }

  bool get _endsOnTheFailedDivisor {
    if (chips.last case ValueChip(operator: Operator.divide)) {
      return evaluator.fold(chips.sublist(0, chips.length - 1)) is! ChainFailed;
    }
    return false;
  }

  Tape _withDivisorReopened() {
    final divisor = chips.last as ValueChip;
    final before = chips.sublist(0, chips.length - 1);
    return _with([
      ...before,
      if (before.last is! ErrorChip)
        const ErrorChip(CalculationError.divisionByZero),
      divisor.copyWith(
        entry: const EntryBuffer(),
        exact: () => null,
        poundsPerTon: () => null,
        isActive: true,
        isPercent: false,
      ),
    ]);
  }

  bool get _endsWithTheReopenedDivisor =>
      (active?.entry.isEmpty ?? false) && _withDivisorRepaired != null;

  Tape? get _withDivisorRepaired {
    final index = _activeIndex ?? 0;
    if (index < 1 || active?.operator != Operator.divide) return null;
    if (chips[index - 1] != const ErrorChip(CalculationError.divisionByZero)) {
      return null;
    }
    return _with([...chips.sublist(0, index - 1), ...chips.sublist(index)]);
  }

  bool get _hasAStepToLand {
    if (endsWithResult || openBracket != null) return false;
    for (final index in _chainOf(chips.length)) {
      if (chips[index] is ErrorChip &&
          !_isDivisionByZeroBeforeItsDivisor(index)) {
        return false;
      }
    }
    return true;
  }

  TapeOutcome _landedAfterClose(
    Tape closed, {
    TapeNotice? notice,
    List<String> removed = const [],
  }) => switch (closed.pressEquals()) {
    TapeChanged(:final tape) => TapeChanged(
      tape,
      notice: notice,
      removed: removed,
    ),
    final TapeOutcome refused => refused,
  };

  static bool _holdsNothingTyped(TapeChip chip) =>
      chip is ValueChip && chip.entry.isEmpty && chip.operator == null;

  /// ⌫ removes one token step from the active chip; with nothing left to
  /// remove it drops the last chip — a result or an error included — and
  /// makes the value before it active again, so an error is repaired in
  /// place (rule 4.12, walkthrough 21.2); a closed bracket before the
  /// dropped chip is reopened instead. On the divisor ÷ 0 reopened it drops
  /// the error chip and keeps the divisor open (5 ÷ 0 = ⌫ is 5 | ÷ _, as
  /// the prototype has it), and a second ⌫ reopens the dividend; a divisor
  /// a tap reopened and ⌫ emptied drops the error chip the same way, the ÷
  /// staying open wherever it sits (5 ÷ 0 = 4 × 2, a tap on ÷4, ⌫ ⌫ is
  /// 5 | ÷ _ | ×2). The chip made active again shows its last field as it
  /// was typed, without the seal's padding ([EntryBuffer.reopened]), so a
  /// digit continues what was typed: 38 [D:M:S] 75 + ⌫ 5 reads 39°15'5".
  ///
  /// Straight after ) it reopens the bracket in place, with the keypad
  /// typing into its last value again (Section 7, "Editing a bracket").
  /// A last value a tap sealed is made active again the same way and loses
  /// one step, never the whole value: 12ft + 5ft, a tap on +5ft, then ⌫
  /// reads 12ft | +5 ("⌫ removes the last token"). A step whose left value
  /// an edit removed is the exception: ⌫ removes the step whole, which is
  /// the fix its Alert names ([TapeRefusal.stepLostItsValue]).
  /// Inside a bracket a chip has no name, so once ⌫ has emptied every chip
  /// in it there is nothing left to show and the next ⌫ removes the
  /// bracket itself ("on an empty bracket it removes the bracket"), one
  /// that ⌫ reopened included: 2 + ( 3 ⌫ ⌫ removes the bracket and the +
  /// waits again, as the first ⌫ on 2 + ( does. An emptied operator chip
  /// beside a value stays, since it still holds the operator. An emptied
  /// step goes and the results after it are worked out again, so a Calc
  /// left with nothing to compute goes too and is named: 5 + 3 = × 3 =, a
  /// tap on ×3, ⌫ ⌫ reads 5 | +3 | Calc 8.
  ///
  /// A value recalled from the drawer is removed whole, exact value and
  /// all, so the chip is empty under its key again and the drawer can be
  /// offered once more: a recalled value is finished and never becomes a
  /// typed start that ⌫ edits into one digit at a time (rule 4.16).
  ///
  /// A digit after a length that takes no more digits starts a chip of its
  /// own ([typeDigit]), so the ⌫ that takes its last character back removes
  /// that chip and makes the length active again: 18ft 8in reads 6.222yd
  /// after [Yards], and 1 ⌫ × 22ft = is 410.67ft². A chip that is edited, or
  /// holds an operator or a name, stays.
  ///
  /// On a percent, a number or a closed bracket, ⌫ removes only the %
  /// (Section 7, "Percent": "One ⌫ removes only the %"): 50 + 10 % then ⌫
  /// reads 50 + 10.
  TapeOutcome backspace() {
    if (openBracketIndex case final index?) {
      final bracket = chips[index] as BracketChip;
      if (bracket.inner.every(_holdsNothingTyped)) {
        return _bracketRemoved(index, bracket);
      }
      return _inside(index, (inner) => inner.backspace());
    }
    if (active case final chip? when chip.isPercent) {
      return _replaceLast(chip.copyWith(isPercent: false));
    }
    if (editing == null) {
      if (chips.lastOrNull case final BracketChip bracket
          when bracket.isPercent) {
        return _replaceLastChip(bracket.copyWith(isPercent: false));
      }
    }
    if (editing case (
      :final index,
      chip: ValueChip(:final operator, entry: EntryBuffer(isEmpty: true)),
    )) {
      if (index > 0 && _isDivisionByZeroBeforeItsDivisor(index - 1)) {
        return TapeChanged(
          _with([...chips.sublist(0, index - 1), ...chips.sublist(index)]),
        );
      }
      if (_nextStepNeedsTheChipAt(index, hasOperator: operator != null)) {
        return const TapeRefused(TapeRefusal.typeANewFirstValue);
      }
      return _withChipRemoved(index);
    }
    if (editing == null && chips.isNotEmpty) {
      if (chips.last case final BracketChip closed) {
        return _reopenedAt(chips.length - 1, closed);
      }
      if (chips.last case final ValueChip sealed
          when !sealed.isActive && !sealed.followsARemovedResult) {
        return _with([
          ...chips.sublist(0, chips.length - 1),
          sealed.copyWith(isActive: true),
        ]).backspace();
      }
    }
    final chip = active;
    if (chip != null && _holdsARecalledAngle(chip)) {
      return _replaceLast(
        chip.copyWith(entry: const EntryBuffer(), exact: () => null),
      );
    }
    if (chip != null && !chip.entry.isEmpty) {
      final outcome = chip.entry.backspace();
      if ((outcome, _finishedLengthBefore(chip)) case (
        EntryChanged(buffer: EntryBuffer(isEmpty: true)),
        final previous?,
      )) {
        return TapeChanged(
          _with([
            ...chips.sublist(0, chips.length - 2),
            _reactivated(previous),
          ]),
        );
      }
      return _entry(chip, outcome);
    }
    if (chips.isEmpty) return const TapeRefused(TapeRefusal.nothingToDelete);
    if (_withDivisorRepaired case final repaired?) return TapeChanged(repaired);
    final remaining = chips.sublist(0, chips.length - 1);
    if (remaining.isEmpty) return TapeChanged(_with(remaining));
    final before = remaining.sublist(0, remaining.length - 1);
    return switch (remaining.last) {
      final ValueChip previous => TapeChanged(
        _with([...before, _reactivated(previous)]),
      ),
      final BracketChip closed => _with(
        remaining,
      )._reopenedAt(remaining.length - 1, closed),
      ResultChip() || ErrorChip() => TapeChanged(_with(remaining)),
    };
  }

  ValueChip? _finishedLengthBefore(ValueChip chip) {
    if (editing != null || chip.operator != null || chip.key != null) {
      return null;
    }
    return switch (chips) {
      [..., final ValueChip previous, _] when _takesNoMoreDigits(previous) =>
        previous,
      _ => null,
    };
  }

  /// [( )]: one key opens a bracket and, pressed again, closes it, so the
  /// keypad can never nest one. A close refused on an operator waiting for
  /// its number says so for this key ([TapeRefusal.bracketNeedsANumber]),
  /// where = says [TapeRefusal.operatorNeedsANumber].
  TapeOutcome pressBracket() {
    if (openBracket == null) return openNewBracket();
    return switch (closeBracket()) {
      TapeRefused(reason: TapeRefusal.operatorNeedsANumber) =>
        const TapeRefused(TapeRefusal.bracketNeedsANumber),
      final outcome => outcome,
    };
  }

  /// Opens a bracket. An operator waiting for its number takes the bracket
  /// as its value ("+("); a finished value is sealed and the bracket starts
  /// beside it as a value of its own, since two values never combine (rule
  /// 4.5), and drops out of the Calc the way any value beside another does.
  /// An empty named chip refuses the key, because a bracket holds numbers,
  /// units, fractions and operators only (Appendix D). While one is open a
  /// second is refused ("One bracket at a time").
  TapeOutcome openNewBracket() {
    if (editing != null) {
      return const TapeRefused(TapeRefusal.noBracketInsideAnEdit);
    }
    if (openBracket != null) {
      return const TapeRefused(TapeRefusal.oneBracketAtATime);
    }
    final chip = active;
    if (chip != null && chip.entry.isEmpty && chip.key != null) {
      return const TapeRefused(TapeRefusal.bracketCannotTakeName);
    }
    if (chip != null && chip.entry.isEmpty) {
      return _replaceLastChip(BracketChip(operator: chip.operator));
    }
    final tape = _withFractionClosedAsInches();
    if (tape._unfinished case final refusal?) return refusal;
    return TapeChanged(tape._sealed().append(const BracketChip()));
  }

  /// Closes the open bracket: the inside is folded to one value of whatever
  /// dimension it comes to, and the chip turns solid. An operator left
  /// without its number at the end is never dropped: the close is refused
  /// with "Type a number first" and the × stays, whether [( )] or = asked
  /// for it (Section 7; team decision of 1 November 2026). When what is
  /// before that operator is above the limit, the refusal is
  /// [TapeRefusal.bracketHoldsTooLarge] instead (decision tree row 742).
  /// Nothing between ( and ) removes
  /// the bracket with a notice, and the tape is what it was before ( was
  /// pressed: the operator before it waits again as an empty operator
  /// chip, and a value before it is active again, so a digit continues it.
  /// Closing empty a bracket that ⌫ reopened cancels the edit instead and
  /// brings the group back as it was. An inside that cannot be computed
  /// keeps the bracket open (Section 5.3), except a step above the limit:
  /// that lands the Too large error chip inside the bracket, the strip goes
  /// silent, and ⌫ removes the chip and reopens the number before it, as
  /// outside a bracket (Section 5, "Too large": "any step of a chain on the
  /// way to it"; owner decision of 28 October 2026). While the chip is there
  /// the bracket takes no key but ⌫ ([TapeRefusal.bracketHoldsTooLarge]):
  /// = and [( )] included, so the failed part is never folded away.
  /// A unit typed into a percent bracket a tap reopened keeps the bracket
  /// open too: a percent has no unit (rule 4.12), so the close is refused
  /// as % on such a bracket is ([TapeRefusal.percentHasNoUnit]).
  TapeOutcome closeBracket() {
    final index = openBracketIndex;
    if (index == null) return const TapeRefused(TapeRefusal.noBracketToClose);
    final bracket = chips[index] as BracketChip;
    var inner = _with(bracket.inner)._withFractionClosedAsInches();
    if (inner.active case final chip? when chip.entry.isEmpty) {
      if (chip.operator != null) {
        if (_openBracketIsTooLarge) {
          return const TapeRefused(TapeRefusal.bracketHoldsTooLarge);
        }
        return const TapeRefused(TapeRefusal.operatorNeedsANumber);
      }
      inner = _with(inner.chips.sublist(0, inner.chips.length - 1));
    }
    if (inner.isEmpty) {
      if (bracket.original != null) return _restored(index, bracket);
      return TapeChanged(
        _removeBracket(bracket),
        notice: TapeNotice.emptyBracketsRemoved,
      );
    }
    if (inner.chips.last is ErrorChip) {
      return const TapeRefused(TapeRefusal.bracketHoldsTooLarge);
    }
    if (inner._unfinished case final refusal?) return refusal;
    final total = evaluator.fold(inner.chips);
    if (total case ChainFailed(error: CalculationError.outOfRange)) {
      return TapeChanged(
        _replaceChipAt(
          index,
          bracket.copyWith(
            inner: inner
                .append(const ErrorChip(CalculationError.outOfRange))
                .chips,
          ),
        ),
        notice: TapeNotice.bracketWentTooLarge,
      );
    }
    if (total case final ChainFailed failure) return TapeBracketFailed(failure);
    if (total is ChainEmpty) {
      return const TapeRefused(TapeRefusal.finishThisValueFirst);
    }
    if (total case ChainValue(
      :final value,
    ) when bracket.isPercent && value is! Scalar) {
      return const TapeRefused(TapeRefusal.percentHasNoUnit);
    }
    return _closedAndRecomputedAt(
      index,
      bracket.copyWith(
        inner: inner._sealed().chips,
        isOpen: false,
        original: () => null,
      ),
    );
  }

  TapeOutcome _restored(int index, BracketChip bracket) =>
      _closedAndRecomputedAt(
        index,
        bracket.copyWith(
          inner: bracket.original,
          isOpen: false,
          original: () => null,
        ),
        notice: TapeNotice.bracketEditCancelled,
      );

  TapeOutcome _closedAndRecomputedAt(
    int index,
    BracketChip closed, {
    TapeNotice? notice,
  }) {
    final (:tape, :removed) = _replaceChipAt(
      index,
      closed,
    )._recomputedAfter(index, removesStale: true);
    return _changed(
      tape._withOperatorWaitingAgain(),
      notice: notice,
      removed: removed,
    );
  }

  /// A tap on the chip at [index] (Section 1.1, "Tap an input chip to edit
  /// it"; rule 4.8). On a finished value it reopens the chip in place with
  /// its old value still in the buffer, so ⌫ clears it and the keys retype
  /// it, and every result after it recomputes as the value changes. The
  /// chip being typed is opened the same way, value and all, so the next
  /// digit goes on with it and never starts a chip of its own (5 + 3, a tap
  /// on +3, then 4 reads +34). On the chip being edited it finishes the
  /// edit as = does: the chip seals, and the results after it are rebuilt
  /// once more. An empty chip a key opened has no value to edit, so the tap
  /// is refused as an unfinished value is. On another chip while an edit is
  /// open it finishes that edit first; an edit that leaves its value broken
  /// cannot be left this way either
  /// ([TapeRefusal.finishThisValueFirst], Section 5.5: "another chip is
  /// tapped while an edited chip holds a dangling number"). A chip a key
  /// opened and nothing was typed into is dropped by the tap, as the strip's
  /// answer drops it ([landAnswer]). A closed bracket reopens in place, with
  /// the keypad typing into its last value again and the chips after it waiting
  /// (Section 7, "Editing a bracket"; [TapeNotice.editingThisGroup]). A result
  /// or an error chip is read, not edited ([TapeRefusal.chipCannotBeEdited]).
  /// While a bracket is open a tap on the bracket itself closes it, as the key
  /// does, and every other chip waits (Section 7), deaf to a tap until it
  /// closes. A tap while a +, a − or a × waits for its number opens the chip,
  /// and the operator keeps its place behind it: 12 ft +, a tap on 12ft, then
  /// ⌫ ⌫ 5 ft and a tap on the chip again reads 15ft | + with the + waiting
  /// for its number once more (decision tree row 611). A tap on that operator
  /// while the edit is open closes the edit. A waiting ÷ refuses the tap for
  /// its divisor ([TapeRefusal.typeADivisorFirst]; row 554). The reopened
  /// value chip is an edit wherever it sits ([ValueChip.isEditing]), the last
  /// chip of the tape included, so a wrong unit is refused in place rather
  /// than split into a new chip.
  TapeOutcome tapChip(int index) {
    if (index < 0 || index >= chips.length) {
      return const TapeRefused(TapeRefusal.chipCannotBeEdited);
    }
    if (openBracketIndex case final open?) {
      if (open == index) return closeBracket();
      return const TapeRefused(TapeRefusal.chipCannotBeEdited);
    }
    if (chips[index] case ResultChip() || ErrorChip()) {
      return const TapeRefused(TapeRefusal.chipCannotBeEdited);
    }
    final activeIndex = _activeIndex;
    if (activeIndex == index) {
      final current = chips[index] as ValueChip;
      if (!current.isEditing && !current.entry.isEmpty) {
        return TapeChanged(
          _replaceChipAt(index, current.copyWith(isEditing: true)),
        );
      }
      return _leavingEdit(TapeChanged.new);
    }
    var tape = this;
    var removed = const <String>[];
    if (activeIndex != null) {
      final current = chips[activeIndex] as ValueChip;
      if (_waitsForItsDivisor(current)) {
        return const TapeRefused(TapeRefusal.typeADivisorFirst);
      }
      if (_waitsForItsNumber(current)) {
        tape = _withOperatorSetAside(current);
      } else if (activeIndex == chips.length - 1 &&
          !current.isEditing &&
          current.entry.isEmpty &&
          current.operator == null) {
        tape = _with(chips.sublist(0, activeIndex));
      } else {
        final closed = _withFractionClosedAsInches();
        if (closed._unfinished case final refusal?) return refusal;
        (tape: tape, removed: removed) = closed._sealedReporting();
        if (tape.active case final waiting?) {
          if (index == chips.length - 1 || !_waitsForItsNumber(waiting)) {
            return _changed(tape, removed: removed);
          }
          tape = tape._withOperatorSetAside(waiting);
        }
      }
    }
    // The seal may have removed results before the tapped chip, so it is
    // found again by identity, never by the index the tap carried.
    final tapped = chips[index];
    final found = tape.chips.indexWhere(
      (chip) => identical(chip, tapped) || _isMarkedCopyOf(chip, tapped),
    );
    if (tapped case final BracketChip closed) {
      return tape._reopenedAt(found, closed, removed: removed);
    }
    return _changed(
      tape._replaceChipAt(
        found,
        tape
            ._reactivated(tape.chips[found] as ValueChip)
            .copyWith(isEditing: true),
      ),
      removed: removed,
    );
  }

  static bool _waitsForItsDivisor(ValueChip chip) =>
      chip.operator == Operator.divide && chip.entry.isEmpty;

  static bool _waitsForItsNumber(ValueChip chip) =>
      !chip.isEditing && _isAnEmptyStep(chip);

  static bool _isAnEmptyStep(TapeChip chip) => switch (chip) {
    ValueChip(operator: _?, :final entry) => entry.isEmpty,
    _ => false,
  };

  static bool _needsAValueBefore(TapeChip chip) => switch (chip) {
    ValueChip(operator: _?) ||
    BracketChip(operator: _?) ||
    ErrorChip(answer: null) => true,
    _ => false,
  };

  bool _nextStepNeedsTheChipAt(int index, {required bool hasOperator}) {
    if (index == chips.length - 1) return false;
    final next = chips[index + 1];
    if (!_needsAValueBefore(next)) return false;
    return next is ErrorChip || !hasOperator;
  }

  TapeOutcome _reopenedAt(
    int index,
    BracketChip closed, {
    List<String> removed = const [],
  }) => _changed(
    _replaceChipAt(index, _reopened(closed)),
    notice: TapeNotice.editingThisGroup,
    removed: removed,
  );

  TapeOutcome _leavingEdit(TapeOutcome Function(Tape sealed) key) {
    final closed = _withFractionClosedAsInches();
    if (closed._unfinished case final refusal?) return refusal;
    final (:tape, :removed) = closed._sealedReporting();
    return switch (key(tape)) {
      TapeChanged(tape: final after, :final notice) when removed.isNotEmpty =>
        _changed(after, notice: notice, removed: removed),
      final outcome => outcome,
    };
  }

  TapeOutcome _withChipRemoved(int index) {
    final remaining = _with([
      ...chips.sublist(0, index),
      ...chips.sublist(index + 1),
    ]);
    final (:tape, :removed) = remaining._recomputedFrom(
      index,
      removesStale: true,
    );
    return _changed(tape._withOperatorWaitingAgain(), removed: removed);
  }

  static TapeOutcome _changed(
    Tape tape, {
    TapeNotice? notice,
    List<String> removed = const [],
  }) => TapeChanged(
    tape,
    notice: removed.isNotEmpty ? TapeNotice.resultRemoved : notice,
    removed: removed,
  );

  ({Tape tape, List<String> removed}) _recomputedAfter(
    int index, {
    required bool removesStale,
  }) {
    if (index >= chips.length - 1) return (tape: this, removed: const []);
    return _recomputedFrom(index + 1, removesStale: removesStale);
  }

  ({Tape tape, List<String> removed}) _recomputedFrom(
    int first, {
    required bool removesStale,
  }) {
    final kept = <TapeChip>[...chips.sublist(0, first)];
    final removed = <String>[];
    final broken = <int>{};
    var leftWentMissing = false;
    var divisorWaits = false;
    for (final (offset, chip) in chips.sublist(first).indexed) {
      final index = first + offset;
      if (divisorWaits) {
        kept.add(chip);
        continue;
      }
      final TapeChip? rebuilt;
      switch (chip) {
        case ResultChip(key: calcKey)
            when removesStale && _chainOf(index).any(broken.contains):
          rebuilt = null;
        case final ResultChip result
            when removesStale &&
                broken.contains(index - 1) &&
                TrigFunction.values.any(
                  (function) => _isAnswerOf(result, function),
                ):
          rebuilt = null;
        case ErrorChip(trigKey: _?)
            when removesStale && broken.contains(index - 1):
          rebuilt = null;
        case final ResultChip result:
          rebuilt = _with(kept)._rebuilt(result, closesTheEdit: removesStale);
        case final ErrorChip error
            when !_isDivisionByZeroBeforeItsDivisor(index):
          rebuilt = _with(
            kept,
          )._rebuiltError(error, closesTheEdit: removesStale);
        default:
          kept.add(leftWentMissing ? _markedAsLost(chip) : chip);
          leftWentMissing = false;
          continue;
      }
      if (rebuilt case ErrorChip(
        error: CalculationError.divisionByZero,
        :final readIn,
        :final readInDimension,
      )) {
        if (kept.lastOrNull
            case ValueChip(operator: Operator.divide) && final divisor
            when _with(kept)._lastChainFailsOnlyAtItsEnd) {
          kept.removeLast();
          kept.add(
            ErrorChip(
              CalculationError.divisionByZero,
              readIn: readIn,
              readInDimension: readInDimension,
            ),
          );
          kept.add(_reopenedEmpty(divisor));
          leftWentMissing = false;
          divisorWaits = true;
          continue;
        }
      }
      if (rebuilt != null) {
        kept.add(rebuilt);
        leftWentMissing = false;
      } else if (!removesStale) {
        kept.add(chip);
      } else if (chip
          case ResultChip(:final key) || ErrorChip(answerKey: final key?)) {
        broken.add(index);
        removed.add(key);
        leftWentMissing = key != calcKey;
      }
    }
    return (tape: _with(kept), removed: removed);
  }

  ValueChip _reopenedEmpty(ValueChip divisor) => divisor.copyWith(
    entry: const EntryBuffer(),
    exact: () => null,
    poundsPerTon: () => null,
    isActive: true,
    isEditing: true,
    isPercent: false,
  );

  int get _lastChainStart => _chainOf(chips.length).lastOrNull ?? chips.length;

  ChainOutcome get _lastChainTotal =>
      evaluator.answerOf(chips.sublist(_lastChainStart));

  bool get _lastChainFailsOnlyAtItsEnd =>
      evaluator.fold(chips.sublist(_lastChainStart, chips.length - 1))
          is! ChainFailed;

  Iterable<int> _chainOf(int index) sync* {
    for (var at = index - 1; at >= 0; at--) {
      yield at;
      final chip = chips[at];
      final leadsOn = switch (chip) {
        ValueChip(:final operator) => operator != null,
        BracketChip(:final operator) => operator != null,
        ResultChip(:final operator) => operator != null,
        ErrorChip() => _isDivisionByZeroBeforeItsDivisor(at),
      };
      if (!leadsOn) return;
    }
  }

  bool _isDivisionByZeroBeforeItsDivisor(int index) =>
      chips[index] is ErrorChip &&
      (chips[index] as ErrorChip).isAnOpenDivisionByZero &&
      index + 1 < chips.length &&
      switch (chips[index + 1]) {
        ValueChip(operator: Operator.divide) ||
        BracketChip(operator: Operator.divide) => true,
        TapeChip() => false,
      };

  TapeChip? _rebuiltError(ErrorChip error, {required bool closesTheEdit}) {
    if (error.trigKey case final key?) {
      return _rebuilt(
        ResultChip(key: key, value: const Scalar(0)),
        closesTheEdit: closesTheEdit,
      );
    }
    if (error.answer case final answer?) {
      return _rebuilt(answer, closesTheEdit: closesTheEdit, wasTooLarge: true);
    }
    return _withinTheEdit(
      _rebuiltCalcError(error, closesTheEdit: closesTheEdit),
      closesTheEdit: closesTheEdit,
    );
  }

  TapeChip? _rebuiltCalcError(ErrorChip error, {required bool closesTheEdit}) =>
      switch (_lastChainTotal) {
        ChainFailed(error: final failure) => ErrorChip(
          failure,
          replacesAResult: true,
          readIn: error.readIn,
          readInDimension: error.readInDimension,
        ),
        ChainValue(:final value, :final isCalculation)
            when isCalculation || _lastChainIsALoneClosedBracket =>
          _orTooLarge(
            _calcReadIn(
              error.readIn,
              isCalculation
                  ? formatter.asLanded(value)
                  : _spelledAsAnAnswer(value),
              pickedFor: error.readInDimension,
              isUnitTapped: error.readIn != null,
              closesTheEdit: closesTheEdit,
            ),
          ),
        _ => null,
      };

  ResultChip _calcReadIn(
    Unit? unit,
    Quantity value, {
    required Dimension? pickedFor,
    required bool isUnitTapped,
    required bool closesTheEdit,
    Operator? operator,
  }) {
    final isAnotherKind = pickedFor != null && pickedFor != value.dimension;
    if (isAnotherKind && closesTheEdit) {
      return ResultChip(key: calcKey, value: value, operator: operator);
    }
    return ResultChip(
      key: calcKey,
      value: isAnotherKind ? value : _readIn(value, unit),
      operator: operator,
      isUnitTapped: isUnitTapped,
      readIn: unit,
      readInDimension: isAnotherKind ? pickedFor : null,
    );
  }

  static Dimension? _kindReadIn(ResultChip result) => result.readIn == null
      ? null
      : result.readInDimension ?? result.value.dimension;

  TapeChip? _withinTheEdit(TapeChip? rebuilt, {required bool closesTheEdit}) =>
      rebuilt is ErrorChip && !closesTheEdit ? null : rebuilt;

  TapeChip _orTooLarge(ResultChip answer, {bool replacesAResult = true}) =>
      formatter.isTooLarge(answer.value)
      ? _tooLarge(answer, replacesAResult: replacesAResult)
      : answer;

  static ErrorChip _tooLarge(
    ResultChip answer, {
    required bool replacesAResult,
  }) => ErrorChip(
    CalculationError.outOfRange,
    replacesAResult: replacesAResult,
    readIn: answer.readIn,
    trigKey: TrigFunction.named(answer.key)?.key,
    readInDimension: _kindReadIn(answer),
    answer: _isANamedAnswer(answer.key) ? answer : null,
  );

  static bool _isANamedAnswer(String key) =>
      key != calcKey &&
      TrigFunction.named(key) == null &&
      !DeterministicRules.isPitchKey(key);

  bool get _lastChainIsALoneClosedBracket =>
      switch ([for (final index in _chainOf(chips.length)) chips[index]]) {
        [BracketChip(isOpen: false)] => true,
        _ => false,
      };

  TapeChip? _rebuilt(
    ResultChip result, {
    required bool closesTheEdit,
    bool wasTooLarge = false,
  }) {
    if (TrigFunction.values.any((function) => _isAnswerOf(result, function))) {
      final rebuilt = rebuiltTrigAnswer(result);
      if (rebuilt == null) return null;
      return _withinTheEdit(_orTooLarge(rebuilt), closesTheEdit: closesTheEdit);
    }
    if (result.size case final size?) {
      return _withinTheEdit(
        _recounted(result, size),
        closesTheEdit: closesTheEdit,
      );
    }
    if (result.rate case final rate?) {
      return _withinTheEdit(
        _recosted(result, rate),
        closesTheEdit: closesTheEdit,
      );
    }
    if (result.density case final density?) {
      return _withinTheEdit(
        _reweighed(result, density, wasTooLarge: wasTooLarge),
        closesTheEdit: closesTheEdit,
      );
    }
    if (isACoveredAreaKey(result.key)) {
      return _withinTheEdit(
        _coveredAgain(result),
        closesTheEdit: closesTheEdit,
      );
    }
    if (result.key == calcKey) {
      final rebuilt = switch (_lastChainTotal) {
        ChainValue(:final value, :final isCalculation)
            when isCalculation || _lastChainIsALoneClosedBracket =>
          _orTooLarge(
            _calcReadIn(
              result.readIn,
              _inTheAngleSpellingOf(
                result,
                isCalculation
                    ? formatter.asLanded(value)
                    : _spelledAsAnAnswer(value),
              ),
              pickedFor: _kindReadIn(result),
              operator: result.operator,
              isUnitTapped: result.isUnitTapped,
              closesTheEdit: closesTheEdit,
            ),
          ),
        ChainFailed(:final error) => ErrorChip(
          error,
          replacesAResult: true,
          readIn: result.readIn,
          readInDimension: _kindReadIn(result),
        ),
        _ => null,
      };
      return _withinTheEdit(rebuilt, closesTheEdit: closesTheEdit);
    }

    final answers = const DeterministicRules().answersFor(
      namedValues,
      formatter: formatter,
    );
    for (final answer in answers) {
      if (answer.key == result.key) {
        return _withinTheEdit(
          _orTooLarge(
            ResultChip(
              key: result.key,
              value: _inTheReadingOf(result, formatter.asLanded(answer.value)),
              operator: result.operator,
              isUnitTapped: result.isUnitTapped,
              readIn: result.readIn,
            ),
          ),
          closesTheEdit: closesTheEdit,
        );
      }
    }
    if (DeterministicRules.isPitchKey(result.key)) {
      for (final answer in answers) {
        if (DeterministicRules.isPitchKey(answer.key)) {
          if ((answer.value, result.value) case (
            final Angle pitch,
            Angle(:final spelling),
          )) {
            return _unlessTooLarge(
              ResultChip(
                key: result.key,
                value: pitch.spelledAs(spelling),
                operator: result.operator,
              ),
            );
          }
        }
      }
    }
    return null;
  }

  TapeChip? _coveredAgain(ResultChip covered) {
    // A covered area is made again from what it named: the answer of the
    // named values it was ([ResultChip.namedFrom]: Area, Wall area…), or for
    // a Calc and a typed area the area the chain before it comes to; with
    // nothing left to name, the chip goes.
    final from = covered.namedFrom;
    final total = _lastChainTotal;
    final isOfTheChain = from == null || from == calcKey;
    if (total case ChainFailed(
      error: CalculationError.outOfRange,
    ) when isOfTheChain) {
      return _tooLargeAsItsValue(covered);
    }
    final area = isOfTheChain
        ? switch (total) {
            ChainValue(value: final Area area) => area,
            _ => null,
          }
        : const DeterministicRules()
              .answersFor(namedValues, formatter: formatter)
              .where((answer) => answer.key == from)
              .map((answer) => answer.value)
              .whereType<Area>()
              .firstOrNull;
    if (area == null) return null;
    return _orTooLarge(
      ResultChip(
        key: covered.key,
        value: _inTheReadingOf(covered, _areaShown(area)),
        operator: covered.operator,
        isUnitTapped: covered.isUnitTapped,
        readIn: covered.readIn,
        namedFrom: from,
      ),
    );
  }

  ResultChip? _unlessTooLarge(ResultChip rebuilt) =>
      formatter.isTooLarge(rebuilt.value) ? null : rebuilt;

  TapeChip? _recounted(ResultChip count, PieceSize size) {
    // A count is made again from the area before it at the size it was made
    // at (rule 4.7: "recomputes in place"); with no area left to count, or an
    // area of zero or less, there is no count and the chip goes. Under an area
    // that is Too large the count is Too large too, and comes back with the
    // area, at the size asked for here (rule 4.8; decision tree row 665).
    final counted = chips.reversed.skip(acceptedCounts.length).firstOrNull;
    if (counted case ErrorChip(answer: _?)) {
      return _tooLargeAsItsValue(
        ResultChip(key: count.key, value: count.value, size: size),
      );
    }
    final area = _finishedAreaIn(counted);
    final trade = Trade.values
        .where((trade) => trade.resultKey == count.key)
        .firstOrNull;
    if (area == null || trade == null) return null;
    return switch (const Trades().countsFor(trade, area, [size])) {
      [final made] => _orTooLarge(
        ResultChip(key: count.key, value: made.value, size: size),
      ),
      _ => null,
    };
  }

  // TODO: [CA-1754] Show a dash when the line before this one is over the
  // limit, or is zero or less. This line then has no value of its own.
  // https://ripplearc.youtrack.cloud/issue/CA-1754
  static ErrorChip _tooLargeAsItsValue(ResultChip answer) => ErrorChip(
    CalculationError.outOfRange,
    replacesAResult: true,
    answer: answer,
  );

  TapeChip? _recosted(ResultChip cost, CostRate rate) {
    // A cost is made again from the value the tape ends on — the chips
    // before the cost, as the rebuild hands them — at the rate it was priced
    // at (rule 4.7: "recomputes in place"), a typed value as it was typed
    // (row 624), and still at that rate when the edit or a new System of
    // units writes the value in another unit; with no priced value left
    // before it there is no cost and the chip goes. An acre has no rate, so
    // an area above the limit in ft² that reads in acres is priced in ft²,
    // as its offer is, also when the user picked the acre: 40000ft × 1000ft at
    // $0.10/ft² is $4,000,000.00, not the price of the rounded 918.2736acre.
    // Under a value that is Too large the cost is Too large too, and comes
    // back with the value (rule 4.8; decision tree rows 665 and 803).
    final priced = pricedChip;
    if (priced case ErrorChip(error: CalculationError.outOfRange)) {
      return _tooLargeAsItsValue(cost);
    }
    final (value, isSheetCount) = switch (priced) {
      ResultChip(:final key, :final value) => (
        RateUnit.of(value) == null ? formatter.beforeTheMove(value) : value,
        key == Trade.drywall.resultKey,
      ),
      final ValueChip chip => (chip.value(parser), false),
      _ => (null, false),
    };
    if (value == null) return null;
    return switch (const Trades().costAt(
      rate,
      value,
      isSheetCount: isSheetCount,
      isTyped: priced is ValueChip,
    )) {
      final made? => ResultChip(key: cost.key, value: made.cost, rate: rate),
      null => null,
    };
  }

  TapeChip? _reweighed(
    ResultChip weight,
    NamedDensity density, {
    required bool wasTooLarge,
  }) {
    // A weight is made again from the volume before it, as a cost is priced
    // again (rules 4.7 and 4.8), as the material it was weighed as and in
    // the unit a unit key read it in; with no volume left before it, or with
    // board feet (row 680), the chip goes. A new weight above 19,999,999.99,
    // or one of a volume that is Too large, stays as Too large and comes back
    // with the next edit (rule 4.8; decision tree row 804). A weight that the
    // edit does not change stays as it is, also when only a new System of
    // units carried it above the limit, but one that read Too large before
    // the edit still does (Section 5.3).
    final weighed = pricedChip;
    if (weighed case ErrorChip(error: CalculationError.outOfRange)) {
      return _tooLargeAsItsValue(weight);
    }
    final volume = switch (weighed) {
      ResultChip(value: final Volume volume) => volume,
      final ValueChip chip => switch (chip.value(parser)) {
        final Volume volume => volume,
        _ => null,
      },
      _ => null,
    };
    if (volume == null || volume.isMadeInBoardFeet) return null;
    return switch (const Trades().weightsFor(
      volume,
      [density],
      system: preferences.system,
      isTyped: weighed is ValueChip,
    )) {
      [final made]
          when !wasTooLarge &&
              _inTheReadingOf(weight, made.weight) == weight.value =>
        weight,
      [final made] => _orTooLarge(
        ResultChip(
          key: weight.key,
          value: _inTheReadingOf(weight, made.weight),
          isUnitTapped: weight.isUnitTapped,
          readIn: weight.readIn,
          density: density,
        ),
      ),
      _ => null,
    };
  }

  Quantity _inTheReadingOf(ResultChip result, Quantity value) =>
      _readIn(_inTheAngleSpellingOf(result, value), result.readIn);

  Quantity _inTheAngleSpellingOf(ResultChip result, Quantity value) {
    if ((value, result.value) case (
      final Angle angle,
      Angle(:final spelling),
    )) {
      return angle.spelledAs(spelling);
    }
    return value;
  }

  Quantity _readIn(Quantity value, Unit? unit) {
    if (unit == null) return value;
    final picked = formatter.asOffered(ladder.spelledAsPicked(value, unit));
    return formatter.isTooLarge(picked) ? value : picked;
  }

  static Unit? _unitOf(Quantity value) => switch (value) {
    Length(:final unit) ||
    Area(:final unit) ||
    Volume(:final unit) ||
    Weight(:final unit) => unit,
    Angle() || Scalar() || Money() => null,
  };

  Tape _replaceChipAt(int index, TapeChip chip) =>
      _with([...chips.sublist(0, index), chip, ...chips.sublist(index + 1)]);

  /// The tape with a chip added at the end. The active chip, if any, is
  /// sealed first, wherever it sits, so that the new chip is the one the
  /// keys write into.
  Tape append(TapeChip chip) {
    final sealed = _sealed();
    return sealed._with([...sealed.chips, chip]);
  }

  TapeOutcome _typedInside(int index, TapeOutcome Function(Tape inner) key) {
    if (openBracket?.inner.lastOrNull is ErrorChip) {
      return const TapeRefused(TapeRefusal.bracketHoldsTooLarge);
    }
    return _inside(index, key);
  }

  TapeOutcome _inside(int index, TapeOutcome Function(Tape inner) key) {
    final bracket = chips[index] as BracketChip;
    return switch (key(_with(bracket.inner))) {
      TapeChanged(:final tape, :final notice) => TapeChanged(
        _replaceChipAt(index, bracket.copyWith(inner: tape.chips)),
        notice: notice,
      ),
      final TapeOutcome refused => refused,
    };
  }

  BracketChip _reopened(BracketChip closed) {
    final inner = closed.inner;
    final reopened = closed.copyWith(
      isOpen: true,
      original: () => closed.inner,
    );
    if (inner.isNotEmpty) {
      if (inner.last case final ValueChip last) {
        return reopened.copyWith(
          inner: [...inner.sublist(0, inner.length - 1), _reactivated(last)],
        );
      }
    }
    return reopened;
  }

  TapeOutcome _bracketRemoved(int index, BracketChip bracket) {
    if (index == chips.length - 1) return TapeChanged(_removeBracket(bracket));
    // in the middle the bracket's place stays open as the chip being
    // edited — the operator before it waiting for its number again, or the
    // empty first chip "…" of the chain (rule 4.8) — and the answers after
    // it stand until a value is typed, as they do through any edit
    final (:tape, :removed) = _with([
      ...chips.sublist(0, index),
      ValueChip(operator: bracket.operator, isEditing: true),
      ...chips.sublist(index + 1),
    ])._recomputedFrom(index + 1, removesStale: false);
    return _changed(tape, removed: removed);
  }

  Tape _removeBracket(BracketChip bracket) {
    final before = chips.sublist(0, chips.length - 1);
    if (bracket.operator case final operator?) {
      return _with([...before, ValueChip(operator: operator)]);
    }
    if (before.isNotEmpty && before.last is ValueChip) {
      final previous = before.last as ValueChip;
      return _with([
        ...before.sublist(0, before.length - 1),
        _reactivated(previous),
      ]);
    }
    return _with(before);
  }

  TapeOutcome _replaceLastChip(TapeChip chip) =>
      TapeChanged(_replaceLastWith(chip));

  Tape _replaceLastWith(TapeChip chip) =>
      _with([...chips.sublist(0, chips.length - 1), chip]);

  TapeOutcome _entry(ValueChip chip, EntryOutcome outcome) => switch (outcome) {
    EntryChanged(:final buffer) => _replaceLast(
      chip.copyWith(
        entry: buffer,
        exact: buffer.isEmpty ? () => null : null,
        poundsPerTon: () => _tonTypedUnder(chip, buffer),
      ),
    ),
    EntryCarried(:final buffer) => _changedActive(
      chip.copyWith(
        entry: buffer,
        poundsPerTon: () => _tonTypedUnder(chip, buffer),
      ),
      notice: TapeNotice.carriedOver,
    ),
    EntrySplit(:final finished, :final started) => TapeChanged(
      _replaceActive(chip.copyWith(entry: finished)).append(
        ValueChip(
          entry: started,
          poundsPerTon: _tonTypedUnder(const ValueChip(), started),
        ),
      ),
    ),
    EntryRefused(:final reason) => TapeEntryRefused(reason),
  };

  ValueChip _respelled(ValueChip chip, Quantity value, List<Token> tokens) {
    final spelled = EntryBuffer(List.unmodifiable(tokens));
    return chip.copyWith(
      entry: spelled,
      exact: () => (value: value, spelled: spelled),
      poundsPerTon: () => _tonTypedUnder(chip, spelled),
    );
  }

  int? _tonTypedUnder(ValueChip chip, EntryBuffer buffer) {
    final tons = _tonTokens(buffer);
    if (tons == 0) return null;
    return tons > _tonTokens(chip.entry) ? poundsPerTon : chip.poundsPerTon;
  }

  int _tonTokens(EntryBuffer entry) =>
      entry.tokens.where((token) => token.unit == Unit.ton).length;

  TapeOutcome _convertResult(ResultChip result, Unit unit) {
    final outcome = ladder.pressOnResult(result.value, unit);
    return switch (outcome) {
      UnitKeyConverted(:final value) when formatter.isTooLarge(value) =>
        const TapeEntryRefused(EntryRefusal.tooLarge),
      UnitKeyConverted(:final value) => TapeChanged(
        _with([
          ...chips.sublist(0, chips.length - 1),
          ResultChip(
            key: result.key,
            value: value,
            operator: result.operator,
            isUnitTapped: true,
            readIn: unit,
            namedFrom: result.namedFrom,
            density: result.density,
          ),
        ]),
      ),
      UnitKeyRaised() => const TapeUnitRefused(
        UnitKeyRefused(UnitKeyRefusal.keepsLength),
      ),
      UnitKeyRefused(:final reason, :final alternative?)
          when formatter.isTooLarge(alternative) =>
        TapeUnitRefused(UnitKeyRefused(reason)),
      UnitKeyRefused() => TapeUnitRefused(outcome),
    };
  }

  Tape _sealed() => _sealedReporting().tape;

  ({Tape tape, List<String> removed}) _sealedReporting() {
    final (:tape, :removed) = _sealedInPlace();
    return (tape: tape._withOperatorWaitingAgain(), removed: removed);
  }

  ({Tape tape, List<String> removed}) _sealedInPlace() {
    final closed = _withFieldClosed();
    final chip = closed.active;
    if (chip == null) return (tape: this, removed: const []);
    final sealed = chip.copyWith(isActive: false, isEditing: false);
    if (chip.isEditing) {
      if (closed._withTheDivisionBeforeRepaired(sealed) case final repaired?) {
        return repaired;
      }
    }
    return closed._replacedActive(sealed);
  }

  ({Tape tape, List<String> removed})? _withTheDivisionBeforeRepaired(
    ValueChip divisor,
  ) {
    final index = _activeIndex;
    if (index == null || index == 0) return null;
    if (divisor.operator != Operator.divide || divisor.entry.isEmpty) {
      return null;
    }
    if (chips[index - 1]
        case ErrorChip(
              error: CalculationError.divisionByZero,
              replacesAResult: false,
            ) &&
            final error) {
      final repaired = _with([...chips.sublist(0, index - 1), divisor]);
      final landed = repaired._rebuiltError(error, closesTheEdit: true);
      if (landed case ErrorChip(error: CalculationError.divisionByZero)) {
        return (
          tape: _replaceChipAt(index, _reopenedEmpty(divisor)),
          removed: const [],
        );
      }
      return _with([
        ...repaired.chips,
        ?landed,
        ...chips.sublist(index + 1),
      ])._recomputedFrom(index + (landed == null ? 0 : 1), removesStale: true);
    }
    return null;
  }

  Tape _withFieldClosed() {
    final chip = active;
    if (chip == null) return this;
    final entry = chip.entry.sealed;
    if (identical(entry, chip.entry)) return this;
    return _replaceActive(_withEntry(chip, entry));
  }

  ValueChip _reactivated(ValueChip chip) =>
      _withEntry(chip, chip.entry.reopened).copyWith(isActive: true);

  ValueChip _withEntry(ValueChip chip, EntryBuffer entry) => chip.copyWith(
    entry: entry,
    exact: switch (chip.exactValue) {
      final value? => () => (value: value, spelled: entry),
      null => null,
    },
  );

  TapeOutcome _replaceLast(ValueChip chip) => _changedActive(chip);

  TapeOutcome _changedActive(ValueChip chip, {TapeNotice? notice}) {
    final (:tape, :removed) = _replacedActive(chip);
    return _changed(tape, notice: notice, removed: removed);
  }

  Tape _replaceActive(ValueChip chip) => _replacedActive(chip).tape;

  ({Tape tape, List<String> removed}) _replacedActive(ValueChip chip) {
    final index = _activeIndex;
    if (index == null) return (tape: append(chip), removed: const []);
    return _replaceChipAt(
      index,
      chip,
    )._recomputedAfter(index, removesStale: !chip.isActive);
  }

  Tape _with(List<TapeChip> chips) =>
      Tape(chips: chips, preferences: preferences);

  @override
  List<Object?> get props => [chips, preferences];
}
