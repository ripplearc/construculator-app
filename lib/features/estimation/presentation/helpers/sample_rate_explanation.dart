import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/helpers/unit_display_name.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/formatting/display_formatter.dart';
import 'package:flutter/material.dart';

/// The explanation of a sample rate, shared by the hint under the material
/// form's Rate field and the info icon on a cost line's Sample rate tag.
///
/// Storyboard CUJ 4, "Independent badge": the tag stays on the cost line
/// until the price is confirmed, and its info icon opens the same explanation
/// as the hint under the Rate field.
abstract final class SampleRateExplanation {
  /// [line] as a material line when it carries the Sample rate tag: a price
  /// from the sample cost file that is not confirmed yet. Otherwise null.
  static MaterialCostItem? taggedLine(CostItem line) => switch (line) {
    MaterialCostItem(rateStatus: RateStatus.sampleRateUnverified) => line,
    _ => null,
  };

  /// Whether the tag on [line] gets the info icon. The explanation names the
  /// material, so a line without a name has the tag but no icon, as the form
  /// shows no hint for a blank name.
  static bool explains(MaterialCostItem line) =>
      line.itemName.trim().isNotEmpty;

  /// The explanation as one line, such as "Saves $52.00 /gal to Your rates —
  /// it auto-fills next time you add interior paint."
  ///
  /// [itemName] is shown in lower case. Without a [unit] only the amount is
  /// named.
  static String text(
    AppLocalizations l10n, {
    required double? rate,
    required Unit? unit,
    required String itemName,
  }) {
    final amount = DisplayFormatter.currency.format(rate);
    final price = switch (unit) {
      final unit? =>
        '$amount ${l10n.materialRatePerUnitSuffix(unit.symbol(l10n))}',
      null => amount,
    };
    return l10n.materialSaveAsDefaultHelperText(
      price,
      l10n.yourRatesName,
      itemName.trim().toLowerCase(),
    );
  }

  /// Opens the explanation of [line]'s sample rate in a note with one
  /// answer. "Your rates" is drawn semibold, as in the form's hint.
  static Future<void> show(BuildContext context, MaterialCostItem line) {
    final l10n = context.l10n;
    final text = SampleRateExplanation.text(
      l10n,
      rate: line.unitPrice.amount,
      unit: line.quantity.unit,
      itemName: line.itemName,
    );
    final emphasis = l10n.yourRatesName;
    final at = text.indexOf(emphasis);
    return ConfirmationDialog.show(
      context,
      title: l10n.materialSampleRateBadge,
      // A translation without the bold words shows as plain text.
      body: at < 0
          ? TextSpan(text: text)
          : TextSpan(
              children: [
                TextSpan(text: text.substring(0, at)),
                TextSpan(
                  text: emphasis,
                  style: context.textTheme.bodyLargeSemiBold.copyWith(
                    color: context.colorTheme.textHeadline,
                  ),
                ),
                TextSpan(text: text.substring(at + emphasis.length)),
              ],
            ),
      primaryLabel: l10n.closeButton,
    );
  }
}
