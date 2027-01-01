import 'dart:async';

import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';

/// Tells whether the server has a cost line just added, waiting for it for at
/// most [serverWait].
///
/// The toast after `Add to estimate` uses it to pick its wording. It runs
/// after the form has closed and the line is saved.
///
/// Returns `true` as soon as the line is not waiting to upload, which is at
/// once for a line the server already has. Returns `false` as soon as a
/// reading finds the line waiting while the phone is offline, and after
/// [serverWait] when the line is still waiting. An unknown network status is
/// not offline, and a failed read of the waiting lines is not an answer, so
/// both keep waiting.
///
/// The repository cannot tell a line the server took from one it refused for
/// good, so a refused line also returns `true`.
class WaitForCostLineOnServerUseCase {
  // TODO: [CA-1291] tell a refused line from one the server took, so the toast never says Added to it.
  // https://ripplearc.youtrack.cloud/issue/CA-1291
  final CostItemRepository _repository;
  final NetworkStatusService _networkStatus;

  /// The longest wait for the server before the answer is `false`.
  final Duration serverWait;

  /// The wait the storyboard sets for the toast on a weak signal.
  static const defaultServerWait = Duration(seconds: 2);

  WaitForCostLineOnServerUseCase({
    required this._repository,
    required this._networkStatus,
    this.serverWait = defaultServerWait,
  });

  /// Whether the server has the line [lineId] of [estimateId] within
  /// [serverWait].
  Future<bool> call({required String estimateId, required String lineId}) {
    final answer = Completer<bool>();
    final deadline = Timer(serverWait, () {
      if (!answer.isCompleted) answer.complete(false);
    });
    final readings = _repository.watchNotSyncedCostItemIds(estimateId).listen((
      reading,
    ) {
      final waitingIds = reading.getRightOrNull();
      if (answer.isCompleted || waitingIds == null) return;
      if (!waitingIds.contains(lineId)) {
        answer.complete(true);
      } else if (_networkStatus.current == NetworkStatus.offline) {
        answer.complete(false);
      }
    });
    return answer.future.whenComplete(() {
      deadline.cancel();
      unawaited(readings.cancel());
    });
  }
}
