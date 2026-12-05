import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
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
class CostItemsBloc extends Bloc<CostItemsEvent, CostItemsState> {
  final CostItemRepository _repository;
  final UnfinishedCostLineRepository _unfinishedLineRepository;
  String? _estimateId;
  int _failedLoads = 0;

  CostItemsBloc({
    required this._repository,
    required this._unfinishedLineRepository,
  }) : super(const CostItemsInitial()) {
    on<CostItemsLinesEvent>(
      _onLinesEvent,
      transformer: (events, mapper) => events.switchMap(mapper),
    );
    // Its own handler, so reading the line never cancels a load of the lines.
    on<CostItemsUnfinishedLineRefreshed>(_onUnfinishedLineRefreshed);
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
        emit(
          CostItemsLoaded(
            items: items,
            materialsSubtotal: _subtotalOf(items, CostItemType.material),
            laborSubtotal: _subtotalOf(items, CostItemType.labor),
            equipmentSubtotal: _subtotalOf(items, CostItemType.equipment),
            unfinishedLine: unfinishedLine,
          ),
        );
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

  double _subtotalOf(List<CostItem> items, CostItemType type) {
    final cents = items
        .where((item) => item.itemType == type)
        .fold<int>(0, (sum, item) => sum + (item.itemTotalCost * 100).round());
    return cents / 100;
  }
}
