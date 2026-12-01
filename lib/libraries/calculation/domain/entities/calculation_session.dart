import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:equatable/equatable.dart';

/// A banked tape: what the history stage and the Calculations tab list
/// (UX Design Doc Section 1.7, term 2.19; Full Design Doc, "Domain
/// model").
///
/// A session belongs to the phone it was banked on. It has no project and
/// no privacy flag, is never uploaded and is not shared, so the only user
/// it names is [creatorUserId], the account that was signed in when the
/// tape was banked. The tape itself — every chip, operator and bracket as
/// typed — is its own row (`calculator_tapes`, the `computation` JSON);
/// the session row keeps what a history card shows without re-running the
/// formatter: [title], the last result's [resultText] and its [result].
/// A read brings the tape's own [typedTape] along with the row.
class CalculationSession extends Equatable {
  /// The row id.
  final String id;

  /// The account signed in when the tape was banked.
  final String creatorUserId;

  /// The name the user gave the session, at the bank or by a rename, or
  /// `null` when none was given.
  final String? title;

  /// The last result as it read when the tape was banked ("410.67ft²"),
  /// or `null` for a tape banked without one ("Not finished").
  final String? resultText;

  /// The last result's value, or `null` for a tape banked without one.
  final Quantity? result;

  /// When the session row was written.
  final DateTime createdAt;

  /// When the session row last changed: the bank, or a rename.
  final DateTime updatedAt;

  /// When the tape was last banked into this session; what history sorts
  /// by, newest first.
  final DateTime lastCalculationAt;

  /// The tape as typed, its chips as the tape spelled them when it was
  /// banked, joined by spaces ("12 × 5 +"); empty when no tape was read.
  final String typedTape;

  const CalculationSession({
    required this.id,
    required this.creatorUserId,
    required this.createdAt,
    required this.updatedAt,
    required this.lastCalculationAt,
    this.title,
    this.resultText,
    this.result,
    this.typedTape = '',
  });

  /// A copy with the given fields replaced; [title], [resultText] and
  /// [result] take a function so that `null` can be set.
  CalculationSession copyWith({
    String? id,
    String? creatorUserId,
    String? Function()? title,
    String? Function()? resultText,
    Quantity? Function()? result,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastCalculationAt,
    String? typedTape,
  }) => CalculationSession(
    id: id ?? this.id,
    creatorUserId: creatorUserId ?? this.creatorUserId,
    title: title != null ? title() : this.title,
    resultText: resultText != null ? resultText() : this.resultText,
    result: result != null ? result() : this.result,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastCalculationAt: lastCalculationAt ?? this.lastCalculationAt,
    typedTape: typedTape ?? this.typedTape,
  );

  @override
  List<Object?> get props => [
    id,
    creatorUserId,
    title,
    resultText,
    result,
    createdAt,
    updatedAt,
    lastCalculationAt,
    typedTape,
  ];
}
