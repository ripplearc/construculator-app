import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rxdart/rxdart.dart';

part 'cost_items_event.dart';
part 'cost_items_state.dart';

/// Loads the cost lines of one estimate and adds up a subtotal for each of
/// Materials, Labor and Equipment, so the screen never adds up lines.
///
/// A subtotal is the sum of each line's `itemTotalCost`, added in whole cents.
///
/// It also reads the unfinished line, the cost form the phone closed the app
/// on, and keeps it only when it belongs to this estimate. The phone keeps at
/// most one, for any estimate.
///
/// A refresh does not emit loading, so the lines stay on screen until the
/// reload finishes. A reload that fails replaces them with
/// [CostItemsFailure].
///
/// It also watches which loaded lines the server has not received yet, and
/// updates [CostItemsLoaded.notSyncedIds] and [CostItemsLoaded.isSyncOverdue]
/// as soon as that changes, with no reload. A line is overdue once it has
/// waited [syncOverdueAfter] while the phone has signal: the time counts from
/// when the line was created, or from when the phone last came online if that
/// was later ([NetworkStatusService.onlineSince]). Losing the signal stops
/// the count, and the next return starts it again, as does an app restart.
/// Nothing is counted while the network status is unknown, because the phone
/// may have no signal. A timer checks again when that time comes.
class CostItemsBloc extends Bloc<CostItemsEvent, CostItemsState> {
  final CostItemRepository _repository;
  final UnfinishedCostLineRepository _unfinishedLineRepository;
  final NetworkStatusService _networkStatus;
  final Clock _clock;
  String? _estimateId;
  int _failedLoads = 0;
  Set<String> _notSyncedOnPhone = const {};
  StreamSubscription<void>? _notSyncedSubscription;
  StreamSubscription<NetworkStatus>? _networkSubscription;
  Timer? _overdueTimer;

  /// How long a line may wait for the server while the phone has signal
  /// before the screen asks the user to check that they are signed in.
  static const syncOverdueAfter = Duration(hours: 24);

  /// Creates the bloc. The network status and the clock decide when the lines
  /// that wait for the server are overdue.
  CostItemsBloc({
    required this._repository,
    required this._unfinishedLineRepository,
    required this._networkStatus,
    required this._clock,
  }) : super(const CostItemsInitial()) {
    on<CostItemsLinesEvent>(
      _onLinesEvent,
      transformer: (events, mapper) => events.switchMap(mapper),
    );
    // Its own handler, so reading the line never cancels a load of the lines.
    on<CostItemsUnfinishedLineRefreshed>(_onUnfinishedLineRefreshed);
    on<_CostItemsSyncChanged>(_onSyncChanged);
  }

  Future<void> _onLinesEvent(
    CostItemsLinesEvent event,
    Emitter<CostItemsState> emit,
  ) async {
    final String estimateId;
    switch (event) {
      case CostItemsRequested():
        estimateId = event.estimateId;
        _estimateId = estimateId;
        _failedLoads = 0;
        _watchSync(estimateId);
        emit(const CostItemsLoading());
      case CostItemsRefreshed():
        final loadedEstimateId = _estimateId;
        if (loadedEstimateId == null) return;
        estimateId = loadedEstimateId;
    }
    final itemsRead = _repository.getCostItemsForEstimate(estimateId);
    final unfinishedLine = await _unfinishedLineOf(estimateId);
    final result = await itemsRead;
    result.fold(
      (failure) => emit(CostItemsFailure(failure, failedLoads: ++_failedLoads)),
      (items) {
        _failedLoads = 0;
        final loaded = CostItemsLoaded(
          items: items,
          materialsSubtotal: _subtotalOf(items, CostItemType.material),
          laborSubtotal: _subtotalOf(items, CostItemType.labor),
          equipmentSubtotal: _subtotalOf(items, CostItemType.equipment),
          unfinishedLine: unfinishedLine,
        );
        final untilOverdue = _untilOverdue(loaded.items);
        emit(_withSyncState(loaded, untilOverdue));
        _restartOverdueTimer(untilOverdue);
      },
    );
  }

  Future<void> _onUnfinishedLineRefreshed(
    CostItemsUnfinishedLineRefreshed event,
    Emitter<CostItemsState> emit,
  ) async {
    final estimateId = _estimateId;
    if (estimateId == null) return;
    final unfinishedLine = await _unfinishedLineOf(estimateId);
    final loaded = state;
    if (loaded is CostItemsLoaded) {
      emit(loaded.withUnfinishedLine(unfinishedLine));
    }
  }

  Future<UnfinishedCostLine?> _unfinishedLineOf(String estimateId) async {
    final line = await _unfinishedLineRepository.read();
    return line?.estimateId == estimateId ? line : null;
  }

  void _onSyncChanged(
    _CostItemsSyncChanged event,
    Emitter<CostItemsState> emit,
  ) {
    final current = state;
    if (current is! CostItemsLoaded) return;
    final untilOverdue = _untilOverdue(current.items);
    emit(_withSyncState(current, untilOverdue));
    _restartOverdueTimer(untilOverdue);
  }

  void _watchSync(String estimateId) {
    _notSyncedOnPhone = const {};
    unawaited(_notSyncedSubscription?.cancel());
    _notSyncedSubscription = _repository
        .watchNotSyncedCostItemIds(estimateId)
        .listen((result) {
          // A failed read keeps the last set, so a line never looks synced
          // because the phone could not be read.
          final ids = result.getRightOrNull();
          if (ids == null) return;
          _notSyncedOnPhone = ids;
          add(const _CostItemsSyncChanged());
        });
    _networkSubscription ??= _networkStatus.changes.listen(
      (_) => add(const _CostItemsSyncChanged()),
    );
  }

  List<CostItem> _notSyncedLinesOf(List<CostItem> items) => [
    for (final item in items)
      if (_notSyncedOnPhone.contains(item.id)) item,
  ];

  Duration? _untilOverdue(List<CostItem> items) {
    final oldestCreatedAt = _notSyncedLinesOf(items)
        .map((item) => item.createdAt)
        .fold<DateTime?>(
          null,
          (oldest, time) =>
              oldest == null || time.isBefore(oldest) ? time : oldest,
        );
    final onlineSince = _networkStatus.onlineSince;
    if (oldestCreatedAt == null || onlineSince == null) return null;
    final waitingSince = oldestCreatedAt.isAfter(onlineSince)
        ? oldestCreatedAt
        : onlineSince;
    return waitingSince.add(syncOverdueAfter).difference(_clock.now());
  }

  CostItemsLoaded _withSyncState(
    CostItemsLoaded loaded,
    Duration? untilOverdue,
  ) {
    return CostItemsLoaded(
      items: loaded.items,
      materialsSubtotal: loaded.materialsSubtotal,
      laborSubtotal: loaded.laborSubtotal,
      equipmentSubtotal: loaded.equipmentSubtotal,
      unfinishedLine: loaded.unfinishedLine,
      notSyncedIds: {
        for (final item in _notSyncedLinesOf(loaded.items)) item.id,
      },
      isSyncOverdue: untilOverdue != null && untilOverdue <= Duration.zero,
    );
  }

  void _restartOverdueTimer(Duration? untilOverdue) {
    _overdueTimer?.cancel();
    if (untilOverdue == null || untilOverdue <= Duration.zero) return;
    _overdueTimer = Timer(
      untilOverdue,
      () => add(const _CostItemsSyncChanged()),
    );
  }

  double _subtotalOf(List<CostItem> items, CostItemType type) {
    final cents = items
        .where((item) => item.itemType == type)
        .fold<int>(0, (sum, item) => sum + (item.itemTotalCost * 100).round());
    return cents / 100;
  }

  @override
  Future<void> close() async {
    _overdueTimer?.cancel();
    await _notSyncedSubscription?.cancel();
    await _networkSubscription?.cancel();
    return super.close();
  }
}
