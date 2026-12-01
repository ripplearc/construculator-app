import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/trades.dart';
import 'package:equatable/equatable.dart';

/// The questions the ladder asks, in order, to choose the strip (UX Design
/// Doc rule 4.4): the first one answered yes is the rung the strip stops
/// at. A result's implications (its cost, its weight) wait for the
/// product owner's next decision on CA-1073 and have no rung yet, and the
/// remembered values a function key offers back are G3's drawer (CA-1074;
/// term 2.11): until then a key with nothing typed under it shows the
/// placeholder, as rule 4.4 ends ("Otherwise the placeholder").
enum LadderRung {
  /// 1: the chain holds an error or a step it cannot compute, or a bracket
  /// is open. The strip shows nothing.
  error,

  /// 2: an area on the display, or a count just accepted from it: the
  /// stored sizes that are still on offer.
  tradeFollowOn,

  /// 3: the named values match a rule, a trig chip waits for its answer, or
  /// an operator has values on both sides.
  rules,

  /// A value on the display, a finished typed one or a result, with
  /// nothing smarter to say: its conversions alone (term 2.12; decision
  /// tree rows 329 and 332).
  conversions,

  /// No rung of this ladder answered: the placeholder shows.
  none,
}

/// Why the strip shows nothing at [LadderRung.error].
enum StripSilence {
  /// A bracket is open (Section 7: no preview until the group closes).
  openBracket,

  /// The chain holds an error chip or a step it cannot compute (Section
  /// 5: "after an error the area stays empty on purpose").
  chainFailed,
}

/// One question of the ladder as the trace records it: the rung asked and
/// whether it answered.
final class LadderStep extends Equatable {
  /// The rung that was asked.
  final LadderRung rung;

  /// Whether it had something to say.
  final bool applies;

  /// The answer [applies] the ladder got when it asked [rung].
  const LadderStep(this.rung, {required this.applies});

  @override
  List<Object?> get props => [rung, applies];
}

/// What kind of chip an offer is drawn as, and what accepting it lands.
enum StripOfferKind {
  /// An answer of the rules or of a trig chip, landed under its key.
  answer,

  /// The running total of the chain, which = lands as Calc.
  runningTotal,

  /// A count of the area on the display at one stored size.
  materialCount,
}

/// One chip of the strip's row 1: what it is called, what it is worth, and
/// for a count the stored size it was counted at.
final class StripOffer extends Equatable {
  /// The key the offer is labelled by.
  final String key;

  /// The offered value.
  final Quantity value;

  /// What kind of offer it is.
  final StripOfferKind kind;

  /// The count behind a [StripOfferKind.materialCount]; `null` otherwise.
  final TradeCount? count;

  /// An offer of [value] under [key], drawn as [kind].
  const StripOffer({
    required this.key,
    required this.value,
    required this.kind,
    this.count,
  });

  @override
  List<Object?> get props => [key, value, kind, count];
}

/// What the ladder chose for a tape: the rung it stopped at, row 1 of the
/// strip, and the trace of every question asked on the way.
final class Arbitration extends Equatable {
  /// The first rung that answered.
  final LadderRung rung;

  /// Row 1 of the strip, in the order it is drawn.
  final List<StripOffer> offers;

  /// Why the strip is empty at [LadderRung.error]; `null` at any other
  /// rung.
  final StripSilence? silence;

  /// The area the trade rung counts, or `null` when nothing on the display
  /// is one. A silent strip names it too: the detail panel's table lists
  /// its counts while row 1 shows nothing.
  final Area? countedArea;

  /// Every count of [countedArea], the accepted ones included: what the
  /// detail panel's table lists.
  final List<TradeCount> counts;

  /// The value on the display in its other units, in the order the strip
  /// lists them (term 2.12); empty while the strip is silent, and for a
  /// value with no other reading.
  final List<Quantity> conversions;

  /// The questions asked, in order, up to the rung that answered.
  final List<LadderStep> trace;

  /// Whether the strip shows its placeholder, "Suggestions": no rung
  /// answered (Section 1.2; decision tree row 122). A silent strip shows
  /// nothing at all (Section 1.2: "after an error the area stays empty on
  /// purpose").
  bool get showsPlaceholder => rung == LadderRung.none;

  /// What the ladder chose: the [rung] it stopped at and the [trace] of
  /// the questions that led there.
  const Arbitration({
    required this.rung,
    required this.trace,
    this.offers = const [],
    this.silence,
    this.countedArea,
    this.counts = const [],
    this.conversions = const [],
  });

  @override
  List<Object?> get props => [
    rung,
    offers,
    silence,
    countedArea,
    counts,
    conversions,
    trace,
  ];
}
