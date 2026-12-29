import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/presentation/bloc/equipment_cost_form_bloc/equipment_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_item_mode_toggle.dart';
import 'package:construculator/features/estimation/presentation/widgets/discard_line_guard.dart';
import 'package:construculator/features/estimation/presentation/widgets/equipment_add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/equipment_cost_form_fields.dart';
import 'package:construculator/features/estimation/presentation/widgets/labour_cost_form_fields.dart';
import 'package:construculator/features/estimation/presentation/widgets/material_add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/material_cost_form_fields.dart';
import 'package:construculator/features/estimation/presentation/widgets/number_pad_session.dart';
import 'package:construculator/features/estimation/presentation/widgets/number_pad_sheet_layout.dart';
import 'package:construculator/features/estimation/presentation/widgets/recalled_rate_subtitle.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

class CostItemFormScreen extends StatefulWidget {
  final CostItemType type;
  final String estimationId;
  final AppRouter router;

  /// Backs the equipment form's "Save as my rate" and look-up-a-rate
  /// features. Only exercised when [type] is equipment, but taken uniformly
  /// across all three item types to match [router]'s existing pattern
  /// rather than special-casing this one type at every call site.
  final YourRatesBloc Function() yourRatesBlocFactory;

  /// When true, renders as plain content for a [CoreQuickSheet] (a back
  /// arrow + title header row instead of a [Scaffold]/[CoreAppBar]) rather
  /// than a full-screen route. Material and Equipment open as sheets over
  /// the estimate details screen, as the storyboard draws them (CUJ 4, CUJ 6).
  /// Labor still opens full screen. CUJ 5 draws it as a sheet too, so this
  /// default (false) is the current state, not the design.
  final bool presentAsSheet;

  /// A rate already picked on the "Your recents" screen before this form
  /// opened. Forwarded to [EquipmentCostFormFields] or
  /// [MaterialCostFormFields]. Ignored for [CostItemType.labor].
  final YourRateEntry? initialRateEntry;

  /// A name typed on the Your recents search before this form opened.
  /// Forwarded to [EquipmentCostFormFields] or [MaterialCostFormFields].
  /// Ignored for [CostItemType.labor].
  final String? initialName;

  /// Backs the equipment form's "Save as my rate" timestamp. Same
  /// not-a-module-file reasoning as [yourRatesBlocFactory].
  final Clock clock;

  /// The estimate the equipment sheet adds to; its name and total fill the
  /// "Adds to this estimate" card. Null while the estimate has not loaded or
  /// failed to load. The sheet works without it and the card shows a dash
  /// for the estimate total.
  final CostEstimate? estimate;

  /// The equipment line already on the estimate that this form edits, or
  /// `null` when the form adds a new line.
  final EquipmentCostItem? editedEquipmentItem;

  /// The material line already on the estimate that this form edits, or
  /// `null` when the form adds a new line.
  final MaterialCostItem? editedMaterialItem;

  /// The unfinished material line the form opens on, filled in as it was
  /// left, or `null` otherwise. Forwarded to [MaterialCostFormFields].
  final UnfinishedCostLine? unfinishedMaterialLine;

  /// Key of the line drawn under the material sheet's title while its form
  /// is scrolled.
  static const scrolledLineKey = Key('cost_item_form_scrolled_line');

  const CostItemFormScreen({
    super.key,
    required this.type,
    required this.estimationId,
    required this.router,
    required this.yourRatesBlocFactory,
    this.presentAsSheet = false,
    this.initialRateEntry,
    this.initialName,
    required this.clock,
    this.estimate,
    this.editedEquipmentItem,
    this.editedMaterialItem,
    this.unfinishedMaterialLine,
  });

  @override
  State<CostItemFormScreen> createState() => _CostItemFormScreenState();
}

class _CostItemFormScreenState extends State<CostItemFormScreen> {
  bool _fromCostFile = false;
  double _total = 0;
  bool _canSave = false;

  final _numberPad = ValueNotifier<NumberPadSession?>(null);

  final _materialFieldsKey = GlobalKey();

  final _isFormScrolled = ValueNotifier(false);

  final _tallestFieldRow = ValueNotifier<double>(0);

  @override
  void dispose() {
    _numberPad.dispose();
    _isFormScrolled.dispose();
    _tallestFieldRow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorTheme = context.colorTheme;
    if (widget.presentAsSheet) {
      return switch (widget.type) {
        CostItemType.material => ValueListenableBuilder(
          valueListenable: _numberPad,
          builder: (context, numberPad, _) =>
              DiscardLineGuard<MaterialCostFormBloc, MaterialCostFormState>(
                hasUnsavedChanges: (state) =>
                    (state is MaterialCostFormEditing ||
                        state is MaterialCostFormFailure) &&
                    state.data.hasUnsavedChanges,
                itemNameOf: (state) => state.data.lineName,
                isSaveRunning: (state) => state.data.isRateSaveRunning,
                savedLineTotalOf: (state) =>
                    state.data.editedItem?.itemTotalCost,
                keptDefaultOf: (state) => state.data.savedDefaultRate,
                isOwnKeyboardUp: numberPad != null,
                onDiscarded: () => context.read<MaterialCostFormBloc>().add(
                  const MaterialCostFormDiscarded(),
                ),
                child: _buildSheet(context, numberPad: numberPad),
              ),
        ),
        CostItemType.equipment =>
          DiscardLineGuard<EquipmentCostFormBloc, EquipmentCostFormState>(
            hasUnsavedChanges: (state) =>
                (state is EquipmentCostFormEditing ||
                    state is EquipmentCostFormFailure) &&
                state.formData.hasUnsavedChanges,
            itemNameOf: (state) => state.formData.lineName,
            isSaveRunning: (state) => state.formData.isRateSaveRunning,
            savedLineTotalOf: (state) =>
                state.formData.editedItem?.itemTotalCost,
            child: _buildSheet(context, numberPad: null),
          ),
        CostItemType.labor => _buildSheet(context, numberPad: null),
      };
    }
    return Scaffold(
      key: const Key('cost_item_form_screen'),
      backgroundColor: colorTheme.pageBackground,
      appBar: _buildAppBar(context),
      body: _buildBody(context),
      bottomNavigationBar: _buildBottomBar(context),
    );
  }

  Widget _buildSheet(
    BuildContext context, {
    required NumberPadSession? numberPad,
  }) {
    Widget footer(AddToEstimateFooterPart part) =>
        _buildSheetFooter(widget.estimate, numberPad, part);
    // A tap outside any field or button closes the pad, keeping the number
    // (storyboard CUJ 4, Keys up). Screen readers close it with back instead.
    Widget closesPad(Widget child) => GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onTap: numberPad == null
          ? null
          : () => FocusManager.instance.primaryFocus?.unfocus(),
      child: child,
    );
    final phoneKeyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    // Over the phone's own keyboard the card stays pinned, however short the
    // form gets.
    final alwaysPinsCard =
        widget.type != CostItemType.material ||
        (numberPad == null && phoneKeyboardHeight > 0);
    return ColoredBox(
      key: const Key('cost_item_form_screen'),
      color: sheetSurface(context),
      child: Padding(
        padding: EdgeInsets.only(bottom: phoneKeyboardHeight),
        child: alwaysPinsCard
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSheetHeader(context),
                  Flexible(child: _buildBody(context)),
                  footer(AddToEstimateFooterPart.all),
                ],
              )
            : ValueListenableBuilder(
                valueListenable: _tallestFieldRow,
                builder: (context, tallestFieldRow, _) => NumberPadSheetLayout(
                  header: closesPad(_buildSheetHeader(context)),
                  form: (scrollingPanel) => closesPad(
                    _buildBody(
                      context,
                      // The pinned card draws its own 16 dp gap, so the form
                      // drops its end gap.
                      trailing: scrollingPanel ?? const SizedBox.shrink(),
                    ),
                  ),
                  panel: closesPad(footer(AddToEstimateFooterPart.panel)),
                  controls: footer(AddToEstimateFooterPart.controls),
                  minFormHeight: tallestFieldRow + CoreSpacing.space3,
                ),
              ),
      ),
    );
  }

  Widget _buildSheetFooter(
    CostEstimate? estimate,
    NumberPadSession? numberPad,
    AddToEstimateFooterPart part,
  ) => switch (widget.type) {
    CostItemType.material => MaterialAddToEstimateFooter(
      estimateId: widget.estimationId,
      estimateName: estimate?.estimateName ?? '',
      estimateTotal: estimate?.totalCost,
      numberPad: numberPad,
      part: part,
    ),
    CostItemType.labor ||
    CostItemType.equipment => EquipmentAddToEstimateFooter(
      estimateId: widget.estimationId,
      estimateName: estimate?.estimateName ?? '',
      estimateTotal: estimate?.totalCost,
    ),
  };

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final colorTheme = context.colorTheme;
    final textTheme = context.textTheme;
    final l10n = context.l10n;
    return CoreAppBar(
      height: CoreSpacing.space12,
      padding: const EdgeInsets.only(
        top: CoreSpacing.space2,
        bottom: CoreSpacing.space2,
        right: CoreSpacing.space4,
      ),
      centerTitle: false,
      titleSpacing: CoreSpacing.space1,
      leading: CoreIconWidget(
        key: const Key('back_button'),
        icon: CoreIcons.cross,
        color: colorTheme.iconDark,
        padding: EdgeInsets.all(CoreSpacing.space3),
        size: 24,
        semanticLabel: l10n.closeLabel,
        onTap: widget.router.pop,
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              _screenTitle(context),
              style: textTheme.titleMediumSemiBold.copyWith(
                color: colorTheme.textHeadline,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // TODO: [CA-1458] Labor: edit an already-added line; the edit screen is not drawn yet.
          // https://ripplearc.youtrack.cloud/issue/CA-1458
          CoreIconWidget(
            key: const Key('edit_title_button'),
            icon: CoreIcons.edit,
            color: colorTheme.iconDark,
            padding: EdgeInsets.all(CoreSpacing.space2),
            size: 24,
            semanticLabel: l10n.editCostItemNameLabel,
          ),
        ],
      ),
    );
  }

  Widget _buildSheetHeader(BuildContext context) {
    final title = _screenTitle(context);
    if (widget.type == CostItemType.material) {
      return ValueListenableBuilder(
        valueListenable: _isFormScrolled,
        // Drawn over the title row's bottom edge, so it moves nothing.
        builder: (context, isScrolled, _) => Stack(
          children: [
            BlocBuilder<MaterialCostFormBloc, MaterialCostFormState>(
              builder: (context, state) => switch (state.data) {
                MaterialCostFormData(
                  quantityOnlyRate: YourRateEntry(
                    :final itemName,
                    :final rate,
                    :final unit?,
                  ),
                ) =>
                  SheetHeader(
                    title: itemName,
                    subtitle: materialRecalledRateSubtitle(
                      context,
                      rate: rate.amount,
                      unit: unit,
                    ),
                  ),
                final data => SheetHeader(
                  title: data.isEditingExistingLine ? data.lineName : title,
                ),
              },
            ),
            if (isScrolled)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: CoreDivider(
                  key: CostItemFormScreen.scrolledLineKey,
                  color: context.colorTheme.lineLight,
                ),
              ),
          ],
        ),
      );
    }
    if (widget.type != CostItemType.equipment) return SheetHeader(title: title);
    final entry = widget.initialRateEntry;
    return BlocBuilder<EquipmentCostFormBloc, EquipmentCostFormState>(
      builder: (context, state) {
        final data = state.formData;
        if (data.isEditingExistingLine) {
          return SheetHeader(title: data.lineName);
        }
        if (data.recalledFromRecents) {
          return SheetHeader(
            title: data.equipmentType,
            subtitle: recalledRateSubtitle(
              context,
              rate: data.recalledRate ?? 0,
              method: data.method,
            ),
          );
        }
        if (entry != null) {
          return SheetHeader(
            title: entry.itemName,
            subtitle: recalledRateSubtitle(
              context,
              rate: entry.rate.amount,
              method: entry.equipmentMethod ?? EquipmentPricingMethod.day,
            ),
          );
        }
        return SheetHeader(title: title);
      },
    );
  }

  String _screenTitle(BuildContext context) => switch (widget.type) {
    CostItemType.material =>
      widget.presentAsSheet
          ? context.l10n.newMaterialCostSheetTitle
          : context.l10n.addMaterialCostsScreenTitle,
    CostItemType.labor => context.l10n.addLabourCostsScreenTitle,
    CostItemType.equipment => context.l10n.addEquipmentCostsScreenTitle,
  };

  Widget _buildBody(BuildContext context, {Widget? trailing}) {
    final colorTheme = context.colorTheme;
    final textTheme = context.textTheme;
    final l10n = context.l10n;
    return Column(
      mainAxisSize: widget.presentAsSheet ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.presentAsSheet)
          ColoredBox(
            color: colorTheme.backgroundBlueLight,
            child: Padding(
              padding: const EdgeInsets.all(CoreSpacing.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.howToCalculateCostLabel,
                    key: const Key('how_to_calculate_label'),
                    style: textTheme.bodyMediumRegular.copyWith(
                      color: colorTheme.textHeadline,
                    ),
                  ),
                  const SizedBox(height: CoreSpacing.space2),
                  CostItemModeToggle(
                    fromCostFile: _fromCostFile,
                    onFromCostFile: () => setState(() => _fromCostFile = true),
                    onManually: () => setState(() => _fromCostFile = false),
                  ),
                ],
              ),
            ),
          ),
        if (widget.presentAsSheet)
          Flexible(child: _buildFormFields(trailing))
        else
          Expanded(child: _buildFormFields(null)),
      ],
    );
  }

  Widget _buildFormFields(Widget? trailing) {
    void onTotalChanged(double total) => setState(() => _total = total);
    void onSaveEnabledChanged(bool enabled) =>
        setState(() => _canSave = enabled);
    return switch (widget.type) {
      CostItemType.material => NotificationListener(
        onNotification: (notification) {
          // Only the form itself, not the fields' own sideways scrolling one
          // level down. A form that shrinks back to the top when the pad
          // closes reports new metrics, not a scroll.
          final form = switch (notification) {
            ScrollNotification(depth: 0, :final metrics) => metrics,
            ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
            _ => null,
          };
          if (form != null) _isFormScrolled.value = form.pixels > 0;
          return false;
        },
        child: MaterialCostFormFields(
          // Keeps the typed values and focus when the pad's layout takes over.
          key: _materialFieldsKey,
          editedItem: widget.editedMaterialItem,
          unfinishedLine: widget.unfinishedMaterialLine,
          initialRateEntry: widget.initialRateEntry,
          initialName: widget.initialName,
          yourRatesBlocFactory: widget.yourRatesBlocFactory,
          clock: widget.clock,
          numberPad: widget.presentAsSheet ? _numberPad : null,
          tallestFieldRow: _tallestFieldRow,
          trailing: trailing,
        ),
      ),
      CostItemType.labor => LabourCostFormFields(
        fromCostFile: _fromCostFile,
        onTotalChanged: onTotalChanged,
        onSaveEnabledChanged: onSaveEnabledChanged,
      ),
      CostItemType.equipment => EquipmentCostFormFields(
        fromCostFile: _fromCostFile,
        onTotalChanged: onTotalChanged,
        onSaveEnabledChanged: onSaveEnabledChanged,
        estimateId: widget.estimationId,
        yourRatesBlocFactory: widget.yourRatesBlocFactory,
        clock: widget.clock,
        showRecalledRateHeader: !widget.presentAsSheet,
        initialRateEntry: widget.initialRateEntry,
        initialEquipmentName: widget.initialName,
        editedItem: widget.editedEquipmentItem,
      ),
    };
  }

  Widget _buildBottomBar(BuildContext context) {
    final colorTheme = context.colorTheme;
    final textTheme = context.textTheme;
    final l10n = context.l10n;
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: CoreSpacing.space4,
          vertical: CoreSpacing.space3,
        ),
        decoration: BoxDecoration(
          boxShadow: CoreShadows.sticky,
          color: colorTheme.pageBackground,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Row(
                key: const Key('cost_item_total_label'),
                mainAxisSize: MainAxisSize.min,
                spacing: CoreSpacing.space1,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    l10n.costItemTotalLabel,
                    style: textTheme.bodyLargeRegular.copyWith(
                      color: colorTheme.textBody,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      '\$${_total.toStringAsFixed(2)}',
                      style: textTheme.titleLargeSemiBold.copyWith(
                        color: colorTheme.textHeadline,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            // TODO: [CA-1183] Material: wire this button to the material form bloc's submit. https://ripplearc.youtrack.cloud/issue/CA-1183
            // TODO: [CA-1259] Labour: wire this button to the labour form bloc's submit. https://ripplearc.youtrack.cloud/issue/CA-1259
            CoreButton(
              key: const Key('add_to_cost_button'),
              label: l10n.addToCostButton,
              isDisabled: !_canSave,
              fullWidth: false,
              onPressed: () {},
            ),
          ],
        ),
      ),
    );
  }
}
