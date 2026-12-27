import 'dart:async';

import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/enums/estimation_sort_option.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';

/// A fake implementation of [CostEstimationRepository] for testing purposes.
///
/// This fake lives in the estimation library so any module that depends on
/// [CostEstimationRepository] can import it directly rather than rolling
/// a bespoke private fake in each consumer test.
class FakeCostEstimationRepository implements CostEstimationRepository {
  /// The stream that [watchEstimations] will return.
  Stream<Either<Failure, List<CostEstimate>>> streamToReturn =
      const Stream.empty();

  /// Optional stream builder used by [watchEstimations] to create a fresh
  /// stream per call.
  ///
  /// Useful in tests that trigger re-subscription, where a single-subscription
  /// stream instance (for example `Stream.value`) cannot be listened to twice.
  Stream<Either<Failure, List<CostEstimate>>> Function()? streamFactory;

  /// The last project ID passed to [watchEstimations].
  String? lastProjectId;

  /// The last sort option passed to [watchEstimations].
  EstimationSortOption? lastSortBy;

  /// The last ascending flag passed to [watchEstimations].
  bool? lastAscending;

  /// The last limit passed to [watchEstimations].
  int? lastLimit;

  /// What [getEstimation] returns.
  Either<Failure, CostEstimate>? getEstimationResult;

  /// The last ID passed to [getEstimation].
  String? lastGetEstimationId;

  /// What the three save methods return.
  Either<Failure, CostEstimate>? saveResult;

  /// The markups passed to [updateMarkupConfiguration], in call order.
  final List<MarkupConfiguration> savedMarkups = [];

  /// The levels passed to [updateDetailLevel], in call order.
  final List<EstimateDetailLevel> savedDetailLevels = [];

  /// The estimation id of each call to [updateDetailLevel], in call order.
  final List<String> savedDetailLevelEstimationIds = [];

  /// The switch values passed to [updateShowMarkup], in call order.
  final List<bool> savedShowMarkups = [];

  /// When set, [updatePreparedForName] waits for it before it answers.
  Completer<void>? preparedForHold;

  /// The names passed to [updatePreparedForName], in call order. Null is a
  /// removal.
  final List<String?> savedPreparedForNames = [];

  /// The last estimate id passed to [updatePreparedForName].
  String? lastPreparedForEstimationId;

  /// The last project id passed to [updatePreparedForName].
  String? lastPreparedForProjectId;

  @override
  Future<Either<Failure, CostEstimate>> updateMarkupConfiguration({
    required String estimationId,
    required MarkupConfiguration markupConfiguration,
    required String projectId,
  }) async {
    savedMarkups.add(markupConfiguration);
    return saveResult ?? (throw UnimplementedError());
  }

  final List<Completer<Either<Failure, CostEstimate>>> _heldDetailLevelSaves =
      [];
  final Map<int, Completer<void>> _detailLevelSaveWaiters = {};
  bool _holdsDetailLevelSaves = false;

  /// Each held detail level save, as `start:<level>` when it is called and
  /// `end:<level>` when the test completes it, in the order they happened.
  final List<String> detailLevelSaveLog = [];

  /// Makes every later [updateDetailLevel] wait until the test completes it
  /// with [completeDetailLevelSave] or [releaseDetailLevelSaves].
  void holdDetailLevelSaves() => _holdsDetailLevelSaves = true;

  /// Completes once the [count]th held [updateDetailLevel] has started.
  Future<void> detailLevelSaveStarted(int count) =>
      _heldDetailLevelSaves.length >= count
      ? Future.value()
      : (_detailLevelSaveWaiters[count] ??= Completer<void>()).future;

  /// Finishes the [number]th held [updateDetailLevel] (the first is 1) with
  /// [result].
  void completeDetailLevelSave(
    int number,
    Either<Failure, CostEstimate> result,
  ) => _heldDetailLevelSaves[number - 1].complete(result);

  /// Finishes every held [updateDetailLevel] that is still waiting with
  /// [result].
  void releaseDetailLevelSaves(Either<Failure, CostEstimate> result) {
    for (final save in _heldDetailLevelSaves.where((s) => !s.isCompleted)) {
      save.complete(result);
    }
  }

  @override
  Future<Either<Failure, CostEstimate>> updateDetailLevel({
    required String estimationId,
    required EstimateDetailLevel detailLevel,
    required String projectId,
  }) async {
    savedDetailLevels.add(detailLevel);
    savedDetailLevelEstimationIds.add(estimationId);
    if (!_holdsDetailLevelSaves) {
      return saveResult ?? (throw UnimplementedError());
    }
    final save = Completer<Either<Failure, CostEstimate>>();
    _heldDetailLevelSaves.add(save);
    detailLevelSaveLog.add('start:${detailLevel.name}');
    _detailLevelSaveWaiters[_heldDetailLevelSaves.length]?.complete();
    final result = await save.future;
    detailLevelSaveLog.add('end:${detailLevel.name}');
    return result;
  }

  @override
  Future<Either<Failure, CostEstimate>> updateShowMarkup({
    required String estimationId,
    required bool showMarkup,
    required String projectId,
  }) async {
    savedShowMarkups.add(showMarkup);
    return saveResult ?? (throw UnimplementedError());
  }

  @override
  Future<Either<Failure, CostEstimate>> updatePreparedForName({
    required String estimationId,
    required String? name,
    required String projectId,
  }) async {
    savedPreparedForNames.add(name);
    lastPreparedForEstimationId = estimationId;
    lastPreparedForProjectId = projectId;
    await preparedForHold?.future;
    return saveResult ?? (throw UnimplementedError());
  }

  /// When set, [getEstimation] waits for this to complete before answering,
  /// so a test can act while the estimate is still being read.
  Completer<void>? getEstimationGate;

  @override
  Future<Either<Failure, CostEstimate>> getEstimation(
    String estimationId,
  ) async {
    lastGetEstimationId = estimationId;
    if (getEstimationGate case final gate?) await gate.future;
    return getEstimationResult ?? (throw UnimplementedError());
  }

  /// The stream that [watchEstimation] returns.
  Stream<Either<Failure, CostEstimate>>? watchEstimationStream;

  /// The last ID passed to [watchEstimation].
  String? lastWatchEstimationId;

  @override
  Stream<Either<Failure, CostEstimate>> watchEstimation(String estimationId) {
    lastWatchEstimationId = estimationId;
    return watchEstimationStream ?? (throw UnimplementedError());
  }

  @override
  Stream<Either<Failure, List<CostEstimate>>> watchEstimations(
    String projectId, {
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  }) {
    lastProjectId = projectId;
    lastSortBy = sortBy;
    lastAscending = ascending;
    lastLimit = limit;
    return streamFactory?.call() ?? streamToReturn;
  }

  @override
  Future<Either<Failure, CostEstimate>> changeLockStatus({
    required String estimationId,
    required bool isLocked,
    required String projectId,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, CostEstimate>> createEstimation(
    CostEstimate estimation,
  ) => throw UnimplementedError();

  @override
  Future<Either<Failure, void>> deleteEstimation(
    String estimationId,
    String projectId,
  ) => throw UnimplementedError();

  @override
  void dispose() {}

  @override
  Future<Either<Failure, List<CostEstimate>>> fetchInitialEstimations(
    String projectId, {
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  }) => throw UnimplementedError();

  @override
  bool hasMoreEstimations(
    String projectId, {
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, List<CostEstimate>>> loadMoreEstimations(
    String projectId, {
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, CostEstimate>> renameEstimation({
    required String estimationId,
    required String newName,
    required String projectId,
  }) => throw UnimplementedError();
}
