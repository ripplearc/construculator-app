part of 'cost_items_bloc.dart';

/// Base class for [CostItemsBloc] states.
sealed class CostItemsState extends Equatable {
  const CostItemsState();
}

/// Before the first load.
class CostItemsInitial extends CostItemsState {
  const CostItemsInitial();

  @override
  List<Object?> get props => [];
}

/// While the first load of an estimate runs.
class CostItemsLoading extends CostItemsState {
  const CostItemsLoading();

  @override
  List<Object?> get props => [];
}

/// The cost lines loaded.
class CostItemsLoaded extends CostItemsState {
  const CostItemsLoaded({
    required this.items,
    required this.materialsSubtotal,
    required this.laborSubtotal,
    required this.equipmentSubtotal,
    this.unfinishedLine,
    this.notSyncedIds = const {},
    this.isSyncOverdue = false,
  });

  /// Every cost line of the estimate, in the order
  /// [CostItemRepository.getCostItemsForEstimate] gives them.
  final List<CostItem> items;

  /// The sum of the Materials lines, in dollars.
  final double materialsSubtotal;

  /// The sum of the Labor lines, in dollars.
  final double laborSubtotal;

  /// The sum of the Equipment lines, in dollars.
  final double equipmentSubtotal;

  /// The line the phone closed the app on before it was added or saved, or
  /// null when this estimate has none. It is in no subtotal.
  final UnfinishedCostLine? unfinishedLine;

  /// Whether the estimate has nothing to show: no saved line and no
  /// [unfinishedLine]. Only then does the list offer its first-cost button and
  /// the bottom bar leave out `+ Add cost`.
  bool get holdsNoCost => items.isEmpty && unfinishedLine == null;

  /// The [unfinishedLine] when it was typed in the [type] form, else null.
  UnfinishedCostLine? unfinishedLineIn(CostItemType type) =>
      unfinishedLine?.category == type ? unfinishedLine : null;

  /// Whether the [type] section holds neither a saved line nor the
  /// [unfinishedLine].
  bool holdsNoLineIn(CostItemType type) =>
      _linesOf(type).isEmpty && unfinishedLineIn(type) == null;

  /// The ids of the lines in [items] that the server has not received yet.
  final Set<String> notSyncedIds;

  /// Whether a line in [notSyncedIds] has waited
  /// [CostItemsBloc.syncOverdueAfter] while the phone has signal, counted from
  /// when it was created or from when the phone last came online, whichever is
  /// later. Always false while the phone is offline.
  final bool isSyncOverdue;

  /// How many lines in [items] the server has not received yet.
  int get notSyncedCount => notSyncedIds.length;

  /// Whether the estimate has a line to preview.
  bool get canPreview => items.isNotEmpty;

  /// The Materials lines, in the order of [items].
  List<CostItem> get materialLines => _linesOf(CostItemType.material);

  /// The Labor lines, in the order of [items].
  List<CostItem> get laborLines => _linesOf(CostItemType.labor);

  /// The Equipment lines, in the order of [items].
  List<CostItem> get equipmentLines => _linesOf(CostItemType.equipment);

  /// The Materials line with [id], or null when the estimate has none, as
  /// when the line was deleted or [id] is null.
  MaterialCostItem? materialLineById(String? id) => items
      .whereType<MaterialCostItem>()
      .where((item) => item.id == id)
      .firstOrNull;

  List<CostItem> _linesOf(CostItemType type) =>
      items.where((item) => item.itemType == type).toList();

  /// This state with [unfinishedLine] in place of the one it holds.
  CostItemsLoaded withUnfinishedLine(UnfinishedCostLine? unfinishedLine) =>
      CostItemsLoaded(
        items: items,
        materialsSubtotal: materialsSubtotal,
        laborSubtotal: laborSubtotal,
        equipmentSubtotal: equipmentSubtotal,
        unfinishedLine: unfinishedLine,
        notSyncedIds: notSyncedIds,
        isSyncOverdue: isSyncOverdue,
      );

  @override
  List<Object?> get props => [
    items,
    materialsSubtotal,
    laborSubtotal,
    equipmentSubtotal,
    unfinishedLine,
    notSyncedIds,
    isSyncOverdue,
  ];
}

/// The cost lines could not be loaded.
class CostItemsFailure extends CostItemsState {
  const CostItemsFailure(this.failure, {this.failedLoads = 1});

  /// Why the load failed.
  final Failure failure;

  /// How many loads in a row have failed, counting this one. It starts again
  /// from one after a load works.
  final int failedLoads;

  @override
  List<Object?> get props => [failure, failedLoads];
}
