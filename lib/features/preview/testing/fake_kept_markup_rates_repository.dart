import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/repositories/kept_markup_rates_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// An in-memory [KeptMarkupRatesRepository] for tests.
class FakeKeptMarkupRatesRepository implements KeptMarkupRatesRepository {
  /// The rates the account keeps.
  KeptMarkupRates rates = KeptMarkupRates.none;

  /// The rates of each estimate from before its visit, while it is recorded.
  final Map<String, KeptMarkupRates> visits = {};

  /// How many times [sendUnsentRates] was called.
  int sendCallCount = 0;

  /// When set, every method answers with it.
  Failure? failure;

  @override
  Future<Either<Failure, KeptMarkupRates>> getKeptRates() async {
    final error = failure;
    return error != null ? Left(error) : Right(rates);
  }

  @override
  Future<Either<Failure, void>> sendUnsentRates() async {
    sendCallCount++;
    final error = failure;
    return error != null ? Left(error) : const Right(null);
  }

  @override
  Future<Either<Failure, void>> holdVisit(
    String estimationId,
    KeptMarkupRates applied,
  ) async {
    final error = failure;
    if (error != null) return Left(error);
    visits.putIfAbsent(estimationId, () => applied);
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> keepVisit(
    String estimationId,
    KeptMarkupRates applied,
  ) async {
    final error = failure;
    if (error != null) return Left(error);
    final before = visits.remove(estimationId);
    if (before != null && before != applied) rates = rates.keeping(applied);
    return const Right(null);
  }
}
