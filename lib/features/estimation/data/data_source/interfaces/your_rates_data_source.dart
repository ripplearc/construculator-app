// coverage:ignore-file
import 'package:construculator/features/estimation/data/models/your_rate_entry_dto.dart';

/// Abstract interface for "Your rates" data source operations: the
/// contractor's personal saved-rate book.
///
/// The `companyId` parameter on [loadRates] is what narrows a read to one
/// company: the phone holds the rates of every company the user belongs to.
abstract class YourRatesDataSource {
  /// Starts the sync of Your rates if it is not running, then waits until the
  /// phone has had its first sync of it, but for no longer than [atMost], so a
  /// caller with a time limit of its own is not held by the data source's
  /// longer default wait.
  ///
  /// When the wait runs out, nothing waits for that first sync any more, until
  /// it has finished or failed: every [loadRates] and write in that time, a
  /// read for the Your rates list included, reads or writes what the phone
  /// holds at once.
  ///
  /// Throws an exception if the sync cannot be started within [atMost]. A
  /// start-up that fails later is only logged.
  Future<void> waitForFirstSync({required Duration atMost});

  /// Loads all your_rates rows visible to the caller, optionally filtered
  /// to one [category], ordered by saved_at descending (most recently saved
  /// first).
  ///
  /// [companyId], when provided, scopes the result to that one company.
  ///
  /// This performs no server-side text search: callers that need to filter
  /// by item name do so themselves against the returned list. See
  /// `YourRatesRepositoryImpl.search` for why.
  ///
  /// [limit], when provided, caps the row count before this method returns. Only
  /// safe to pass when the caller does no further client-side filtering of
  /// the result: passing it alongside a text-search filter would cap the
  /// candidate set before that filter runs, dropping matches that fall
  /// outside the row window.
  ///
  /// Throws an exception if the read fails.
  Future<List<YourRateEntryDto>> loadRates({
    String? category,
    String? companyId,
    int? limit,
  });

  /// Inserts a new row under the id [YourRateId] works out from [dto] (company,
  /// category, name, pricing method and label) and returns it.
  ///
  /// Throws an exception if the write fails.
  Future<YourRateEntryDto> insertRate(YourRateEntryDto dto);

  /// Updates the row identified by [id] with [dto]'s field values.
  ///
  /// Throws an exception if the write fails or no row has [id].
  Future<YourRateEntryDto> updateRate(String id, YourRateEntryDto dto);

  /// Writes the whole row of [dto] under [id], over any row that has [id], and
  /// returns it.
  ///
  /// Unlike [updateRate], the upload that follows is a full row, so the server
  /// takes it even when it has no row with [id], as when it refused the first
  /// write of that row.
  ///
  /// Throws an exception if the write fails.
  Future<YourRateEntryDto> putRate(String id, YourRateEntryDto dto);

  /// Sets `last_used_at` of the row identified by [id] to the current time in
  /// UTC and leaves every other price field alone.
  ///
  /// Throws an exception if the write fails.
  Future<void> stampLastUsedAtById(String id);

  /// Deletes the row identified by [id]. Does nothing if no row has [id].
  ///
  /// Throws an exception if the write fails.
  Future<void> deleteRateById(String id);
}
