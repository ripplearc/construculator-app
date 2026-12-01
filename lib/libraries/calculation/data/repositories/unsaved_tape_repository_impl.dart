import 'dart:async';

import 'package:construculator/libraries/calculation/domain/repositories/unsaved_tape_repository.dart';
import 'package:construculator/libraries/calculator_engine/tape.dart';

/// The [UnsavedTapeRepository] in memory, so ending the app forgets it.
class UnsavedTapeRepositoryImpl implements UnsavedTapeRepository {
  final _arrivals = StreamController<void>.broadcast();
  Tape? _tape;

  /// Creates the repository with nothing kept.
  UnsavedTapeRepositoryImpl();

  @override
  void keep(Tape tape) {
    // a save that answers after its user signed out has nobody to tell
    if (_arrivals.isClosed) return;
    _tape = tape;
    _arrivals.add(null);
  }

  @override
  Tape? take() {
    final kept = _tape;
    _tape = null;
    return kept;
  }

  @override
  Stream<void> get arrivals => _arrivals.stream;

  @override
  void dispose() => unawaited(_arrivals.close());
}
