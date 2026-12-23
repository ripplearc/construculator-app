import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/enums/estimation_sort_option.dart';

/// Abstract repository interface for cost estimation data operations.
///
/// This repository defines the contract for accessing cost estimation data from various
/// data sources (local storage, remote APIs, etc.). It follows the repository
/// pattern to abstract data access logic from the domain layer.
///
/// The repository provides methods for retrieving cost estimates associated with
/// specific projects, enabling the domain layer to work with cost estimation
/// entities without being coupled to specific data source implementations.
///
/// Details can be found in the detailed design document: https://docs.google.com/document/d/1MHn-LanxVJ96-HSe47C9Km0evtkPcyQDw9eDzFD60AA/edit?tab=t.m4ek8adycklb#heading=h.pvhts1v5ct4j
abstract class CostEstimationRepository {
  /// Retrieves the first page of cost estimates for a specific project.
  ///
  /// Resets pagination state and fetches the initial page.
  /// Returns a [Future] that completes with an [Either] containing either
  /// a [Failure] or a [List<CostEstimate>] associated with the specified
  /// project ID.
  /// [sortBy] Field to sort estimations by; defaults to
  /// [EstimationSortOption.createdAt].
  /// [ascending] Sort direction; defaults to descending (`false`).
  /// [limit] Optional page size override; defaults to the repository
  /// implementation's page size.
  Future<Either<Failure, List<CostEstimate>>> fetchInitialEstimations(
    String projectId, {
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  });

  /// Loads the next page of cost estimates for a specific project.
  ///
  /// Accumulates results with previously loaded pages.
  /// Returns [Either] containing a [Failure] or [List<CostEstimate>]
  /// representing the full accumulated list.
  /// [sortBy] Field to sort estimations by; defaults to
  /// [EstimationSortOption.createdAt].
  /// [ascending] Sort direction; defaults to descending (`false`).
  /// [limit] Optional page size override; defaults to the repository
  /// implementation's page size.
  Future<Either<Failure, List<CostEstimate>>> loadMoreEstimations(
    String projectId, {
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  });

  /// Returns whether there are more pages to load for a project.
  ///
  /// [sortBy] Field to sort estimations by; defaults to
  /// [EstimationSortOption.createdAt].
  /// [ascending] Sort direction; defaults to descending (`false`).
  /// [limit] Optional page size override; defaults to the repository
  /// implementation's page size.
  bool hasMoreEstimations(
    String projectId, {
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  });

  /// Watches all cost estimates for a specific project.
  ///
  /// Returns a [Stream] that emits [Either] containing either a [Failure] or
  /// lists of [CostEstimate] associated with the specified project ID.
  /// The stream will emit new values whenever the estimations change
  /// (e.g., when a new estimation is created or updated).
  ///
  /// The stream includes their markup configurations, lock status, and
  /// calculated totals.
  /// [sortBy] Field to sort estimations by; defaults to
  /// [EstimationSortOption.createdAt].
  /// [ascending] Sort direction; defaults to descending (`false`).
  /// [limit] Optional page size override; defaults to the repository
  /// implementation's page size.
  Stream<Either<Failure, List<CostEstimate>>> watchEstimations(
    String projectId, {
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  });

  /// Retrieves a single cost estimation by its ID.
  ///
  /// The phone's copy answers first, so an estimation that was created or
  /// changed on the phone and has not uploaded yet is found as it is there. The
  /// server is asked only when the phone has no such row.
  ///
  /// Returns a [Future] that completes with an [Either] containing either
  /// a [Failure] (a not-found failure when no row has this ID) or the
  /// matching [CostEstimate].
  ///
  /// The `totalCost` of the result is the stored column. It is not the sum of
  /// the cost items.
  Future<Either<Failure, CostEstimate>> getEstimation(String estimationId);

  /// Follows a single cost estimation by its ID, so a change to the row is seen
  /// without asking again.
  ///
  /// Sends the current estimation first, then a new value each time the phone's
  /// row changes, including a change that sync brings from another phone. The
  /// first value comes from the server when the phone has no such row yet.
  /// Sends a not-found failure when the row is gone, for example after a
  /// delete on another phone. The stream keeps running after a failure that
  /// the next change can clear.
  ///
  /// The `totalCost` of each value is the stored column. It is not the sum of
  /// the cost items.
  Stream<Either<Failure, CostEstimate>> watchEstimation(String estimationId);

  /// Creates a new cost estimation.
  ///
  /// Saves on the phone, which uploads later. An empty id gets a new one there.
  ///
  /// Returns a [Future] that completes with the created [CostEstimate] containing
  /// the cost estimation as the phone stored it, with its ID and timestamps.
  Future<Either<Failure, CostEstimate>> createEstimation(
    CostEstimate estimation,
  );

  /// Deletes a cost estimation by its ID.
  ///
  /// Writes the delete to the phone, which uploads it later, so the call does
  /// not wait for the server. An estimation the phone no longer has is already
  /// gone, so that counts as success.
  ///
  /// Returns a [Future] that completes with an [Either] containing either
  /// a [Failure] if the deletion fails, or [void] if successful.
  Future<Either<Failure, void>> deleteEstimation(
    String estimationId,
    String projectId,
  );

  /// Changes the lock status of a cost estimation.
  ///
  /// [estimationId] The ID of the estimation to update.
  /// [isLocked] Whether the estimation should be locked or unlocked.
  /// [projectId] The ID of the project the estimation belongs to, used for error
  /// context.
  ///
  /// Writes only the lock state to the phone, which uploads it later, so the call
  /// does not wait for the server. The server fills in who locked it and when.
  ///
  /// Returns a [Future] that completes with an [Either] containing either
  /// a [Failure] (a not-found failure when the phone has no such estimation) or
  /// the updated [CostEstimate].
  Future<Either<Failure, CostEstimate>> changeLockStatus({
    required String estimationId,
    required bool isLocked,
    required String projectId,
  });

  /// Renames a cost estimation.
  ///
  /// [estimationId] The ID of the estimation to rename.
  /// [newName] The new name for the estimation.
  /// [projectId] The ID of the project the estimation belongs to, used for error
  /// context.
  ///
  /// Writes the new name to the phone, which uploads it later, so the call does
  /// not wait for the server. Only the name changes; the last edited date stays
  /// as the phone has it.
  ///
  /// Returns a [Future] that completes with an [Either] containing either
  /// a [Failure] (a not-found failure when the phone has no such estimation) or
  /// the updated [CostEstimate].
  Future<Either<Failure, CostEstimate>> renameEstimation({
    required String estimationId,
    required String newName,
    required String projectId,
  });

  /// Saves the markup of an estimation.
  ///
  /// [markupConfiguration] is the whole markup: it replaces what the estimation
  /// had, and a granular part it leaves out is cleared. [projectId] is used for
  /// error context.
  ///
  /// Writes to the phone, which uploads later, so the call does not wait for
  /// the server. Calls reach the phone in the order they were made, so when
  /// taps come quickly the last one is the markup that stays. Nothing else on
  /// the estimation changes.
  ///
  /// Returns a [Future] that completes with an [Either] containing either
  /// a [Failure] (not found when the phone has no such estimation, permission
  /// denied when it is locked, because a locked estimate keeps its markup) or
  /// the updated [CostEstimate].
  Future<Either<Failure, CostEstimate>> updateMarkupConfiguration({
    required String estimationId,
    required MarkupConfiguration markupConfiguration,
    required String projectId,
  });

  /// Saves the detail level an estimation's document reopens at.
  ///
  /// Same rules as [updateMarkupConfiguration], except the lock: a locked
  /// estimate still saves the level, because the server allows it.
  Future<Either<Failure, CostEstimate>> updateDetailLevel({
    required String estimationId,
    required EstimateDetailLevel detailLevel,
    required String projectId,
  });

  /// Saves whether an estimation shows its markup as its own line.
  ///
  /// Same rules as [updateMarkupConfiguration], except the lock: a locked
  /// estimate still saves the switch, because the server allows it.
  Future<Either<Failure, CostEstimate>> updateShowMarkup({
    required String estimationId,
    required bool showMarkup,
    required String projectId,
  });

  /// Saves the name printed under Prepared for, or removes it when [name] is
  /// null.
  ///
  /// Same rules as [updateDetailLevel].
  Future<Either<Failure, CostEstimate>> updatePreparedForName({
    required String estimationId,
    required String? name,
    required String projectId,
  });

  /// Disposes of all resources used by the repository.
  ///
  /// This method should be called when the repository is no longer needed.
  /// It will clean up all stream controllers and caches.
  void dispose();
}
