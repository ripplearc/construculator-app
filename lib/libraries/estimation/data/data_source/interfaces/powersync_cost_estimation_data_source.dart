// coverage:ignore-file
import 'package:construculator/libraries/estimation/data/models/cost_estimate_dto.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/enums/estimation_sort_option.dart';

/// Reactive, PowerSync-backed read data source for cost estimations.
///
/// Reads go through `watch()` so the UI stays live as sync arrives. Unlike the
/// request/response [CostEstimationDataSource], this seam owns activation of the
/// on-demand `user_cost_estimates` sync stream. It returns DTOs (no `Either`)
/// and always rethrows; the repository is the error boundary. A write lands in
/// the phone's database at once and PowerSync uploads it later, so none of the
/// write methods waits for the server.
abstract class PowerSyncCostEstimationDataSource {
  /// Watches the cost estimates for [projectId] from local SQLite, ordered by
  /// [sortBy] in the given [ascending] direction and optionally capped to
  /// [limit] rows (null means no cap).
  ///
  /// Activates the on-demand `user_cost_estimates` sync stream on the first
  /// subscription and releases it when that subscription is cancelled. The
  /// returned stream re-emits on every local or synced change and is the single
  /// source of truth — callers must not patch results by hand after a write.
  ///
  /// Emits nothing until the stream has synced once, so a project that has not
  /// synced yet is not reported as empty. It waits up to 3 seconds and then
  /// emits what the phone holds. A stream that has synced before answers at
  /// once, so only a phone that has never synced pays the wait on each watch.
  Stream<List<CostEstimateDto>> watchEstimations({
    required String projectId,
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  });

  /// Watches a single cost estimate by [id] from local SQLite, re-emitting on
  /// every local or synced change to that row.
  ///
  /// Emits `null` when no row matches — either because the estimate has not yet
  /// synced down or because it was deleted — so the UI can react to the row
  /// appearing and disappearing. Like [watchEstimations], it activates the
  /// on-demand `user_cost_estimates` sync stream on the first subscription and
  /// releases it when that subscription is cancelled, and remains the single
  /// source of truth — callers must not patch the result by hand after a write.
  ///
  /// Consecutive emissions that are equal are suppressed, so the stream fires
  /// only when the row's contents actually change.
  Stream<CostEstimateDto?> watchEstimationById({required String id});

  /// Reads a one-shot snapshot of the cost estimates for [projectId] from local
  /// SQLite, ordered by [sortBy] in the given [ascending] direction and
  /// optionally capped to [limit] rows (null means no cap).
  ///
  /// Does not activate the sync stream; use [watchEstimations] for live reads.
  ///
  /// `cost_estimates` is an on-demand synced table: rows only exist locally
  /// while some subscription (e.g. a concurrent [watchEstimations]) holds the
  /// sync stream active. Calling this with no such subscription active may
  /// return an empty or stale snapshot rather than an error — emptiness is not
  /// permission. Valid today only as a read-back alongside an active
  /// [watchEstimations] subscription.
  Future<List<CostEstimateDto>> getEstimations({
    required String projectId,
    EstimationSortOption sortBy = EstimationSortOption.createdAt,
    bool ascending = false,
    int? limit,
  });

  /// Reads the row with [id] from local SQLite, or null when the phone has none.
  ///
  /// Reads once and does not activate the sync stream, so it answers at once
  /// with what the phone holds, including a row that has not uploaded yet.
  /// The row can be missing or old when no watch holds the sync stream, and the
  /// phone row then still wins over the server.
  Future<CostEstimateDto?> loadEstimationById(String id);

  /// Writes [estimation] as a new row on the phone and queues it for upload.
  ///
  /// A row with an empty id gets a new one minted here; a row that already has
  /// an id keeps it, and that id must be a uuid, because the server column is a
  /// uuid and an upload with any other id would fail on every retry. Throws an
  /// [ArgumentError] for an id that is not a uuid. Returns the row as stored.
  Future<CostEstimateDto> insertEstimationRow(CostEstimateDto estimation);

  /// Changes only the name of the row with [id]; `updated_at` stays as it is.
  /// The server sets `updated_at` to its own time on every update, so the phone
  /// does not guess it; until the upload syncs back, a list sorted by last
  /// change does not move this row.
  ///
  /// Returns the row as it now is on the phone, or null, writing nothing, when
  /// the phone has no row with [id]. A name the row already has writes nothing.
  Future<CostEstimateDto?> updateEstimationNameById({
    required String id,
    required String newName,
  });

  /// Changes only `is_locked` of the row with [id]; the server fills in who
  /// locked it and when, and sets `updated_at` to its own time, so until the
  /// upload syncs back a list sorted by last change does not move this row.
  ///
  /// Returns the row as it now is on the phone, or null, writing nothing, when
  /// the phone has no row with [id]. A lock state the row already has writes
  /// nothing.
  Future<CostEstimateDto?> updateEstimationLockById({
    required String id,
    required bool isLocked,
  });

  /// Sets the markup columns of the row with [id] from [markup], all in one
  /// write; a part [markup] leaves out (a null granular value) is cleared.
  ///
  /// Like [updateEstimationDetailLevelById] and
  /// [updateEstimationShowMarkupById], it does not read the row first, so
  /// calls reach the phone's write queue in the order they were made and the
  /// last call is the value that stays, even when taps come quickly. A value
  /// the row already has is written again. The server sets `updated_at` to its
  /// own time for a markup change, so the phone leaves it as it is.
  ///
  /// A locked row keeps its markup, because the server refuses a markup change
  /// on a locked estimate. Check the returned row's `isLocked` to tell.
  ///
  /// Returns the row as it now is on the phone, or null, writing nothing, when
  /// the phone has no row with [id].
  Future<CostEstimateDto?> updateEstimationMarkupById({
    required String id,
    required MarkupConfiguration markup,
  });

  /// Sets only `detail_level` of the row with [id]. Same ordering and return
  /// rules as [updateEstimationMarkupById], and a locked row takes it. The
  /// server keeps `updated_at` for this write.
  Future<CostEstimateDto?> updateEstimationDetailLevelById({
    required String id,
    required EstimateDetailLevel detailLevel,
  });

  /// Sets only `show_markup` of the row with [id]. Same rules as
  /// [updateEstimationDetailLevelById].
  Future<CostEstimateDto?> updateEstimationShowMarkupById({
    required String id,
    required bool showMarkup,
  });

  /// Sets only `prepared_for_name` of the row with [id], or clears it when
  /// [name] is null. Same ordering and return rules as
  /// [updateEstimationDetailLevelById]. A locked row takes it, and the server
  /// moves `updated_at` for this write.
  Future<CostEstimateDto?> updateEstimationPreparedForNameById({
    required String id,
    required String? name,
  });

  /// Deletes the row with [id] from the phone and queues the delete for upload.
  ///
  /// A row the phone does not have is already gone, so that is not an error.
  Future<void> deleteEstimationRowById(String id);
}
