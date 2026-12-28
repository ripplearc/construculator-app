import 'dart:async';

import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// A [CompanyLetterheadRepository] held in memory.
class FakeCompanyLetterheadRepository implements CompanyLetterheadRepository {
  final StreamController<Either<Failure, String?>> _changes =
      StreamController.broadcast();
  Either<Failure, String?> _current = const Right(null);

  /// The names passed to [saveName], in call order.
  final List<String> savedNames = [];

  /// When set, [saveName] fails with it and keeps the old name.
  Failure? saveFailure;

  /// When set, [saveName] waits for it before it answers.
  Completer<void>? saveHold;

  /// Sends [result] to the watchers, as a sync or a failed read would.
  void emit(Either<Failure, String?> result) {
    _current = result;
    _changes.add(result);
  }

  @override
  Stream<Either<Failure, String?>> watchName() => Stream.multi((listener) {
    listener.add(_current);
    final subscription = _changes.stream.listen(listener.add);
    listener.onCancel = subscription.cancel;
  });

  @override
  Future<Either<Failure, String?>> getName() async => _current;

  @override
  Future<Either<Failure, void>> saveName(String name) async {
    savedNames.add(name);
    await saveHold?.future;
    final failure = saveFailure;
    if (failure != null) return Left(failure);
    emit(Right(name.trim()));
    return const Right(null);
  }

  /// Closes the change stream.
  void dispose() {
    _changes.close();
  }
}
