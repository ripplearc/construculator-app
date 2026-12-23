// coverage:ignore-file
import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// The markup rates kept on the signed-in user's account, and the record on
/// the phone of a visit to Preview that has changed a rate.
///
/// A rate is kept only if it is still applied when the user leaves Preview.
/// So a change records the rates from before it with [holdVisit], and leaving
/// compares them with the rates then applied in [keepVisit]. The record is on
/// the phone, so it outlives the app being killed.
abstract class KeptMarkupRatesRepository {
  /// The rates the account keeps, as the phone has them, with any it has not
  /// managed to send yet, or a [Failure] when the phone cannot be read. Needs
  /// no signal.
  Future<Either<Failure, KeptMarkupRates>> getKeptRates();

  /// Sends the rates the account could not take before, or does nothing when
  /// there are none. A [Failure] leaves them on the phone.
  Future<Either<Failure, void>> sendUnsentRates();

  /// Records [applied] as the rates of [estimationId] from before this visit.
  /// A record already there is left as it is.
  Future<Either<Failure, void>> holdVisit(
    String estimationId,
    KeptMarkupRates applied,
  );

  /// Ends the visit to [estimationId] with [applied] on screen.
  ///
  /// When a visit is recorded and [applied] differs from it, [applied] is
  /// kept as [KeptMarkupRates.keeping] does. Rates the account cannot take
  /// stay on the phone, to be sent by a later call, and a [Failure] is
  /// returned.
  Future<Either<Failure, void>> keepVisit(
    String estimationId,
    KeptMarkupRates applied,
  );
}
