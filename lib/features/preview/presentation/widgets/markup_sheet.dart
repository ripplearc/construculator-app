import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/mappers/overall_chips_mapper.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/features/preview/presentation/helpers/markup_sheet_formatter.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_choice_chip.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The Markup sheet at the bottom of the Preview page.
///
/// It has two heights. Collapsed it shows the header with the markup and its
/// amount. Expanded it also shows the Overall and Per category buttons, the
/// chips, the switch "Show markup as its own line" and the sentence with the
/// cost and the total. A tap or a drag on the header switches the height.
///
/// [footer] stays under the sheet at both heights. [clientName] is null when
/// the document has no name yet.
// TODO: [CA-1505] mount the sheet on the Preview page with "Continue to send" as the footer https://ripplearc.youtrack.cloud/issue/CA-1505
class MarkupSheet extends StatefulWidget {
  /// Key of the header row, so tests can find it.
  static const headerKey = Key('markup_sheet_header');

  /// Key of the Overall and Per category buttons.
  static const tabsKey = Key('markup_sheet_tabs');

  /// Key of the switch "Show markup as its own line".
  static const switchKey = Key('markup_sheet_switch');

  /// Key of the sheet, which holds the white page with its round top corners.
  static const sheetKey = Key('markup_sheet');

  /// Key of the arrow in the header.
  static const headerArrowKey = Key('markup_sheet_header_arrow');

  /// Key of the header value.
  static const headerValueKey = Key('markup_sheet_header_value');

  /// Key of the label of the switch.
  static const switchLabelKey = Key('markup_sheet_switch_label');

  /// Key of the sentence under the switch.
  static const sentenceKey = Key('markup_sheet_sentence');

  /// Key of the percentage chip that shows [percent].
  static Key percentChipKey(double percent) =>
      Key('markup_chip_percent_$percent');

  /// Key of the "$ amount" chip.
  static const amountChipKey = Key('markup_chip_amount');

  /// Key of the "Other %" chip.
  static const otherPercentChipKey = Key('markup_chip_other_percent');

  /// Key of the chip of [category].
  static Key categoryChipKey(String category) =>
      Key('markup_chip_category_$category');

  /// The name under "Prepared for", or null while the document has none.
  final String? clientName;

  /// The widget under the sheet, or null.
  final Widget? footer;

  /// Creates the sheet.
  const MarkupSheet({super.key, this.clientName, this.footer});

  @override
  State<MarkupSheet> createState() => _MarkupSheetState();
}

class _MarkupSheetState extends State<MarkupSheet> {
  static const _snapDistance = 24.0;
  static const _disabledOpacity = 0.4;
  double _dragged = 0;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MarkupSheetBloc, MarkupSheetState>(
      builder: (context, state) {
        // The Preview page owns the loading and failure screens.
        if (state is! MarkupSheetLoaded) return const SizedBox.shrink();
        final colors = context.colorTheme;
        final footer = widget.footer;
        return DecoratedBox(
          key: MarkupSheet.sheetKey,
          decoration: BoxDecoration(
            color: colors.pageBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: CoreShadows.medium,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _header(context, state),
                if (state.height == MarkupSheetHeight.expanded)
                  Flexible(
                    child: SingleChildScrollView(child: _body(context, state)),
                  ),
                ?footer,
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, MarkupSheetLoaded state) {
    final l10n = context.l10n;
    final colors = context.colorTheme;
    final bloc = context.read<MarkupSheetBloc>();
    return Semantics(
      button: true,
      expanded: state.height == MarkupSheetHeight.expanded,
      child: GestureDetector(
        key: MarkupSheet.headerKey,
        behavior: HitTestBehavior.opaque,
        onTap: () => bloc.add(const MarkupSheetHeightToggled()),
        onVerticalDragStart: (_) => _dragged = 0,
        onVerticalDragUpdate: (details) => _dragged += details.delta.dy,
        onVerticalDragEnd: (_) {
          if (_dragged.abs() < _snapDistance) return;
          bloc.add(
            MarkupSheetHeightSet(
              _dragged < 0
                  ? MarkupSheetHeight.expanded
                  : MarkupSheetHeight.collapsed,
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            CoreSpacing.space4,
            CoreSpacing.space2,
            CoreSpacing.space4,
            CoreSpacing.space3,
          ),
          child: Column(
            children: [
              Container(
                width: CoreSpacing.space10,
                height: CoreSpacing.space1,
                decoration: BoxDecoration(
                  color: colors.lineMid,
                  borderRadius: BorderRadius.circular(CoreRadius.radius6),
                ),
              ),
              const SizedBox(height: CoreSpacing.space2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    l10n.markupSheetTitle,
                    style: context.textTheme.bodyMediumSemiBold.copyWith(
                      color: colors.textHeadline,
                    ),
                  ),
                  const SizedBox(width: CoreSpacing.space3),
                  Expanded(
                    child: Text(
                      MarkupSheetFormatter.header(l10n, state),
                      key: MarkupSheet.headerValueKey,
                      textAlign: TextAlign.end,
                      style: context.textTheme.bodyMediumSemiBold.copyWith(
                        color: colors.textLink,
                      ),
                    ),
                  ),
                  const SizedBox(width: CoreSpacing.space1),
                  CoreIconWidget(
                    key: MarkupSheet.headerArrowKey,
                    icon: state.height == MarkupSheetHeight.expanded
                        ? CoreMaterialIcons.arrowDown
                        : CoreMaterialIcons.arrowUp,
                    size: CoreIconSize.size20,
                    color: colors.iconGrayMid,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, MarkupSheetLoaded state) {
    final l10n = context.l10n;
    final colors = context.colorTheme;
    final bloc = context.read<MarkupSheetBloc>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CoreSpacing.space4,
        0,
        CoreSpacing.space4,
        CoreSpacing.space3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // TODO: [CA-1692] full-width CoreSelectButton https://ripplearc.youtrack.cloud/issue/CA-1692
          Semantics(
            label: l10n.markupTabsLabel,
            child: CoreSelectButton(
              key: MarkupSheet.tabsKey,
              tabs: [l10n.markupTabOverall, l10n.markupTabPerCategory],
              selectedIndex: state.markup.mode == MarkupMode.overall ? 0 : 1,
              onChanged: (index) => bloc.add(
                index == 0
                    ? const MarkupOverallTabTapped()
                    : const MarkupPerCategoryTabTapped(),
              ),
            ),
          ),
          const SizedBox(height: CoreSpacing.space3),
          _chips(context, state),
          const SizedBox(height: CoreSpacing.space3),
          MergeSemantics(
            child: Semantics(
              label: l10n.markupSwitchLabel,
              toggled: state.showMarkup,
              enabled: state.isSwitchEnabled,
              child: Row(
                children: [
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        l10n.markupSwitchLabel,
                        key: MarkupSheet.switchLabelKey,
                        style: context.textTheme.bodyMediumRegular.copyWith(
                          color: state.isSwitchEnabled
                              ? colors.textDark
                              : colors.textDisable,
                        ),
                      ),
                    ),
                  ),
                  // TODO: [CA-1342] use the disabled state of CoreSwitch, a null onChanged. https://ripplearc.youtrack.cloud/issue/CA-1342
                  Opacity(
                    opacity: state.isSwitchEnabled ? 1 : _disabledOpacity,
                    child: CoreSwitch(
                      key: MarkupSheet.switchKey,
                      value: state.showMarkup,
                      onChanged: (value) {
                        if (state.isSwitchEnabled) {
                          bloc.add(MarkupSwitchTapped(value));
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: CoreSpacing.space2),
          Text(
            MarkupSheetFormatter.sentence(
              l10n,
              state,
              clientName: widget.clientName,
            ),
            key: MarkupSheet.sentenceKey,
            style: context.textTheme.bodyMediumRegular.copyWith(
              color: colors.textDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chips(BuildContext context, MarkupSheetLoaded state) {
    final l10n = context.l10n;
    final bloc = context.read<MarkupSheetBloc>();
    final chips = state.markup.mode == MarkupMode.perCategory
        ? [
            for (final entry in state.categoryRates.entries)
              MarkupChoiceChip(
                key: MarkupSheet.categoryChipKey(entry.key.name),
                label: MarkupSheetFormatter.categoryName(l10n, entry.key),
                detail: MarkupSheetFormatter.chipRate(entry.value),
                isSelected: true,
                onTap: () => bloc.add(MarkupCategoryChipTapped(entry.key)),
              ),
          ]
        : [
            for (final chip in state.overallChips)
              switch (chip.kind) {
                OverallChipKind.percent => MarkupChoiceChip(
                  key: MarkupSheet.percentChipKey(chip.percent ?? 0),
                  label: MarkupSheetFormatter.rate(
                    PercentMarkupRate(chip.percent ?? 0),
                  ),
                  isSelected: chip.isSelected,
                  onTap: () =>
                      bloc.add(MarkupPercentChipTapped(chip.percent ?? 0)),
                ),
                OverallChipKind.amount => MarkupChoiceChip(
                  key: MarkupSheet.amountChipKey,
                  label: l10n.markupChipDollarAmount,
                  isSelected: chip.isSelected,
                  onTap: () => bloc.add(const MarkupAmountChipTapped()),
                ),
                OverallChipKind.otherPercent => MarkupChoiceChip(
                  key: MarkupSheet.otherPercentChipKey,
                  label: l10n.markupChipOtherPercent,
                  isSelected: false,
                  onTap: () => bloc.add(const MarkupOtherPercentChipTapped()),
                ),
              },
          ];
    return LayoutBuilder(
      builder: (context, constraints) {
        const columns = 3;
        const gap = CoreSpacing.space2;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final chip in chips) SizedBox(width: width, child: chip),
          ],
        );
      },
    );
  }
}
