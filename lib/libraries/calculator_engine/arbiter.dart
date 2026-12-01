import 'package:construculator/libraries/calculator_engine/chain_evaluator.dart';
import 'package:construculator/libraries/calculator_engine/cost.dart';
import 'package:construculator/libraries/calculator_engine/deterministic_rules.dart';
import 'package:construculator/libraries/calculator_engine/models/arbitration.dart';
import 'package:construculator/libraries/calculator_engine/models/chip.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/trade_stores.dart';
import 'package:construculator/libraries/calculator_engine/quantity_formatter.dart';
import 'package:construculator/libraries/calculator_engine/tape.dart';
import 'package:construculator/libraries/calculator_engine/trades.dart';
import 'package:construculator/libraries/calculator_engine/unit_converter.dart';
import 'package:equatable/equatable.dart';

/// The arbiter: the pure function that decides what the suggestion strip
/// shows after every key press (UX Design Doc term 2.8, rule 4.4;
/// requirement R5), the port of the prototype's `arbitrateCore`. It walks
/// the ladder and stops at the first rung with something to say, and
/// records each question in [Arbitration.trace].
///
/// Rung 1, the error state: the strip is silent while the chain holds an
/// error chip or a step it cannot compute, and while a bracket is open.
/// Rung 2, the trade follow-ons: an area on the display — an accepted Area
/// or a typed one, never a Calc — earns a drywall count for every stored
/// sheet size, the rule answers behind them; once a count is accepted the
/// row holds the other sizes alone. Rung 3, the rules: a trig chip's
/// answer leads when the chip stands alone or builds its own ratio, the
/// running total takes the row while an operator has values on both sides,
/// and otherwise the named values earn the answers not yet landed, a
/// volume on the display its weights behind them. Rung 4, the
/// implications: the cost of the value on the display at the stored rate
/// of its unit, and the weight of a volume for every stored density, when
/// no rule has the row (term 2.10; Section 9); behind the rule answers the
/// cost comes first and the weights after it (decision tree rows 231, 237
/// and 238). The conversions: a value on the display with nothing smarter
/// to say has only its other units, which fill row 2 at every rung (term
/// 2.12; decision tree rows 329 and 332). Below that the placeholder shows,
/// a function key pressed with nothing typed under it included: the
/// remembered values it would offer back are G3's drawer (CA-1074; term
/// 2.11), and with no drawer the rule 4.4 ladder ends on "Otherwise the
/// placeholder".
class Arbiter extends Equatable {
  final DeterministicRules _rules;
  final Trades _trades;

  /// Creates the arbiter over the geometry rules and the material rules.
  const Arbiter({
    this._rules = const DeterministicRules(),
    this._trades = const Trades(),
  });

  /// The strip [tape] earns over [stores].
  Arbitration arbitrate(Tape tape, TradeStores stores) {
    final area = tape.countedArea;
    final trade = tape.countedAreaTrade;
    final counts = area == null
        ? const <TradeCount>[]
        : [
            for (final count in _trades.countsFor(
              trade,
              area,
              stores.sizesFor(trade),
            ))
              if (!tape.formatter.isTooLarge(count.value)) count,
          ];
    final silence = _silenceOf(tape);
    final volume = _volumeOnDisplay(tape);
    final priced = _pricedOnDisplay(tape);
    if (silence != null) {
      return Arbitration(
        rung: LadderRung.error,
        silence: silence,
        countedArea: area,
        counts: counts,
        weighedVolume: volume,
        pricedValue: priced.value,
        trace: const [LadderStep(LadderRung.error, applies: true)],
      );
    }
    final accepted = tape.acceptedCounts;
    final weighsAlready = tape.acceptedWeights.isNotEmpty;
    final runningTotal = switch (tape.runningTotal) {
      ChainValue(:final value, isCalculation: true) => StripOffer(
        key: Tape.calcKey,
        value: tape.formatter.asOffered(value),
        kind: StripOfferKind.runningTotal,
      ),
      _ => null,
    };
    final trigAnswer = switch (tape.trigAnswer) {
      final answer? => _answer(answer, tape.formatter),
      null => null,
    };
    final trigLeads = trigAnswer != null && !tape.trigAnswerContinuesAChain;
    final countOffers = runningTotal != null
        ? const <StripOffer>[]
        : _notYetAccepted(counts, accepted);
    final ruleOffers =
        runningTotal != null || accepted.isNotEmpty || weighsAlready
        ? const <StripOffer>[]
        : ruleAnswersFor(tape);
    final weights = runningTotal != null || accepted.isNotEmpty
        ? const <StripOffer>[]
        : _weightsOf(volume, tape, stores);
    final cost = runningTotal != null ? null : _costOf(priced, stores, tape);
    final conversions = conversionsFor(tape);
    final follows =
        accepted.isNotEmpty || weighsAlready || countOffers.isNotEmpty;
    final answers =
        trigAnswer != null || runningTotal != null || ruleOffers.isNotEmpty;
    final implies = weights.isNotEmpty || cost != null;
    final converts = conversions.isNotEmpty;
    return Arbitration(
      rung: follows
          ? LadderRung.tradeFollowOn
          : answers
          ? LadderRung.rules
          : implies
          ? LadderRung.implications
          : converts
          ? LadderRung.conversions
          : LadderRung.none,
      offers: [
        if (trigLeads) trigAnswer,
        ?runningTotal,
        ...countOffers,
        ...ruleOffers,
        if (trigAnswer != null && !trigLeads) trigAnswer,
        if (!weighsAlready) ?cost,
        ...weights,
        if (weighsAlready) ?cost,
      ],
      countedArea: area,
      counts: counts,
      weighedVolume: volume,
      pricedValue: priced.value,
      conversions: conversions,
      trace: [
        const LadderStep(LadderRung.error, applies: false),
        LadderStep(LadderRung.tradeFollowOn, applies: follows),
        if (!follows) LadderStep(LadderRung.rules, applies: answers),
        if (!follows && !answers)
          LadderStep(LadderRung.implications, applies: implies),
        if (!follows && !answers && !implies)
          LadderStep(LadderRung.conversions, applies: converts),
      ],
    );
  }

  /// The value on the display in each unit the strip offers it in: the
  /// value being typed once it is complete, else the chip the tape ends
  /// on. A typed angle is left to the Read-as pill (term 2.14), so is any
  /// number under Pitch (8in under Pitch is a rise per 12in, not a length
  /// to convert), and a pitch answer offers no D:M:S (Section 8); the
  /// ladder lists its other two readings on row 1 instead. A reading above
  /// 19,999,999.99 in its unit is left out, since the unit key refuses it
  /// as Too large (decision tree row 70). Callers past
  /// [arbitrate] see the same list in [Arbitration.conversions], which is
  /// empty while the strip is silent.
  List<Quantity> conversionsFor(Tape tape) {
    final value = switch (tape.beingTyped ?? tape.chips.lastOrNull) {
      ValueChip(key: PlainNumberKeys.pitch) => null,
      final ValueChip chip => switch (chip.value(tape.parser)) {
        Angle() || Scalar() || null => null,
        final value => value,
      },
      ResultChip(:final key, :final value) =>
        DeterministicRules.isPitchKey(key) ? null : value,
      _ => null,
    };
    if (value == null) return const [];
    return [
      for (final spelling in const UnitConverter().offersFor(
        value,
        system: tape.preferences.system,
      ))
        if (!tape.formatter.isTooLarge(spelling)) spelling,
    ];
  }

  static Volume? _volumeOnDisplay(Tape tape) =>
      // The volume on the display: a volume result, or a typed volume no
      // operator leads, the one being typed included, as a typed area earns
      // its counts.
      switch (tape.pricedChip) {
        ResultChip(value: final Volume volume) => volume,
        ValueChip(operator: null) && final chip => switch (chip.value(
          tape.parser,
        )) {
          final Volume volume => volume,
          _ => null,
        },
        _ => null,
      };

  List<StripOffer> _weightsOf(Volume? volume, Tape tape, TradeStores stores) {
    // The first stored material is proposed; after accepting, every other
    // stored material answers the same volume (Section 9, "Weight";
    // decision tree row 509). Board feet are lumber, priced per thousand
    // and never weighed (row 680), whatever unit a tap writes them in, and a
    // weight above 19,999,999.99 is no offer, whatever the material
    // (Section 5, "Too large").
    if (volume == null ||
        volume.isMadeInBoardFeet ||
        tape.isAnEarlierChipOpen) {
      return const [];
    }
    final weighed = [for (final chip in tape.acceptedWeights) chip.density];
    final weights = _trades
        .weightsFor(
          volume,
          stores.densities,
          system: tape.preferences.system,
          isTyped: tape.pricedChip is ValueChip,
        )
        .where((weight) => !tape.formatter.isTooLarge(weight.weight));
    return [
      for (final weight
          in weighed.isEmpty
              ? weights.take(1)
              : weights.where((weight) => !weighed.contains(weight.density)))
        StripOffer(
          key: MaterialWeight.key,
          value: weight.weight,
          kind: StripOfferKind.materialWeight,
          weight: weight,
        ),
    ];
  }

  ({Quantity? value, bool isSheetCount, bool isTyped}) _pricedOnDisplay(
    Tape tape,
  ) {
    // The value a cost can be made from: the result the tape ends on — a
    // sheet count priced by the count it shows, a cost itself priced no
    // further — or a typed value no operator leads, the one being typed
    // included, priced as it was typed (row 624). While an earlier chip is
    // open there is none, as the value may still change.
    final read = tape.isAnEarlierChipOpen ? null : tape.pricedChip;
    final (value, isSheetCount) = switch (read) {
      ResultChip(key: MaterialCost.key) => (null, false),
      ResultChip(:final key, :final value) => (
        value,
        key == Trade.drywall.resultKey,
      ),
      ValueChip(operator: null) && final chip => (
        chip.value(tape.parser),
        false,
      ),
      _ => (null, false),
    };
    final unit = value == null
        ? null
        : MaterialCost.unitFor(value, isSheetCount: isSheetCount);
    return (
      value: unit == null ? null : value,
      isSheetCount: isSheetCount,
      isTyped: read is ValueChip,
    );
  }

  StripOffer? _costOf(
    ({Quantity? value, bool isSheetCount, bool isTyped}) priced,
    TradeStores stores,
    Tape tape,
  ) {
    final value = priced.value;
    if (value == null) return null;
    final cost = _trades.costFor(
      value,
      stores.rates,
      isSheetCount: priced.isSheetCount,
      isTyped: priced.isTyped,
    );
    if (cost == null) return null;
    return StripOffer(
      key: MaterialCost.key,
      value: cost.cost,
      kind: StripOfferKind.cost,
      cost: cost,
    );
  }

  /// The answers the rules compute from the named values of [tape], minus
  /// the ones already landed as result chips: the rule answers of row 1,
  /// and the tiles of the detail panel, which stay while Calc or a count
  /// takes the row.
  List<StripOffer> ruleAnswersFor(Tape tape) => [
    for (final answer in _rules.answersFor(
      tape.namedValues,
      formatter: tape.formatter,
    ))
      if (!tape.chips.any(
        (chip) => chip is ResultChip && _lands(chip, answer.key),
      ))
        _answer(answer, tape.formatter),
  ];

  // An area a trade key named is the answer it named, landed.
  static bool _lands(ResultChip chip, String key) =>
      chip.key == key || chip.namedFrom == key;

  static StripOffer _answer(Answer answer, QuantityFormatter formatter) =>
      StripOffer(
        key: answer.key,
        value: formatter.asOffered(answer.value),
        kind: StripOfferKind.answer,
      );

  static StripSilence? _silenceOf(Tape tape) {
    if (tape.openBracket != null) return StripSilence.openBracket;
    final fails = switch (tape.runningTotal) {
      ChainFailed() => true,
      ChainValue(isCalculation: true) => false,
      ChainValue() || ChainEmpty() => _chainHoldsAnError(tape),
    };
    return fails ? StripSilence.chainFailed : null;
  }

  static bool _chainHoldsAnError(Tape tape) {
    for (final chip in tape.chips.reversed) {
      switch (chip) {
        case ErrorChip():
          return true;
        case ResultChip():
          return false;
        case ValueChip(:final operator) || BracketChip(:final operator):
          if (operator == null) return false;
      }
    }
    return false;
  }

  // An accepted count hides the offer of the size it was made at, or, for
  // a count that names no size, one offer of its value and no more, so two
  // stored sizes that count the same do not leave together.
  static List<StripOffer> _notYetAccepted(
    List<TradeCount> counts,
    List<ResultChip> accepted,
  ) {
    final landed = [
      for (final chip in accepted) (chip.key, chip.size ?? chip.value),
    ];
    return [
      for (final count in counts)
        if (!landed.remove((count.trade.resultKey, count.size)) &&
            !landed.remove((count.trade.resultKey, count.value)))
          StripOffer(
            key: count.trade.offerKey,
            value: count.value,
            kind: StripOfferKind.materialCount,
            count: count,
          ),
    ];
  }

  @override
  List<Object?> get props => [_rules, _trades];
}
