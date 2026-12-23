import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_change_source.dart';
import 'package:construculator/features/preview/domain/entities/markup_message_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';

export 'package:construculator/features/preview/domain/entities/markup_change_source.dart';

/// Chooses the blue message that follows a markup change.
class MarkupMessageMapper {
  const MarkupMessageMapper._();

  /// The message for a change from [before] to [after], or null when none
  /// shows. [kept] are the per-category rates the account keeps, which the
  /// form's rows may have started from.
  static MarkupMessage? forChange({
    required AppliedMarkup before,
    required AppliedMarkup after,
    required bool showMarkup,
    required MarkupChangeSource source,
    Map<MarkupCategory, MarkupRate> kept = const {},
  }) {
    if (before == after) return null;
    if (source == MarkupChangeSource.formApply &&
        after.isNone &&
        before.mode == MarkupMode.perCategory) {
      return MarkupMessage(kind: MarkupMessageKind.removed, undoTo: before);
    }
    if (source == MarkupChangeSource.formApply &&
        before.mode == MarkupMode.perCategory &&
        after.mode == MarkupMode.overall &&
        before.lastOverall == null) {
      return null;
    }
    if (after.mode == MarkupMode.overall) {
      return before.mode == MarkupMode.perCategory
          ? MarkupMessage(
              kind: MarkupMessageKind.overallOn,
              rate: after.lastOverall ?? PercentMarkupRate.zero,
              undoTo: before,
            )
          : _overallChange(before, after, showMarkup);
    }
    return _perCategoryChange(before, after, source, kept);
  }

  /// The message after a tap on the markup switch, or null for a % rate.
  static MarkupMessage? forSwitch({
    required AppliedMarkup markup,
    required bool showMarkup,
    required AppliedMarkup undoTo,
  }) {
    final rate = markup.overallRateInUse;
    if (markup.mode != MarkupMode.overall || rate is! AmountMarkupRate) {
      return null;
    }
    return MarkupMessage(
      kind: showMarkup
          ? MarkupMessageKind.rateAddedOwnLine
          : MarkupMessageKind.rateSplitAcrossPrices,
      rate: rate,
      undoTo: undoTo,
    );
  }

  static MarkupMessage _overallChange(
    AppliedMarkup before,
    AppliedMarkup after,
    bool showMarkup,
  ) {
    final rate = after.overallRateInUse;
    return switch (rate) {
      null => MarkupMessage(kind: MarkupMessageKind.removed, undoTo: before),
      PercentMarkupRate() => MarkupMessage(
        kind: MarkupMessageKind.rateAdded,
        rate: rate,
        undoTo: before,
      ),
      AmountMarkupRate() => MarkupMessage(
        kind: showMarkup
            ? MarkupMessageKind.rateAddedOwnLine
            : MarkupMessageKind.rateSplitAcrossPrices,
        rate: rate,
        undoTo: before,
      ),
    };
  }

  static MarkupMessage? _perCategoryChange(
    AppliedMarkup before,
    AppliedMarkup after,
    MarkupChangeSource source,
    Map<MarkupCategory, MarkupRate> kept,
  ) {
    final firstTime =
        before.mode == MarkupMode.overall && !before.hasSavedPerCategory;
    if (source == MarkupChangeSource.formApply && firstTime) return null;
    final changed = before.categoriesChangedBy(after, kept: kept);
    final fromForm =
        source == MarkupChangeSource.formApply ||
        source == MarkupChangeSource.messageApply;
    if (fromForm && changed.length == 1) {
      final category = changed.single;
      return MarkupMessage(
        kind: MarkupMessageKind.categoryApplied,
        category: category,
        rate: after.perCategory[category],
        undoTo: before,
      );
    }
    final hasWayBack =
        before.mode == MarkupMode.perCategory || before.lastOverall != null;
    return MarkupMessage(
      kind: MarkupMessageKind.perCategoryOn,
      undoTo: hasWayBack ? before : null,
    );
  }
}
