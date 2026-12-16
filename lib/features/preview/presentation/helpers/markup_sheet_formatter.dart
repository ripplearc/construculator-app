import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_message_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/formatting/display_formatter.dart';

/// Writes the words of the Markup sheet: its header, the sentence under the
/// switch, the blue message and its link.
class MarkupSheetFormatter {
  const MarkupSheetFormatter._();

  static const _centsPerDollar = 100;

  /// [cents] as dollars with two decimals, for example `$550.96`.
  static String money(int cents) =>
      DisplayFormatter.currency.format(cents / _centsPerDollar);

  /// [rate] as the sheet shows it: `15%`, `12.5%` or `$500.00`.
  static String rate(MarkupRate rate) => switch (rate) {
    PercentMarkupRate() => '${_trimmed(rate.percent)}%',
    AmountMarkupRate() => money(rate.cents),
  };

  /// [rate] on a category chip: a whole dollar amount has no `.00`.
  static String chipRate(MarkupRate rate) => switch (rate) {
    PercentMarkupRate() => '${_trimmed(rate.percent)}%',
    AmountMarkupRate() =>
      rate.cents % _centsPerDollar == 0
          ? '\$${rate.cents ~/ _centsPerDollar}'
          : money(rate.cents),
  };

  /// The name of [category].
  static String categoryName(AppLocalizations l10n, MarkupCategory category) =>
      switch (category) {
        MarkupCategory.material => l10n.markupCategoryMaterials,
        MarkupCategory.labor => l10n.markupCategoryLabor,
        MarkupCategory.equipment => l10n.markupCategoryEquipment,
      };

  /// The value next to "Markup" in the header of the sheet.
  static String header(AppLocalizations l10n, MarkupSheetLoaded state) {
    if (state.markup.isNone) return l10n.markupNone;
    final amount = money(state.charge.markupCents);
    final ownLine = state.showMarkup;
    if (state.markup.mode == MarkupMode.perCategory) {
      return ownLine
          ? l10n.markupHeaderPerCategoryOwnLine(amount)
          : l10n.markupHeaderPerCategoryInPrices(amount);
    }
    final rate = state.markup.overallRateInUse;
    return switch (rate) {
      PercentMarkupRate() =>
        ownLine
            ? l10n.markupHeaderRateOwnLine(
                MarkupSheetFormatter.rate(rate),
                amount,
              )
            : l10n.markupHeaderRateInPrices(
                MarkupSheetFormatter.rate(rate),
                amount,
              ),
      _ =>
        ownLine
            ? l10n.markupHeaderAmountOwnLine(amount)
            : l10n.markupHeaderAmountInPrices(amount),
    };
  }

  /// The sentence under the switch. [clientName] is null when the document
  /// has no name yet.
  static String sentence(
    AppLocalizations l10n,
    MarkupSheetLoaded state, {
    String? clientName,
  }) {
    final cost = money(state.charge.costCents);
    final total = money(state.charge.chargeCents);
    if (state.markup.isNone) {
      return clientName == null
          ? l10n.markupSentenceNoneNoName(total)
          : l10n.markupSentenceNone(clientName, total);
    }
    final rate = state.markup.overallRateInUse;
    if (state.showMarkup &&
        state.markup.mode == MarkupMode.overall &&
        rate is AmountMarkupRate) {
      return l10n.markupSentenceDollarOwnLine(money(rate.cents));
    }
    if (clientName == null) {
      return state.showMarkup
          ? l10n.markupSentenceOwnLineNoName(cost, total)
          : l10n.markupSentenceInPricesNoName(cost, total);
    }
    return state.showMarkup
        ? l10n.markupSentenceOwnLine(cost, clientName, total)
        : l10n.markupSentenceInPrices(cost, clientName, total);
  }

  /// The note under a dollar amount in the markup form: where the markup goes
  /// for the switch as it stands. [cents] is the typed amount.
  static String dollarNote(
    AppLocalizations l10n, {
    required bool showMarkup,
    required int cents,
  }) => showMarkup
      ? l10n.markupFormOwnLineNote(money(cents))
      : l10n.markupFormSplitNote;

  /// The text of the blue message.
  static String messageText(AppLocalizations l10n, MarkupMessage message) {
    final rateText = message.rate;
    return switch (message.kind) {
      MarkupMessageKind.rateAdded => l10n.markupMessageRateAdded(
        _rateOrEmpty(rateText),
      ),
      MarkupMessageKind.rateAddedOwnLine => l10n.markupMessageAmountOwnLine(
        _rateOrEmpty(rateText),
      ),
      MarkupMessageKind.rateSplitAcrossPrices => l10n.markupMessageAmountSplit(
        _rateOrEmpty(rateText),
      ),
      MarkupMessageKind.removed => l10n.markupMessageRemoved,
      MarkupMessageKind.perCategoryOn => l10n.markupMessagePerCategory,
      MarkupMessageKind.overallOn => l10n.markupMessageOverallOn(
        _rateOrEmpty(rateText),
      ),
      MarkupMessageKind.categoryApplied => l10n.markupMessageCategoryApplied(
        _categoryOrEmpty(l10n, message.category),
        _rateOrEmpty(rateText, chip: true),
      ),
      MarkupMessageKind.categoryNotApplied =>
        l10n.markupMessageCategoryNotApplied(
          _categoryOrEmpty(l10n, message.category),
          _rateOrEmpty(rateText, chip: true),
        ),
      MarkupMessageKind.saveFailed => l10n.markupMessageSaveFailed,
    };
  }

  /// The words of the link of the blue message, or null when it has no link.
  static String? linkText(AppLocalizations l10n, MarkupMessage message) {
    if (message.kind == MarkupMessageKind.categoryNotApplied) {
      return l10n.markupLinkApply;
    }
    if (message.kind == MarkupMessageKind.saveFailed) {
      return message.pending == null ? null : l10n.markupLinkTryAgain;
    }
    final undoTo = message.undoTo;
    if (undoTo == null) return null;
    return l10n.markupLinkBackTo(_target(l10n, message.kind, undoTo));
  }

  static String _target(
    AppLocalizations l10n,
    MarkupMessageKind kind,
    AppliedMarkup undoTo,
  ) {
    if (undoTo.mode == MarkupMode.perCategory) {
      return l10n.markupLinkTargetPerCategory;
    }
    final overall = undoTo.lastOverall ?? PercentMarkupRate.zero;
    final namesOverall =
        kind == MarkupMessageKind.perCategoryOn ||
        kind == MarkupMessageKind.categoryApplied;
    if (namesOverall) return l10n.markupLinkTargetOverall(rate(overall));
    return undoTo.isNone ? l10n.markupLinkTargetNone : rate(overall);
  }

  static String _rateOrEmpty(MarkupRate? rateOrNull, {bool chip = false}) {
    if (rateOrNull == null) return '';
    return chip ? chipRate(rateOrNull) : rate(rateOrNull);
  }

  static String _categoryOrEmpty(
    AppLocalizations l10n,
    MarkupCategory? category,
  ) => category == null ? '' : categoryName(l10n, category);

  static String _trimmed(double percent) => percent == percent.roundToDouble()
      ? percent.round().toString()
      : percent.toString();
}
