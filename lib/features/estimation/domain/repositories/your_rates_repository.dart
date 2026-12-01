// coverage:ignore-file
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/refused_your_rate_entity.dart';
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// How long one save to Your rates may take in all, from the company look-up
/// to the write on the phone, before it counts as failed.
const Duration yourRatesSaveTimeLimit = Duration(seconds: 2);

/// How long a save waits for the phone's first sync of Your rates before it
/// goes on with the rows the phone holds. It is half of
/// [yourRatesSaveTimeLimit], which leaves the other half for the reads and
/// the write on the phone.
const Duration yourRatesSaveFirstSyncWait = Duration(seconds: 1);

/// Repository interface for the contractor's personal saved-rate book
/// ("Your rates"): searching, looking up, and saving [YourRateEntry] rows.
///
/// Reads and writes go through the phone's own database, so they work with
/// no signal. A save is kept on the phone at once and uploaded when a signal
/// returns.
///
/// The phone holds the rates of every company the user belongs to, so the
/// optional `companyId` parameter some methods below accept is what narrows a
/// read to one company. [save] always writes a [YourRateEntry.companyId] the
/// backend checks against the caller's actual company membership.
///
/// Names match without regard to capital letters or extra spaces, so
/// `Mini excavator` and ` MINI  excavator ` are one name. A name saved with a
/// day rate and with a job price is two rows.
abstract class YourRatesRepository {
  /// Searches saved rate entries by item name, optionally scoped to one
  /// [category] and one [companyId] — the real company-scoping mechanism for
  /// a caller in more than one company. A blank [companyId] returns a
  /// failure before any read.
  ///
  /// The [query] is split into words. An entry matches when any word is in
  /// its item name, ignoring case, so `mini excavator 1.5t` finds
  /// `Mini excavator - 1.5 ton`.
  ///
  /// Passing an empty [query] returns every matching row for [category] (or
  /// every category when null), ordered by [YourRateEntry.recencyAt]
  /// descending (most recently used first, or saved when never used). There
  /// is no separate "recents"
  /// method on this interface — this empty-query form is the primitive
  /// `YourRatesBloc` uses to build its recents list.
  ///
  /// [limit] keeps only the first rows after ordering by last use (else save
  /// date), and only when [query] is empty: a non-empty query is matched
  /// against every loaded row, so a cap applied before that match would drop
  /// matches outside the window.
  Future<Either<Failure, List<YourRateEntry>>> search(
    String query, {
    CostItemType? category,
    required String companyId,
    int? limit,
  });

  /// Looks up the rate entry for one item within one category, optionally
  /// scoped to one [companyId]. A blank [companyId] returns a failure before
  /// any read.
  ///
  /// The name is matched without regard to capital letters or extra spaces.
  /// Multiple entries can share the same name, distinguished by
  /// [YourRateEntry.equipmentMethod] and [YourRateEntry.entryLabel], so a
  /// single-entry return is ambiguous whenever more than one row shares that
  /// name. To avoid guessing which entry the caller meant, this returns the
  /// entry only when EXACTLY ONE row matches; it returns `Right(null)` both
  /// when no row matches and when multiple rows match — callers that need to
  /// disambiguate should use [search] instead.
  Future<Either<Failure, YourRateEntry?>> getByItemName(
    String itemName,
    CostItemType category, {
    required String companyId,
  });

  /// Looks up the saved row of [category] named [itemName] with pricing
  /// [method] whose label is [label], within one [companyId]. This is the row
  /// that makes [save] fail with `EstimationErrorType.duplicateLabel`.
  ///
  /// Name and label are matched without regard to capital letters or extra
  /// spaces, like [save]. Returns `Right(null)` when no row has that label, and
  /// the first one found if older data holds two rows with the same label. A
  /// blank [companyId] returns an `EstimationErrorType.permissionDenied`
  /// failure before any read.
  Future<Either<Failure, YourRateEntry?>> getByItemNameAndLabel(
    String itemName,
    CostItemType category, {
    required EquipmentPricingMethod? method,
    required String label,
    required String companyId,
  });

  /// Saves [entry] into the caller's rate book, applying the collision rule
  /// for its (category, name, [YourRateEntry.equipmentMethod]) grouping:
  ///
  /// - No existing row in the grouping: inserts [entry] as a new row.
  /// - The grouping has existing rows and [entry].entryLabel is null: rejected
  ///   with an `EstimationErrorType.duplicateEntry` failure, whatever the
  ///   existing rows' labels are. An unlabeled save never replaces a saved
  ///   price. The caller asks the user to name the new price.
  /// - The grouping has existing rows, [entry].entryLabel is non-null, and an
  ///   existing row has the same label: rejected with an
  ///   `EstimationErrorType.duplicateLabel` failure and nothing is written.
  ///   Labels are compared without regard to capital letters or extra spaces,
  ///   like names. The caller can find that row with [getByItemNameAndLabel]
  ///   and offer to replace its price with a save that has
  ///   [replacesRateId], or ask the user for a different label.
  /// - The grouping has existing rows, [entry].entryLabel is non-null, and no
  ///   existing row has the same label: inserts [entry] as a new, distinct
  ///   row.
  ///
  /// So a save without [replacesRateId] never changes a saved row. It only
  /// inserts a row or reports why it did not.
  ///
  /// With [replacesRateId], the collision rule does not apply: the user agreed
  /// to replace that saved row. The row keeps its id, name, method and label,
  /// and takes [entry]'s price, unit and saved time. When the grouping has
  /// saved rows and none has that id, it returns an
  /// `EstimationErrorType.notFoundError` failure and nothing is written.
  ///
  /// A row the server refused and never accepted is deleted before a write,
  /// unless it has the id the new price gets (the id comes from the name,
  /// method and label): that row is written again as a whole row, so it goes
  /// up as a full row (a PUT) and no delete goes up for an id another phone may
  /// have saved. When no accepted row is left, [entry] is saved as a new row,
  /// because the change would otherwise go up as an edit to a row the server
  /// has never seen. A successful save forgets the refusal recorded for the
  /// item, so the price just saved is the one shown.
  ///
  /// A save that is not done after [within] (the repository's own limit when
  /// null) returns an `EstimationErrorType.timeoutError` failure. If the phone
  /// finishes it later anyway, the save is undone so the failure stays true: a
  /// new row is deleted only while it still holds what the save wrote (a row
  /// another phone saved under the same id is left alone), and a replaced row
  /// gets its old price back. A save made while that undo is pending waits
  /// for it first.
  ///
  /// A row of the same name with the other pricing method is not in the
  /// grouping: a Day price and a Job price for one name are two rows, and
  /// saving one never changes the other.
  ///
  /// The name is saved trimmed. A blank [YourRateEntry.entryLabel] ('' or
  /// whitespace-only) is treated exactly like `null` throughout this rule — a
  /// UI text field naturally hands back '' for an empty input, and this
  /// repository does not rely on callers to normalize that themselves.
  ///
  /// Returns the entry as it was saved, with its id, so a caller can mark it
  /// as used.
  Future<Either<Failure, YourRateEntry>> save(
    YourRateEntry entry, {
    Duration? within,
    String? replacesRateId,
  });

  /// Records that a cost line was just added with the saved rate [rateId]:
  /// its [YourRateEntry.lastUsedAt] becomes the current time in UTC, so the
  /// rate moves to the top of Your recents and the look-up.
  ///
  /// Opening a rate, or saving its price again, does not call this. Nothing
  /// else about the saved rate changes.
  Future<Either<Failure, void>> recordRateUse(String rateId);

  /// The default the server refused for the item called [itemName] of
  /// [category] in [companyId] priced by [equipmentMethod], now and after every
  /// change: null while the server has not refused it, after a new save for
  /// the item, and while the phone holds a newer price for the item than the
  /// refused and the last accepted one. [RefusedYourRate.wasShown] tells
  /// whether the "Not kept" message was already shown.
  ///
  /// Names match the way [save] matches them. A read that fails emits a
  /// failure and the stream stays open.
  Stream<Either<Failure, RefusedYourRate?>> watchRefusal({
    required String companyId,
    required CostItemType category,
    required String itemName,
    EquipmentPricingMethod? equipmentMethod,
  });

  /// Records that the "Not kept" message for the item was shown, so
  /// [watchRefusal] reports it with [RefusedYourRate.wasShown] set, including
  /// after a restart.
  /// Does nothing if the item has no refusal.
  Future<Either<Failure, void>> markRefusalShown({
    required String companyId,
    required CostItemType category,
    required String itemName,
    EquipmentPricingMethod? equipmentMethod,
  });
}
