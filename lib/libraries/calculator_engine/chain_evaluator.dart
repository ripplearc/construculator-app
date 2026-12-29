import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/chain_arithmetic.dart';
import 'package:construculator/libraries/calculator_engine/models/chip.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/typed_decimals.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:construculator/libraries/calculator_engine/quantity_formatter.dart';
import 'package:construculator/libraries/calculator_engine/quantity_parser.dart';
import 'package:construculator/libraries/calculator_engine/tape.dart';
import 'package:construculator/libraries/calculator_engine/trig.dart';
import 'package:equatable/equatable.dart';

/// What a tape folds to.
sealed class ChainOutcome extends Equatable {
  const ChainOutcome();
}

/// The tape folds to one value.
final class ChainValue extends ChainOutcome {
  /// The running total.
  final Quantity value;

  /// How many operators were applied to reach it. Zero means the tape holds
  /// a value but no calculation, so there is no Calc to offer.
  final int steps;

  /// The decimals typed on the way to [value], the most of any one number:
  /// in the numbers of the chain, those inside its brackets, a result it
  /// goes on from and a percent (number display rules of 17 December 2026,
  /// part N3). A calculation first appears in the unit it has here; a value
  /// that stands alone keeps the home unit it had.
  final TypedDecimals typed;

  /// A chain worth [value] after [steps] operators.
  const ChainValue(
    this.value, {
    required this.steps,
    this.typed = TypedDecimals.none,
  });

  /// Whether an operator with values on both sides has been applied, which
  /// is when the strip offers "Calc" and the equals key reads it.
  bool get isCalculation => steps > 0;

  @override
  List<Object?> get props => [value, steps, typed];
}

/// A step of the tape cannot be computed.
final class ChainFailed extends ChainOutcome {
  /// Why.
  final CalculationError error;

  /// The running total the step started from, named in the toast; `null`
  /// when the chain's first value is itself above the limit (a trig answer
  /// such as Tangent 89.999999995°), so no step was joined, or when the
  /// answer as a whole is too small to keep.
  final Quantity? left;

  /// The operator that failed; `null` when the first value, or the answer
  /// as a whole, failed on its own.
  final Operator? operator;

  /// The value the step tried to join, named in the toast.
  final Quantity right;

  /// The chip [left] was read from, when the running total is that one
  /// value chip as typed; `null` when a step, a result or a bracket worked
  /// it out. The red Alert writes a typed value as the tape does and a
  /// worked-out one as an answer (decision tree row 598).
  final ValueChip? leftChip;

  /// The chip [right] was read from, the one the red Alert asks the user to
  /// change (row 598); `null` when [right] is worked out from more than
  /// one chip, as an Arctangent's ratio is, or is a result on the tape.
  final TapeChip? rightChip;

  /// The decimals typed on the way to [left], so that the words about the
  /// step write it as the strip did (part N3).
  final TypedDecimals leftTyped;

  const ChainFailed(
    this.error, {
    required this.left,
    required this.operator,
    required this.right,
    this.leftChip,
    this.rightChip,
    this.leftTyped = TypedDecimals.none,
  });

  /// A chain whose first value is already above the limit (Section 5.3,
  /// "any step of a chain on the way to it"): no step was joined, so there
  /// is no left-hand side and no operator.
  const ChainFailed.firstValueTooLarge(this.right)
    : error = CalculationError.outOfRange,
      left = null,
      operator = null,
      leftChip = null,
      rightChip = null,
      leftTyped = TypedDecimals.none;

  /// A chain whose answer is a length too small to keep (Section 5, "Too
  /// small"; [Length.isTooSmallToKeep]). Every step was joined, so there is
  /// no left-hand side and no operator to name.
  const ChainFailed.answerTooSmall(this.right)
    : error = CalculationError.tooSmall,
      left = null,
      operator = null,
      leftChip = null,
      rightChip = null,
      leftTyped = TypedDecimals.none;

  @override
  List<Object?> get props => [
    error,
    left,
    operator,
    right,
    leftChip,
    rightChip,
    leftTyped,
  ];
}

/// The tape holds nothing that can be folded: no chips, nothing after its
/// last error chip, or a value still being typed.
final class ChainEmpty extends ChainOutcome {
  const ChainEmpty();

  @override
  List<Object?> get props => const [];
}

/// The ratio an Arctangent chip builds across the ÷ and bare numbers typed
/// after it (UX Design Doc rule 4.11; Section 6, "Trig chips in a chain"):
/// [ATAN] 16 ÷ 12 asks the arctangent of 16 ÷ 12, and [ATAN] 32 ÷ 2 ÷ 12
/// the same. The one place the reach is walked: the chain evaluator reads
/// it to fold the chips, the tape to offer and name the answer.
///
/// ÷ and a bare number with no key join the ratio
/// ([ValueChip.dividesAnArctangentRatio]), and so does a closed bracket
/// right after ÷ that is worth a plain number, named by what it is worth:
/// [ATAN] 16 ÷ (3 + 1) is Arctangent(16 ÷ 4) 75.96° (rule 4.11). The
/// divisor ÷ 0 reopens after its error chip (Section 5, "Division by
/// zero"), so the walk steps over that one chip to the divisor typed again:
/// [ATAN] 16 ÷ 0 = then 12 = is Arctangent(16 ÷ 12) 53.13°. The walk stops
/// at anything else, a result, an open bracket, an operator or a named
/// chip included. The Arctangent chip's own operator is the chain's, not
/// the ratio's: 5 + [ATAN] 16 ÷ 12 is 5 plus the arctangent of 16 ÷ 12
/// (rule 4.6).
final class ArctangentReach {
  /// The Arctangent chip the ratio starts from.
  final ValueChip chip;

  /// The divisors, in tape order, at least one.
  final List<ArctangentDivisor> divisors;

  /// The place on the tape just past the last divisor.
  final int end;

  /// The number typed under the Arctangent chip, before any ÷: the digits
  /// the strip's Calc shows while the ratio is still the end of the tape.
  final double digits;

  const ArctangentReach._({
    required this.chip,
    required this.divisors,
    required this.end,
    required this.digits,
  });

  /// The reach from [chips] at [index], or `null` when the chip there is
  /// not an Arctangent chip with a number, or nothing divides it. A bracket
  /// divisor is worth what [evaluator] folds its inside to.
  static ArctangentReach? from(
    List<TapeChip> chips,
    int index, {
    ChainEvaluator evaluator = const ChainEvaluator(),
  }) {
    final chip = chips[index];
    if (chip is! ValueChip || chip.trigFunction != TrigFunction.arctangent) {
      return null;
    }
    final digits = chip.bareNumber;
    if (digits == null) return null;
    final divisors = <ArctangentDivisor>[];
    var end = index + 1;
    while (end < chips.length) {
      final next = _pastDivisionByZero(chips, end);
      final divisor = _divisorOf(chips[next], evaluator);
      if (divisor == null) break;
      divisors.add(divisor);
      end = next + 1;
    }
    if (divisors.isEmpty) return null;
    return ArctangentReach._(
      chip: chip,
      divisors: List.unmodifiable(divisors),
      end: end,
      digits: digits,
    );
  }

  static int _pastDivisionByZero(List<TapeChip> chips, int index) {
    if (chips[index] case ErrorChip(
      error: CalculationError.divisionByZero,
    ) when index + 1 < chips.length) {
      return index + 1;
    }
    return index;
  }

  static ArctangentDivisor? _divisorOf(
    TapeChip chip,
    ChainEvaluator evaluator,
  ) => switch (chip) {
    ValueChip(:final bareNumber?, :final entry)
        when chip.dividesAnArctangentRatio =>
      (number: bareNumber, text: entry.text),
    BracketChip(operator: Operator.divide, isOpen: false, :final inner) =>
      switch (evaluator.fold(inner)) {
        ChainValue(value: final Scalar divisor) => (
          number: divisor.value,
          text: const QuantityFormatter().format(
            divisor,
            groupThousands: false,
          ),
        ),
        ChainValue() || ChainFailed() || ChainEmpty() => null,
      },
    ValueChip() || BracketChip() || ResultChip() || ErrorChip() => null,
  };

  /// The ratio the divisors build, or `null` when one of them is 0.
  double? get ratio {
    var ratio = digits;
    for (final divisor in divisors) {
      if (divisor.number == 0) return null;
      ratio /= divisor.number;
    }
    return ratio;
  }

  /// The arctangent of the ratio, or `null` where there is no ratio.
  Quantity? get angle => switch (ratio) {
    final ratio? => TrigFunction.arctangent.of(ratio),
    null => null,
  };

  /// The ratio as the tape writes it, "16 ÷ 12", without the Arctangent
  /// chip's own operator; a bracket divisor is written as its value.
  String get spelling => [
    chip.entry.text,
    for (final divisor in divisors) '${Operator.divide.symbol} ${divisor.text}',
  ].join(' ');
}

/// One divisor of an [ArctangentReach]: the number it is worth and the text
/// the answer names it by, the digits typed or the value a bracket folds to.
typedef ArctangentDivisor = ({double number, String text});

/// Folds the tape left to right with no precedence (UX Design Doc rule
/// 4.6, Section 7): 2 + 3 × 4 = 20, the way the handheld calculators work
/// and the only order the tape can be read in. The port of the prototype's
/// `operandBefore`.
///
/// A chip with no operator starts a chain; a result chip is already the
/// fold of everything before it, so the chain restarts there unless it
/// carries the operator that leads into it; a value that cannot be read yet
/// leaves nothing to fold. A step that fails ends its own chain: the
/// failure is what the tape folds to until a chip with no operator starts
/// a new chain, so 5lbs + 12ft then Width 5ft × 3 still lands Calc 15ft 0in.
/// An error chip ends its chain the same way, wherever it sits: once the
/// failed step has landed on the tape the strip goes silent (rule 4.12), a
/// second = has nothing to land, and 4 + 3 after the chip folds again. The
/// one exception is the divisor ÷ 0 reopens after its error chip (Section
/// 5, "Division by zero"): a chip that carries an operator straight after
/// an error chip continues the chain from the total before the error, so
/// 5 ÷ 0 = then 2 = is Calc 2.5.
///
/// A closed bracket is worth what its inside folds to, at full precision
/// and with its dimension (Section 7, "Brackets with units"), and the
/// steps worked inside it count, so (2 + 3) on its own is a calculation
/// and = lands Calc 5. An open bracket is worth nothing yet, which is why
/// no Calc is offered while it is open.
///
/// An error chip ends its chain (Section 5). A chip that carries an operator
/// straight after one, left there by an edit that broke the chain (rule
/// 4.8), starts nothing: it folds to nothing until a chip with no operator
/// starts a chain, so no number is computed from part of a broken chain.
///
/// A percent is worth that percent of the running total after + or −, and
/// the number ÷ 100 after × or ÷ ([ValueChip.isPercent]; Section 7,
/// "Percent"): 1,000 + 500 + 10 % is 1,650 and 2 + 3 × 10 % is 0.5.
///
/// A trig chip is worth its answer, except an Arctangent whose number is
/// followed by ÷ and bare numbers with no key: the ÷ builds the ratio for
/// ATAN ([ArctangentReach]; Section 6, "Trig chips in a chain"). While that
/// ratio is the end of a tape the Arctangent starts, the chip is worth its
/// digits, so [ATAN] 16 ÷ 12 folds to Calc 1.33, the ratio whose angle the
/// tape offers beside it; once any other chip follows, or the Arctangent
/// continues a chain (5 + [ATAN] 16 ÷ 12 is 58.13°, rule 4.6), the ratio is
/// sealed into its angle, because an operator never demotes a trig chip
/// into its digits: [ATAN] 16 ÷ 12 × 2 is 106.26°.
///
/// A result is worth its value in the unit it was first made in when that
/// was feet and it is now written in yards: a chain that continues from a
/// volume the 27ft³ rule wrote in yd³ works in feet again, so the Calc it
/// lands follows the rule anew. 50 Feet Feet × 9 Feet = ÷ 4500 = is Calc
/// 0.1ft³, never 0yd³ (UX Design Doc rule 4.15: a real result smaller than
/// the rounding never shows as zero), and ÷ 20 = is Calc 22.5ft³.
class ChainEvaluator extends Equatable {
  /// Reads each chip's value.
  final QuantityParser parser;

  /// Combines two values under an operator.
  final ChainArithmetic arithmetic;

  /// Says when an answer shows a number too large to show (Section 5, "Too
  /// large"): that step fails with [CalculationError.outOfRange], so the
  /// strip goes silent and = lands the error chip, which ⌫ removes to
  /// reopen the number before it. The first value of a chain is asked too
  /// ("any step of a chain on the way to it"): a Tangent answer above the
  /// limit never becomes a running total.
  final QuantityFormatter formatter;

  const ChainEvaluator({
    this.parser = const QuantityParser(),
    this.arithmetic = const ChainArithmetic(),
    this.formatter = const QuantityFormatter(),
  });

  /// The running total of [chips], as far as it can be computed.
  ChainOutcome fold(List<TapeChip> chips) {
    final running = _folded(chips);
    if (running == null) return const ChainEmpty();
    if (running.failure case final failure?) return failure;
    if (running.total case final total?) {
      return ChainValue(total, steps: running.steps, typed: running.decimals);
    }
    return const ChainEmpty();
  }

  /// What [chips] answer: their [fold], unless it is a calculated length too
  /// small to keep, which fails with [CalculationError.tooSmall] (Section 5,
  /// "Too small"). Only the answer is refused, never a step on the way to
  /// it: 1mm × SIN 1 ÷ 100 is Too small to land, and × 100 after it reads
  /// 0.017mm.
  ChainOutcome answerOf(List<TapeChip> chips) => switch (fold(chips)) {
    ChainValue(value: final Length length, isCalculation: true)
        when length.isTooSmallToKeep =>
      ChainFailed.answerTooSmall(length),
    final outcome => outcome,
  };

  _RunningChain? _folded(List<TapeChip> chips) {
    var running = _nothing;
    var brokenOff = false;
    var index = 0;
    while (index < chips.length) {
      final chip = chips[index];
      var next = index + 1;
      if (brokenOff && _leadsOn(chip)) {
        index = next;
        continue;
      }
      brokenOff = false;
      if (_lostItsLeftValue(chip)) {
        running = _nothing;
        brokenOff = true;
        index = next;
        continue;
      }
      switch (chip) {
        case ErrorChip():
          if (!_continuesAfter(chips, index)) {
            running = _nothing;
            brokenOff = true;
          }
        case ResultChip(:final key, :final value, :final operator):
          running = _joined(
            running,
            operator,
            _asFirstMade(value),
            decimals: chip.typed,
            noise: operator != null
                ? 1
                : key == Tape.calcKey
                ? _noiseOfCalc(value, running)
                : _noiseOfAnswer(
                    chip,
                    index == 0 ? null : chips[index - 1],
                    running,
                  ),
          );
        case ValueChip(:final operator, :final isPercent) ||
            BracketChip(:final operator, :final isPercent):
          final reach = ArctangentReach.from(chips, index, evaluator: this);
          final _Reading? reading;
          if (reach != null && reach.end == chips.length && operator == null) {
            reading = (
              value: Scalar(reach.digits),
              steps: 0,
              noise: _doubleMathNoise,
            );
          } else if (reach case ArctangentReach(:final angle?, :final end)) {
            reading = (
              value: angle,
              steps: reach.divisors.length,
              noise: _doubleMathNoise,
            );
            next = end;
          } else {
            reading = _readingOf(chip);
          }
          if (reading == null) return null;
          final decimals = chips
              .sublist(index, next)
              .map(_typedOf)
              .reduce(_mostDecimals);
          final worth = isPercent
              ? _percentOf(running, operator, reading.value, reading.noise)
              : ArithmeticValue(reading.value, noise: reading.noise);
          final source = reach == null ? chip : null;
          running = switch (worth) {
            ArithmeticValue(:final value, :final noise) => _joined(
              running,
              operator,
              value,
              stepsInside: reading.steps,
              source: source,
              decimals: decimals,
              noise: noise,
            ),
            ArithmeticFailed(:final error) => _failedAt(
              running,
              operator,
              reading.value,
              error,
              source: source,
            ),
          };
      }
      index = next;
    }
    return running;
  }

  static const _RunningChain _nothing = (
    total: null,
    steps: 0,
    failure: null,
    typed: null,
    decimals: TypedDecimals.none,
    noise: 1,
  );

  TypedDecimals _typedOf(TapeChip chip) => switch (chip) {
    BracketChip(:final inner) => _folded(inner)?.decimals ?? TypedDecimals.none,
    ValueChip() || ResultChip() || ErrorChip() => chip.typed,
  };

  static TypedDecimals _mostDecimals(TypedDecimals one, TypedDecimals other) =>
      other.count > one.count ? other : one;

  static Quantity _asFirstMade(Quantity value) => switch (value) {
    Volume(unit: Unit.yard, firstMadeIn: Unit.foot) => value.spelledIn(
      Unit.foot,
    ),
    _ => value,
  };

  ArithmeticOutcome _percentOf(
    _RunningChain running,
    Operator? operator,
    Quantity percent,
    double percentNoise,
  ) {
    if (percent is! Scalar) {
      return const ArithmeticFailed(CalculationError.dimensionError);
    }
    final worth = arithmetic.combine(
      percent,
      Operator.divide,
      _hundred,
      leftNoise: percentNoise,
    );
    final total = running.total;
    if (total == null || running.failure != null) return worth;
    if (worth is! ArithmeticValue) return worth;
    return switch (operator) {
      Operator.add || Operator.subtract => arithmetic.combine(
        total,
        Operator.multiply,
        worth.value,
        leftNoise: running.noise,
        rightNoise: worth.noise,
      ),
      Operator.multiply || Operator.divide || null => worth,
    };
  }

  static const Scalar _hundred = Scalar(
    100,
    exact: Rational(QuantityFormatter.percent),
  );

  _RunningChain _failedAt(
    _RunningChain running,
    Operator? operator,
    Quantity value,
    CalculationError error, {
    required TapeChip? source,
  }) {
    final total = running.total;
    if (total == null || operator == null || running.failure != null) {
      return running;
    }
    return (
      total: total,
      steps: running.steps,
      failure: ChainFailed(
        error,
        left: total,
        operator: operator,
        right: value,
        leftChip: running.typed,
        rightChip: source,
        leftTyped: running.decimals,
      ),
      typed: running.typed,
      decimals: running.decimals,
      noise: running.noise,
    );
  }

  static bool _lostItsLeftValue(TapeChip chip) => switch (chip) {
    ValueChip(followsARemovedResult: true) ||
    BracketChip(followsARemovedResult: true) => true,
    _ => false,
  };

  static bool _leadsOn(TapeChip chip) => switch (chip) {
    ValueChip(:final operator) ||
    BracketChip(:final operator) ||
    ResultChip(:final operator) => operator != null,
    ErrorChip() => false,
  };

  bool _continuesAfter(List<TapeChip> chips, int index) =>
      chips[index] is ErrorChip &&
      (chips[index] as ErrorChip).isAnOpenDivisionByZero &&
      index + 1 < chips.length &&
      switch (chips[index + 1]) {
        ValueChip(:final operator) ||
        BracketChip(:final operator) => operator == Operator.divide,
        ResultChip() || ErrorChip() => false,
      };

  _RunningChain _joined(
    _RunningChain running,
    Operator? operator,
    Quantity value, {
    required double noise,
    required TypedDecimals decimals,
    int stepsInside = 0,
    TapeChip? source,
  }) {
    if (operator != null && running.failure != null) return running;
    final total = running.total;
    if (total == null || operator == null) {
      if (_isTooLarge(value, decimals)) {
        return (
          total: null,
          steps: stepsInside,
          failure: ChainFailed.firstValueTooLarge(value),
          typed: null,
          decimals: decimals,
          noise: 1,
        );
      }
      return (
        total: value,
        steps: stepsInside,
        failure: null,
        typed: source is ValueChip ? source : null,
        decimals: decimals,
        noise: noise,
      );
    }
    final mostDecimals = _mostDecimals(running.decimals, decimals).count;
    final step = switch (arithmetic.combine(
      total,
      operator,
      value,
      leftNoise: running.noise,
      rightNoise: noise,
      isWrittenInFull: formatter.isWrittenInFull,
    )) {
      ArithmeticValue(value: final next)
          when _isTooLarge(
            next,
            TypedDecimals(mostDecimals, unit: next.unit),
          ) =>
        const ArithmeticFailed(CalculationError.outOfRange),
      final ArithmeticOutcome outcome => outcome,
    };
    return switch (step) {
      ArithmeticValue(value: final next, noise: final nextNoise) => (
        total: next,
        steps: running.steps + 1 + stepsInside,
        failure: null,
        typed: null,
        decimals: TypedDecimals(mostDecimals, unit: next.unit),
        noise: nextNoise,
      ),
      ArithmeticFailed(:final error) => (
        total: total,
        steps: running.steps,
        failure: ChainFailed(
          error,
          left: total,
          operator: operator,
          right: value,
          leftChip: running.typed,
          rightChip: source,
          leftTyped: running.decimals,
        ),
        typed: running.typed,
        decimals: running.decimals,
        noise: running.noise,
      ),
    };
  }

  bool _isTooLarge(Quantity value, TypedDecimals decimals) {
    final landed = formatter.asLanded(value);
    return formatter.isTooLarge(
      landed,
      typed: decimals.withUnitChanged(value.unit, landed.unit),
    );
  }

  static double _noiseOfCalc(Quantity value, _RunningChain running) =>
      running.total == null && !ChainArithmetic.isExact(value)
      ? _doubleMathNoise
      : running.noise;

  double _noiseOfAnswer(
    ResultChip answer,
    TapeChip? before,
    _RunningChain running,
  ) {
    final function = TrigFunction.named(answer.key);
    if (function == null) return 1;
    if (before is ValueChip && before.trigFunction == function) {
      return running.noise;
    }
    return _trigNoise(function, running.total, operandNoise: running.noise);
  }

  static double _trigNoise(
    TrigFunction function,
    Quantity? operand, {
    double operandNoise = 1,
  }) {
    final number = switch (operand) {
      Angle(:final degrees) => degrees,
      Scalar(:final value) => value,
      _ => null,
    };
    if (number == null) return _doubleMathNoise;
    return math.max(
      _doubleMathNoise,
      1 + function.errorGrowthAt(number) * (operandNoise - 1 + _angleNoise),
    );
  }

  static const double _doubleMathNoise = 5000;

  static const double _angleNoise = 0.5;

  _Reading? _readingOf(TapeChip chip) => switch (chip) {
    ValueChip(:final trigFunction, :final trigOperand) => switch (chip.value(
      parser,
    )) {
      final value? => (
        value: value,
        steps: 0,
        noise: trigFunction == null ? 1 : _trigNoise(trigFunction, trigOperand),
      ),
      null => null,
    },
    BracketChip(isOpen: false, :final inner) => switch (_folded(inner)) {
      (
        total: final value?,
        :final steps,
        failure: null,
        typed: _,
        decimals: _,
        :final noise,
      ) =>
        (value: value, steps: steps, noise: noise),
      _ => null,
    },
    BracketChip() || ResultChip() || ErrorChip() => null,
  };

  @override
  List<Object?> get props => [parser, arithmetic, formatter];
}

typedef _Reading = ({Quantity value, int steps, double noise});

typedef _RunningChain = ({
  Quantity? total,
  int steps,
  ChainFailed? failure,
  ValueChip? typed,
  TypedDecimals decimals,
  double noise,
});
