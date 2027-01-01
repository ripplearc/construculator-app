import 'dart:async';

import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';

/// A history whose watch answers with an error until [recover] is called,
/// and lists the sessions it holds from then on.
class UnreadableHistory extends FakeCalculationSessionRepository {
  final _recovered = Completer<void>();

  /// Lets every watch list the sessions.
  void recover() => _recovered.complete();

  @override
  Stream<List<CalculationSession>> watchSessions() =>
      Stream<List<CalculationSession>>.multi((controller) {
        StreamSubscription<List<CalculationSession>>? sessions;
        var isCancelled = false;
        controller
          ..addError(StateError('the history cannot be read'))
          ..onCancel = () {
            isCancelled = true;
            return sessions?.cancel();
          };
        _recovered.future.then((_) {
          if (isCancelled) return;
          sessions = super.watchSessions().listen(controller.add);
        });
      });
}
