import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/validators/markup_field_validator.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_form_bloc/markup_form_bloc.dart';
import 'package:construculator/features/preview/presentation/helpers/markup_sheet_formatter.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_choice_chip.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_field_layout.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The markup form: the total, the Overall and Per category tabs, their
/// fields and the number pad with Apply.
///
/// The form changes nothing on the estimate. [onApply] receives the markup to
/// save, and [onClose] is called by the X.
class MarkupFormSheet extends StatefulWidget {
  /// Key of the close X.
  static const closeKey = Key('markup_form_close');

  /// Key of the part that scrolls between the header and the number pad.
  static const fieldsKey = Key('markup_form_fields');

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
  State<MarkupFormSheet> createState() => _MarkupFormSheetState();
}

class _MarkupFormSheetState extends State<MarkupFormSheet> {
  final _sheetKey = GlobalKey();
  final _headerKey = GlobalKey();
  final _padKey = GlobalKey();
  final _overallKey = GlobalKey();
  final _rowKeys = {
    for (final category in MarkupCategory.values) category: GlobalKey(),
  };

  bool _headerScrolls = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.of(context);
    // Until the parts are measured, a header that scrolls cannot overflow a
    // short phone.
    _headerScrolls = true;
  }

  double _heightOf(GlobalKey key) => key.currentContext?.size?.height ?? 0;

  void _fitToFocusedField(MarkupFormState state) {
    final sheet = _sheetKey.currentContext?.findRenderObject();
    final focusedKey = state.isFocusOnOverall
        ? _overallKey
        : _rowKeys[state.focus];
    final unfocusedKey = state.mode == MarkupMode.overall
        ? _overallKey
        : _rowKeys[state.categories.firstOrNull];
    final fieldKey = focusedKey ?? unfocusedKey;
    final field = fieldKey?.currentContext?.findRenderObject();
    if (!mounted || fieldKey == null || field == null || sheet is! RenderBox) {
      return;
    }
    final fieldHeight = _heightOf(fieldKey) + CoreSpacing.space2;
    final room =
        sheet.constraints.maxHeight -
        _heightOf(_headerKey) -
        _heightOf(_padKey);
    final headerScrolls = room < fieldHeight;
    if (headerScrolls != _headerScrolls) {
      setState(() => _headerScrolls = headerScrolls);
      return;
    }
    if (focusedKey == null) return;
    field.showOnScreen(rect: Offset.zero & Size(sheet.size.width, fieldHeight));
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MarkupFormBloc, MarkupFormState>(
      builder: (context, state) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _fitToFocusedField(state),
        );
        final l10n = context.l10n;
        final colors = context.colorTheme;
        final bloc = context.read<MarkupFormBloc>();
        final header = KeyedSubtree(
          key: _headerKey,
          child: _header(context, state),
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.pageBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: CoreShadows.medium,
          ),
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: CoreSpacing.space7),
            child: Column(
              key: _sheetKey,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_headerScrolls) header,
                Flexible(
                  key: MarkupFormSheet.fieldsKey,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_headerScrolls) header,
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: CoreSpacing.space4,
                          ),
                          child: _fields(context, state),
                        ),
                      ],
                    ),
                  ),
                ),
                // TODO: [CA-1694] hide the Clear button so Apply fills the width https://ripplearc.youtrack.cloud/issue/CA-1694
                CoreNumberKeypad(
                  key: _padKey,
                  onDigitPressed: (digit) =>
                      bloc.add(MarkupFormKeyPressed('$digit')),
                  onDecimalPressed: () =>
                      bloc.add(const MarkupFormKeyPressed('.')),
                  onBackspacePressed: () =>
                      bloc.add(const MarkupFormBackspacePressed()),
                  onClearPressed: () => bloc.add(const MarkupFormCleared()),
                  onConfirmPressed: () => widget.onApply(state.applied),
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

  Widget _fields(BuildContext context, MarkupFormState state) {
    final l10n = context.l10n;
    final bloc = context.read<MarkupFormBloc>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // TODO: [CA-1692] full-width CoreSelectButton https://ripplearc.youtrack.cloud/issue/CA-1692
        Semantics(
          label: l10n.markupTabsLabel,
          child: CoreSelectButton(
            key: MarkupFormSheet.tabsKey,
            tabs: [l10n.markupTabOverall, l10n.markupTabPerCategory],
            selectedIndex: state.mode == MarkupMode.overall ? 0 : 1,
            onChanged: (index) => bloc.add(
              MarkupFormTabSelected(
                index == 0 ? MarkupMode.overall : MarkupMode.perCategory,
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
        0,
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
                key: MarkupFormSheet.closeKey,
                icon: CoreIcons.cross,
                size: CoreIconSize.size24,
                color: colors.iconGrayMid,
                padding: const EdgeInsets.all(CoreSpacing.space3),
                semanticLabel: l10n.closeLabel,
                onTap: widget.onClose,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: CoreSpacing.space4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.backgroundBlueLight,
                borderRadius: BorderRadius.circular(CoreRadius.radius8),
              ),
              child: Padding(
                padding: const EdgeInsets.all(CoreSpacing.space4),
                child: Semantics(
                  label: '${l10n.markupFormTotal(total)}\n$costLine',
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
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            total,
                            key: MarkupFormSheet.totalKey,
                            style: context.textTheme.headlineMediumSemiBold
                                .copyWith(color: colors.textLink),
                          ),
                        ),
                        Text(
                          costLine,
                          style: context.textTheme.bodySmallRegular.copyWith(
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
        KeyedSubtree(
          key: _overallKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final lines = [
                    MarkupFieldLine(
                      percentKind
                          ? context.l10n.markupFormRateLabel
                          : context.l10n.markupFormAmountLabel,
                      context.textTheme.bodyMediumRegular.copyWith(
                        color: context.colorTheme.textHeadline,
                      ),
                    ),
                  ];
                  return _MarkupValueBox(
                    fieldKey: MarkupFormSheet.overallFieldKey,
                    label: lines.first.text,
                    lines: lines,
                    layout: MarkupFieldLayout.fitting(
                      context,
                      width: constraints.maxWidth,
                      fields: [lines],
                    ),
                    draft: overall,
                    hasFocus: state.isFocusOnOverall,
                    onTap: () => bloc.add(const MarkupFormFieldFocused()),
                    onKind: (kind) => bloc.add(MarkupFormKindSelected(kind)),
                  );
                },
              ),
              if (state.isFocusOnOverall) _hint(context, state),
            ],
          ),
        ),
        if (percentKind) ...[
          const SizedBox(height: CoreSpacing.space5),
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
                        key: MarkupFormSheet.presetKey(percent),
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
            key: MarkupFormSheet.noteKey,
            MarkupSheetFormatter.dollarNote(
              context.l10n,
              showMarkup: widget.showMarkup,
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
    final bloc = context.read<MarkupFormBloc>();
    final lines = {
      for (final category in state.rows.keys)
        category: _rowLines(context, category, state.categoryCharges[category]),
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = MarkupFieldLayout.fitting(
          context,
          width: constraints.maxWidth,
          fields: lines.values.toList(),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final MapEntry(key: category, value: draft)
                in state.rows.entries) ...[
              KeyedSubtree(
                key: _rowKeys[category],
                child: _MarkupValueBox(
                  fieldKey: MarkupFormSheet.rowFieldKey(category),
                  label: draft.kind == MarkupFieldKind.percent
                      ? l10n.markupFormRateLabel
                      : l10n.markupFormAmountLabel,
                  lines: lines[category] ?? const [],
                  layout: layout,
                  draft: draft,
                  hasFocus: state.focus == category,
                  onTap: () => bloc.add(MarkupFormFieldFocused(category)),
                  onKind: (kind) =>
                      bloc.add(MarkupFormKindSelected(kind, category)),
                  footer: state.focus == category
                      ? _hint(context, state)
                      : null,
                ),
              ),
              const SizedBox(height: CoreSpacing.space2),
            ],
          ],
        );
      },
    );
  }

  List<MarkupFieldLine> _rowLines(
    BuildContext context,
    MarkupCategory category,
    MarkupCategoryCharge? charge,
  ) {
    final l10n = context.l10n;
    final colors = context.colorTheme;
    final detail = context.textTheme.bodySmallRegular.copyWith(
      color: colors.textBody,
    );
    return [
      MarkupFieldLine(
        MarkupSheetFormatter.categoryName(l10n, category),
        context.textTheme.bodyMediumRegular.copyWith(
          color: colors.textHeadline,
        ),
      ),
      if (charge != null) ...[
        MarkupFieldLine(
          l10n.markupFormRowCost(MarkupSheetFormatter.money(charge.costCents)),
          detail,
        ),
        if (charge.markupCents != 0)
          MarkupFieldLine(
            l10n.markupFormRowMarkup(
              MarkupSheetFormatter.money(charge.markupCents),
            ),
            detail,
          ),
      ],
    ];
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
          key: MarkupFormSheet.hintKey,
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

class _MarkupValueBox extends StatelessWidget {
  static const kindButtonsKey = Key('markup_form_kind_buttons');

  const _MarkupValueBox({
    required this.fieldKey,
    required this.label,
    required this.lines,
    required this.layout,
    required this.draft,
    required this.hasFocus,
    required this.onTap,
    required this.onKind,
    this.footer,
  });

  final Key fieldKey;
  final String label;
  final List<MarkupFieldLine> lines;
  final MarkupFieldLayout layout;
  final MarkupFieldDraft draft;
  final bool hasFocus;
  final VoidCallback onTap;
  final ValueChanged<MarkupFieldKind> onKind;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final isPercent = draft.kind == MarkupFieldKind.percent;
    final text = draft.text;
    final shown = text.isEmpty
        ? (isPercent ? '0%' : r'$0.00')
        : (isPercent ? '$text%' : '\$$text');
    final spokenLines = [
      for (final line in lines)
        if (line.text != label) line.text,
    ];
    final sign = TextSpan(
      text: isPercent ? '%' : r'$',
      style: text.isEmpty
          ? null
          : context.textTheme.titleMediumSemiBold.copyWith(
              color: colors.textBody,
            ),
    );
    final number = TextSpan(
      text: text.isEmpty ? (isPercent ? '0' : '0.00') : text,
    );
    final value = Text.rich(
      TextSpan(children: isPercent ? [number, sign] : [sign, number]),
      softWrap: false,
      style: context.textTheme.titleMediumSemiBold.copyWith(
        color: text.isEmpty ? colors.textDisable : colors.textDark,
      ),
    );
    final buttons = Semantics(
      container: true,
      label: context.l10n.markupKindLabel,
      sortKey: const OrdinalSortKey(1),
      child: CoreSelectButton(
        key: kindButtonsKey,
        tabs: MarkupFieldLayout.kindLabels,
        selectedIndex: isPercent ? 0 : 1,
        onChanged: (index) => onKind(
          index == 0 ? MarkupFieldKind.percent : MarkupFieldKind.amount,
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: hasFocus ? colors.backgroundBlueLight : null,
            border: Border.all(
              color: hasFocus ? colors.outlineFocus : colors.lineMid,
              width: hasFocus ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(CoreRadius.radius8),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  container: true,
                  sortKey: const OrdinalSortKey(0),
                  label: [label, ...spokenLines].join('\n'),
                  value: shown,
                  textField: true,
                  onTap: onTap,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(MarkupFieldLayout.padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KeyedSubtree(
                      key: fieldKey,
                      child: layout == MarkupFieldLayout.sideBySide
                          ? _sideBySide(value, buttons)
                          : _stacked(value, buttons),
                    ),
                    if (footer case final footer?)
                      Semantics(
                        sortKey: const OrdinalSortKey(2),
                        child: footer,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sideBySide(Widget value, Widget buttons) => Row(
    children: [
      Expanded(child: _text(lines)),
      const SizedBox(width: MarkupFieldLayout.valueGap),
      ExcludeSemantics(child: value),
      const SizedBox(width: MarkupFieldLayout.buttonsGap),
      buttons,
    ],
  );

  Widget _stacked(Widget value, Widget buttons) {
    final name = _text(lines.take(1));
    final buttonsAtEnd = Align(
      alignment: AlignmentDirectional.centerEnd,
      child: buttons,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (layout == MarkupFieldLayout.stacked)
          Row(
            children: [
              Expanded(child: name),
              const SizedBox(width: MarkupFieldLayout.buttonsGap),
              buttons,
            ],
          )
        else ...[
          name,
          const SizedBox(height: CoreSpacing.space2),
          buttonsAtEnd,
          const SizedBox(height: CoreSpacing.space2),
        ],
        _text(lines.skip(1)),
        const SizedBox(height: CoreSpacing.space2),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: ExcludeSemantics(
            child: FittedBox(fit: BoxFit.scaleDown, child: value),
          ),
        ),
      ],
    );
  }

  Widget _text(Iterable<MarkupFieldLine> lines) => ExcludeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final line in lines) Text(line.text, style: line.style)],
    ),
  );
}
