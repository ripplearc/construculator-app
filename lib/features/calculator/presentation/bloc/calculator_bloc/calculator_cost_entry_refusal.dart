// coverage:ignore-file

part of 'calculator_bloc.dart';

/// Why the editor of the Rate or the Waste pill stays open on Update.
enum CalculatorCostEntryRefusal {
  /// The field is empty, or holds more than a plain number of zero or more:
  /// 10%, 15+2.
  notANumber,

  /// The number is above what the editor takes, or has more digits than the
  /// calculator takes.
  tooLarge,
}
