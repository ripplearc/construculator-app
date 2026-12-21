import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/validators/markup_field_validator.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_form_bloc/markup_form_bloc.dart';
import 'package:construculator/features/preview/presentation/helpers/markup_sheet_formatter.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_choice_chip.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The markup form: the total, the Overall and Per category tabs, their
/// fields and the number pad with Apply.
///
/// The form changes nothing on the estimate. [onApply] receives the markup to
/// save, and [onClose] is called by the X.
class MarkupFormSheet extends StatelessWidget {
  /// Key of the close X.
  static const closeKey = Key('markup_form_close');

  /// Key of the total.
  static const totalKey = Key('markup_form_total');

  /// Key of the Overall and Per category buttons.
  static const tabsKey = Key('markup_form_tabs');

  /// Key of the Overall field.
  static const overallFieldKey = Key('markup_form_overall_field');

  /// Key of the hint row.
  static const hintKey = Key('markup_form_hint');

  /// Key of the note under a dollar amount.
  static const noteKey = Key('markup_form_note');

  /// Key of the preset chip that shows [percent].
  static Key presetKey(int percent) => Key('markup_form_preset_$percent');

  /// Key of the field of [category].
  static Key rowFieldKey(MarkupCategory category) =>
      Key('markup_form_row_${category.name}');

  /// Whether the document shows the markup as its own line.
  final bool showMarkup;

  /// Called with the markup to save when Apply is tapped.
  final ValueChanged<AppliedMarkup> onApply;

  /// Called when the X is tapped.
  final VoidCallback onClose;

  /// Creates the form.
  const MarkupFormSheet({
    super.key,
    required this.showMarkup,
    required this.onApply,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MarkupFormBloc, MarkupFormState>(
      builder: (context, state) {
        final l10n = context.l10n;
        final colors = context.colorTheme;
        final bloc = context.read<MarkupFormBloc>();
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.pageBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: CoreShadows.medium,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(context, state),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: CoreSpacing.space4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // TODO: [CA-1692] full-width CoreSelectButton https://ripplearc.youtrack.cloud/issue/CA-1692
                        Semantics(
                          label: l10n.markupTabsLabel,
                          child: CoreSelectButton(
                            key: tabsKey,
                            tabs: [
                              l10n.markupTabOverall,
                              l10n.markupTabPerCategory,
                            ],
                            selectedIndex: state.mode == MarkupMode.overall
                                ? 0
                                : 1,
                            onChanged: (index) => bloc.add(
                              MarkupFormTabSelected(
                                index == 0
                                    ? MarkupMode.overall
                                    : MarkupMode.perCategory,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: CoreSpacing.space3),
                        if (state.mode == MarkupMode.overall)
                          _overall(context, state)
                        else
                          _rows(context, state),
                        const SizedBox(height: CoreSpacing.space3),
                      ],
                    ),
                  ),
                ),
                // TODO: [CA-1694] hide the Clear button so Apply fills the width https://ripplearc.youtrack.cloud/issue/CA-1694
                CoreNumberKeypad(
                  onDigitPressed: (digit) =>
                      bloc.add(MarkupFormKeyPressed('$digit')),
                  onDecimalPressed: () =>
                      bloc.add(const MarkupFormKeyPressed('.')),
                  onBackspacePressed: () =>
                      bloc.add(const MarkupFormBackspacePressed()),
                  onClearPressed: () => bloc.add(const MarkupFormCleared()),
                  onConfirmPressed: () => onApply(state.applied),
                  clearLabel: l10n.markupFormClear,
                  confirmLabel: l10n.markupFormApply,
                  isConfirmEnabled: state.canApply,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, MarkupFormState state) {
    final l10n = context.l10n;
    final colors = context.colorTheme;
    final charge = state.charge;
    final total = MarkupSheetFormatter.money(charge.chargeCents);
    final costLine = charge.markupCents == 0
        ? l10n.markupFormCostAndNoMarkup(
            MarkupSheetFormatter.money(charge.costCents),
          )
        : l10n.markupFormCostAndMarkup(
            MarkupSheetFormatter.money(charge.costCents),
            MarkupSheetFormatter.money(charge.markupCents),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CoreSpacing.space4,
        CoreSpacing.space2,
        CoreSpacing.space2,
        CoreSpacing.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.markupSheetTitle,
                    style: context.textTheme.titleMediumSemiBold.copyWith(
                      color: colors.textHeadline,
                    ),
                  ),
                ),
              ),
              CoreIconWidget(
                key: closeKey,
                icon: CoreIcons.cross,
                size: CoreIconSize.size24,
                color: colors.iconDark,
                padding: const EdgeInsets.all(CoreSpacing.space3),
                semanticLabel: l10n.closeLabel,
                onTap: onClose,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: CoreSpacing.space2),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.backgroundBlueLight,
                borderRadius: BorderRadius.circular(CoreRadius.radius8),
              ),
              child: Padding(
                padding: const EdgeInsets.all(CoreSpacing.space3),
                child: Semantics(
                  label: l10n.markupFormTotal(total),
                  excludeSemantics: true,
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.estimateTotalLabel,
                          style: context.textTheme.bodySmallRegular.copyWith(
                            color: colors.textBody,
                          ),
                        ),
                        Text(
                          total,
                          key: totalKey,
                          style: context.textTheme.titleLargeSemiBold.copyWith(
                            color: colors.textHeadline,
                          ),
                        ),
                        Text(
                          costLine,
                          style: context.textTheme.bodyMediumRegular.copyWith(
                            color: colors.textBody,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _overall(BuildContext context, MarkupFormState state) {
    final bloc = context.read<MarkupFormBloc>();
    final overall = state.overall;
    final percentKind = overall.kind == MarkupFieldKind.percent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MarkupValueField(
          key: overallFieldKey,
          label: percentKind
              ? context.l10n.markupFormRateLabel
              : context.l10n.markupFormAmountLabel,
          draft: overall,
          hasFocus: state.isFocusOnOverall,
          onTap: () => bloc.add(const MarkupFormFieldFocused()),
          onKind: (kind) => bloc.add(MarkupFormKindSelected(kind)),
        ),
        if (state.isFocusOnOverall) _hint(context, state),
        if (percentKind) ...[
          const SizedBox(height: CoreSpacing.space3),
          // TODO: [CA-1695] the presets and the selected preset come from the bloc https://ripplearc.youtrack.cloud/issue/CA-1695
          LayoutBuilder(
            builder: (context, constraints) {
              const presets = [0, 10, 15, 20];
              const gap = CoreSpacing.space2;
              final width =
                  (constraints.maxWidth - gap * (presets.length - 1)) /
                  presets.length;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final percent in presets)
                    SizedBox(
                      width: width,
                      child: MarkupChoiceChip(
                        key: presetKey(percent),
                        label: '$percent%',
                        isSelected:
                            overall.rate == PercentMarkupRate(percent * 1.0) &&
                            overall.text.isNotEmpty,
                        onTap: () => bloc.add(MarkupFormPresetTapped(percent)),
                      ),
                    ),
                ],
              );
            },
          ),
        ] else ...[
          const SizedBox(height: CoreSpacing.space2),
          Text(
            key: noteKey,
            MarkupSheetFormatter.dollarNote(
              context.l10n,
              showMarkup: showMarkup,
              cents: MarkupFieldValidator.amountCents(overall.amountText) ?? 0,
            ),
            style: context.textTheme.bodyMediumRegular.copyWith(
              color: context.colorTheme.textBody,
            ),
          ),
        ],
      ],
    );
  }

  Widget _rows(BuildContext context, MarkupFormState state) {
    final l10n = context.l10n;
    final colors = context.colorTheme;
    final bloc = context.read<MarkupFormBloc>();
    final charges = state.categoryCharges;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in state.rows.entries) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: colors.lineMid),
              borderRadius: BorderRadius.circular(CoreRadius.radius8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(CoreSpacing.space3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              MarkupSheetFormatter.categoryName(
                                l10n,
                                entry.key,
                              ),
                              style: context.textTheme.bodyMediumSemiBold
                                  .copyWith(color: colors.textHeadline),
                            ),
                            if (charges[entry.key] case final charge?) ...[
                              Text(
                                l10n.markupFormRowCost(
                                  MarkupSheetFormatter.money(charge.costCents),
                                ),
                                style: context.textTheme.bodySmallRegular
                                    .copyWith(color: colors.textBody),
                              ),
                              if (charge.markupCents != 0)
                                Text(
                                  l10n.markupFormRowMarkup(
                                    MarkupSheetFormatter.money(
                                      charge.markupCents,
                                    ),
                                  ),
                                  style: context.textTheme.bodySmallRegular
                                      .copyWith(color: colors.textBody),
                                ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: CoreSpacing.space2),
                      Expanded(
                        flex: 3,
                        child: _MarkupValueField(
                          key: rowFieldKey(entry.key),
                          label: entry.value.kind == MarkupFieldKind.percent
                              ? l10n.markupFormRateLabel
                              : l10n.markupFormAmountLabel,
                          draft: entry.value,
                          hasFocus: state.focus == entry.key,
                          onTap: () =>
                              bloc.add(MarkupFormFieldFocused(entry.key)),
                          onKind: (kind) =>
                              bloc.add(MarkupFormKindSelected(kind, entry.key)),
                        ),
                      ),
                    ],
                  ),
                  if (state.focus == entry.key) _hint(context, state),
                ],
              ),
            ),
          ),
          const SizedBox(height: CoreSpacing.space3),
        ],
      ],
    );
  }

  Widget _hint(BuildContext context, MarkupFormState state) {
    final hint = state.hint;
    if (hint == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final colors = context.colorTheme;
    return Padding(
      padding: const EdgeInsets.only(top: CoreSpacing.space2),
      child: Semantics(
        liveRegion: true,
        child: Row(
          key: hintKey,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CoreIconWidget(
              icon: CoreIcons.info,
              size: CoreIconSize.size16,
              color: colors.iconGrayDark,
            ),
            const SizedBox(width: CoreSpacing.space2),
            Expanded(
              child: Text(
                _hintText(l10n, hint),
                style: context.textTheme.bodySmallRegular.copyWith(
                  color: colors.textBody,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _hintText(AppLocalizations l10n, MarkupFieldHint hint) =>
      switch (hint) {
        MarkupFieldHint.rateTooLarge => l10n.markupHintRateTooLarge,
        MarkupFieldHint.rateTooManyDecimals => l10n.markupHintRateDecimals,
        MarkupFieldHint.amountTooLarge => l10n.markupHintAmountTooLarge,
        MarkupFieldHint.amountTooManyDecimals => l10n.markupHintAmountDecimals,
      };
}

/// A value shown in the normal text look, with the % or $ buttons beside it.
///
/// The system keyboard never opens: the number pad types into the draft.
class _MarkupValueField extends StatelessWidget {
  static const kindButtonsKey = Key('markup_form_kind_buttons');

  const _MarkupValueField({
    super.key,
    required this.label,
    required this.draft,
    required this.hasFocus,
    required this.onTap,
    required this.onKind,
  });

  final String label;
  final MarkupFieldDraft draft;
  final bool hasFocus;
  final VoidCallback onTap;
  final ValueChanged<MarkupFieldKind> onKind;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final isPercent = draft.kind == MarkupFieldKind.percent;
    final text = draft.text;
    final shown = text.isEmpty
        ? (isPercent ? '0%' : r'$0.00')
        : (isPercent ? '$text%' : '\$$text');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          flex: 3,
          child: Semantics(
            label: label,
            value: shown,
            textField: true,
            onTap: onTap,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: hasFocus ? colors.outlineFocus : colors.lineMid,
                    width: hasFocus ? 2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(CoreRadius.radius8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: CoreSpacing.space3,
                    vertical: CoreSpacing.space2,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: context.textTheme.bodySmallRegular.copyWith(
                          color: colors.textBody,
                        ),
                      ),
                      Text(
                        shown,
                        style: context.textTheme.titleMediumSemiBold.copyWith(
                          color: text.isEmpty
                              ? colors.textDisable
                              : colors.textDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: CoreSpacing.space2),
        Expanded(
          flex: 2,
          child: Semantics(
            label: context.l10n.markupKindLabel,
            child: CoreSelectButton(
              key: kindButtonsKey,
              tabs: const ['%', r'$'],
              selectedIndex: isPercent ? 0 : 1,
              onChanged: (index) => onKind(
                index == 0 ? MarkupFieldKind.percent : MarkupFieldKind.amount,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
