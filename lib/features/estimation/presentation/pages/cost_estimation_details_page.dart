import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/usecases/wait_for_cost_line_on_server_usecase.dart';
import 'package:construculator/features/estimation/presentation/bloc/added_line_highlight_cubit/added_line_highlight_cubit.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_items_bloc/cost_items_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/equipment_cost_form_bloc/equipment_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/estimate_summary_bloc/estimate_summary_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_bottom_bar.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_category_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/added_to_estimate_toast.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/features/estimation/presentation/widgets/your_rates_recents_sheet.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/estimation_routes.dart';
import 'package:construculator/libraries/router/routes/preview_routes.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The cost estimation details page.
///
/// Displays the estimate's cost lines as one list of three sections
/// (Materials, Labor, Equipment) under a custom app bar, with a bottom bar
/// that holds the estimate total, `+ Add cost` and Preview.
class CostEstimationDetailsPage extends StatefulWidget {
  final String estimationId;

  /// Router used for navigation (e.g. popping this page).
  final AppRouter router;

  /// Builds an [EquipmentCostFormBloc] for the equipment cost sheet that
  /// `+ Add cost` opens. Injected rather than resolved with `Modular.get` here, since
  /// this page isn't a module file.
  final EquipmentCostFormBloc Function() equipmentCostFormBlocFactory;

  /// Builds a [MaterialCostFormBloc] for the material cost sheet that
  /// `+ Add cost` opens. Same not-a-module-file reasoning as
  /// [equipmentCostFormBlocFactory].
  final MaterialCostFormBloc Function() materialCostFormBlocFactory;

  /// Builds the [EstimateSummaryBloc] that loads this estimate's name and
  /// total for the cost sheets. Same not-a-module-file reasoning as
  /// [equipmentCostFormBlocFactory].
  final EstimateSummaryBloc Function() estimateSummaryBlocFactory;

  /// Backs the equipment form's "Save as my rate" and look-up-a-rate
  /// features. Same not-a-module-file reasoning as
  /// [equipmentCostFormBlocFactory].
  final YourRatesBloc Function() yourRatesBlocFactory;

  /// Builds the [CostItemsBloc] that loads this estimate's cost lines. Same
  /// not-a-module-file reasoning as [equipmentCostFormBlocFactory].
  final CostItemsBloc Function() costItemsBlocFactory;

  /// Backs the equipment form's "Save as my rate" timestamp and the
  /// "Your recents" sheet's recency subtitles. Same not-a-module-file
  /// reasoning as [equipmentCostFormBlocFactory].
  final Clock clock;

  /// Tells whether the server has a line just added, so the toast after
  /// `Add to estimate` can say where the line went.
  final WaitForCostLineOnServerUseCase waitForCostLineOnServer;

  const CostEstimationDetailsPage({
    super.key,
    required this.estimationId,
    required this.router,
    required this.equipmentCostFormBlocFactory,
    required this.materialCostFormBlocFactory,
    required this.estimateSummaryBlocFactory,
    required this.yourRatesBlocFactory,
    required this.costItemsBlocFactory,
    required this.clock,
    required this.waitForCostLineOnServer,
  });

  @override
  State<CostEstimationDetailsPage> createState() =>
      _CostEstimationDetailsPageState();
}

enum _SheetOutcome { editing, submitting, added, changed, failed }

class _CostEstimationDetailsPageState extends State<CostEstimationDetailsPage> {
  late final EstimateSummaryBloc _summaryBloc;
  late final CostItemsBloc _costItemsBloc;
  final _addedLineHighlight = AddedLineHighlightCubit();
  bool _isLineSheetOpen = false;

  @override
  void initState() {
    super.initState();
    _summaryBloc = widget.estimateSummaryBlocFactory()
      ..add(EstimateSummaryRequested(widget.estimationId));
    _costItemsBloc = widget.costItemsBlocFactory()
      ..add(CostItemsRequested(widget.estimationId));
  }

  @override
  void dispose() {
    unawaited(_summaryBloc.close());
    unawaited(_costItemsBloc.close());
    unawaited(_addedLineHighlight.close());
    super.dispose();
  }

  Future<void> _openEquipmentSheet(
    YourRateEntry? entry, {
    String? name,
    EquipmentCostItem? editedItem,
  }) => _openCostSheet<EquipmentCostFormBloc, EquipmentCostFormState>(
    type: CostItemType.equipment,
    asksBeforeClosing: true,
    entry: entry,
    name: name,
    editedItem: editedItem,
    blocFactory: widget.equipmentCostFormBlocFactory,
    addedItemIdOf: (state) =>
        state is EquipmentCostFormSuccess && !state.data.isEditingExistingLine
        ? state.createdItem.id
        : null,
    outcomeOf: (state) => switch (state) {
      EquipmentCostFormSubmitting() => _SheetOutcome.submitting,
      EquipmentCostFormSuccess(:final data) when data.isEditingExistingLine =>
        _SheetOutcome.changed,
      EquipmentCostFormSuccess() => _SheetOutcome.added,
      EquipmentCostFormDeleted() => _SheetOutcome.changed,
      EquipmentCostFormFailure() => _SheetOutcome.failed,
      _ => _SheetOutcome.editing,
    },
    failedMessageOf: (state) => switch (state) {
      EquipmentCostFormFailure(whileDeleting: true) =>
        context.l10n.deleteLineFailedError,
      EquipmentCostFormFailure(:final data) when data.isEditingExistingLine =>
        context.l10n.saveLineFailedError,
      _ => context.l10n.addToEstimateFailedError,
    },
  );

  void _openLine(CostItem line) {
    _addedLineHighlight.clear();
    if (_isLineSheetOpen) return;
    switch (line) {
      case EquipmentCostItem():
        unawaited(_editLine(() => _openEquipmentSheet(null, editedItem: line)));
      case MaterialCostItem():
        unawaited(_editLine(() => _openMaterialSheet(null, editedItem: line)));
      case _:
        break;
    }
  }

  void _openUnfinishedLine(UnfinishedCostLine line, CostItemsLoaded costs) {
    _addedLineHighlight.clear();
    if (_isLineSheetOpen) return;
    unawaited(
      _editLine(
        () => _openMaterialSheet(
          null,
          editedItem: costs.materialLineById(line.costItemId),
          unfinishedLine: line,
        ),
      ),
    );
  }

  Future<void> _editLine(Future<void> Function() openSheet) async {
    _isLineSheetOpen = true;
    try {
      await openSheet();
    } finally {
      _isLineSheetOpen = false;
    }
  }

  Future<void> _openMaterialSheet(
    YourRateEntry? entry, {
    String? name,
    MaterialCostItem? editedItem,
    UnfinishedCostLine? unfinishedLine,
  }) => _openCostSheet<MaterialCostFormBloc, MaterialCostFormState>(
    type: CostItemType.material,
    asksBeforeClosing: true,
    entry: entry,
    name: name,
    editedItem: editedItem,
    unfinishedLine: unfinishedLine,
    blocFactory: widget.materialCostFormBlocFactory,
    addedItemIdOf: (state) =>
        state is MaterialCostFormSuccess && !state.data.isEditingExistingLine
        ? state.savedItem.id
        : null,
    outcomeOf: (state) => switch (state) {
      MaterialCostFormSubmitting() => _SheetOutcome.submitting,
      MaterialCostFormSuccess(:final data) when data.isEditingExistingLine =>
        _SheetOutcome.changed,
      MaterialCostFormSuccess() => _SheetOutcome.added,
      MaterialCostFormDeleted() => _SheetOutcome.changed,
      MaterialCostFormFailure() => _SheetOutcome.failed,
      _ => _SheetOutcome.editing,
    },
    failedMessageOf: (state) => switch (state) {
      MaterialCostFormFailure(whileDeleting: true) =>
        context.l10n.deleteLineFailedError,
      MaterialCostFormFailure(:final data) when data.isEditingExistingLine =>
        context.l10n.saveLineFailedError,
      _ => context.l10n.addToEstimateFailedError,
    },
  );

  Future<void> _openCostSheet<B extends BlocBase<S>, S>({
    required CostItemType type,
    bool asksBeforeClosing = false,
    required B Function() blocFactory,
    String? Function(S state)? addedItemIdOf,
    required _SheetOutcome Function(S state) outcomeOf,
    String Function(S state)? failedMessageOf,
    CostItem? editedItem,
    UnfinishedCostLine? unfinishedLine,
    YourRateEntry? entry,
    String? name,
  }) async {
    final l10n = context.l10n;
    final formBloc = blocFactory();
    try {
      final sheetBody = MultiBlocProvider(
        providers: [
          BlocProvider<B>.value(value: formBloc),
          BlocProvider<EstimateSummaryBloc>.value(value: _summaryBloc),
        ],
        child: BlocBuilder<EstimateSummaryBloc, EstimateSummaryState>(
          builder: (context, summary) => CostItemFormScreen(
            type: type,
            estimationId: widget.estimationId,
            router: widget.router,
            presentAsSheet: true,
            yourRatesBlocFactory: widget.yourRatesBlocFactory,
            clock: widget.clock,
            estimate: summary is EstimateSummaryLoaded
                ? summary.estimate
                : null,
            initialRateEntry: entry,
            initialName: name,
            editedEquipmentItem: editedItem is EquipmentCostItem
                ? editedItem
                : null,
            editedMaterialItem: editedItem is MaterialCostItem
                ? editedItem
                : null,
            unfinishedMaterialLine: unfinishedLine,
          ),
        ),
      );
      final surface = sheetSurface(context);
      await (asksBeforeClosing
          ? GuardedQuickSheet.show<void>(
              context: context,
              backgroundColor: surface,
              child: sheetBody,
            )
          : CoreQuickSheet.show<void>(
              context: context,
              backgroundColor: surface,
              child: sheetBody,
            ));
      final wasSavingWhenDismissed =
          outcomeOf(formBloc.state) == _SheetOutcome.submitting;
      if (wasSavingWhenDismissed) {
        await formBloc.stream.firstWhere(
          (s) => outcomeOf(s) != _SheetOutcome.submitting,
          orElse: () => formBloc.state,
        );
      }
      if (!mounted) return;
      final summary = _summaryBloc.state;
      _summaryBloc.add(EstimateSummaryRequested(widget.estimationId));
      final outcome = outcomeOf(formBloc.state);
      _costItemsBloc.add(
        outcome == _SheetOutcome.editing
            ? const CostItemsUnfinishedLineRefreshed()
            : const CostItemsRefreshed(),
      );
      switch (outcome) {
        case _SheetOutcome.added:
          final addedItemId = addedItemIdOf?.call(formBloc.state);
          if (addedItemId != null) _addedLineHighlight.highlight(addedItemId);
          if (summary is EstimateSummaryLoaded) {
            final isOnServer =
                addedItemId == null ||
                await widget.waitForCostLineOnServer(
                  estimateId: widget.estimationId,
                  lineId: addedItemId,
                );
            if (!mounted) return;
            CoreToast.showCustomToast(
              context,
              (_) => AddedToEstimateToast(
                message: isOnServer
                    ? l10n.addedToEstimateToast(summary.estimate.estimateName)
                    : l10n.addedOnThisPhoneToast,
              ),
              duration: const Duration(seconds: 4),
            );
          }
        case _SheetOutcome.failed when wasSavingWhenDismissed:
          CoreToast.showCustomToast(
            context,
            (_) => Toast.error(
              description:
                  failedMessageOf?.call(formBloc.state) ??
                  l10n.addToEstimateFailedError,
              closeLabel: l10n.closeLabel,
              onClose: CoreToast.cleanup,
            ),
            duration: null,
          );
        default:
          break;
      }
    } finally {
      unawaited(formBloc.close());
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocProvider<AddedLineHighlightCubit>.value(
        value: _addedLineHighlight,
        child: Builder(builder: _buildScaffold),
      );

  Widget _buildScaffold(BuildContext context) {
    final textTheme = context.textTheme;
    final colorTheme = context.colorTheme;
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: sheetSurface(context),
      appBar: CoreAppBar(
        backgroundColor: sheetSurface(context),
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
          icon: CoreIcons.backspaceLeft,
          color: colorTheme.iconDark,
          padding: EdgeInsets.all(CoreSpacing.space3),
          size: 24,
          semanticLabel: l10n.backLabel,
          onTap: widget.router.pop,
        ),
        // TODO: [CA-154] [Cost Estimation] Implement Rename Estimation Logic https://ripplearc.youtrack.cloud/issue/CA-154/Cost-Estimation-Implement-Rename-Estimation-Logic
        title: Row(
          children: [
            Flexible(
              child: Text(
                'Estimation Details',
                style: textTheme.titleMediumSemiBold.copyWith(
                  color: colorTheme.textHeadline,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            CoreIconWidget(
              key: const Key('edit_estimation_name_icon'),
              icon: CoreIcons.edit,
              padding: EdgeInsets.all(CoreSpacing.space3),
              color: colorTheme.iconDark,
              semanticLabel: l10n.editEstimationNameLabel,
            ),
          ],
        ),
        actions: [
          CoreIconWidget(
            key: const Key('more_options_icon'),
            icon: CoreIcons.moreVert,
            size: 24,
            padding: EdgeInsets.all(CoreSpacing.space3),
            color: colorTheme.iconDark,
            semanticLabel: l10n.moreOptionsLabel,
          ),
        ],
      ),
      body: BlocBuilder<CostItemsBloc, CostItemsState>(
        bloc: _costItemsBloc,
        builder: (context, state) => switch (state) {
          CostItemsLoaded() => BlocBuilder<AddedLineHighlightCubit, String?>(
            builder: (context, highlightedItemId) => CostSectionsList(
              costs: state,
              highlightedItemId: highlightedItemId,
              onLineTap: _openLine,
              onUnfinishedLineTap: (line) => _openUnfinishedLine(line, state),
              onAddFirstCost: () => unawaited(_openAddCost(context)),
            ),
          ),
          CostItemsFailure() => _buildLoadFailure(context, state),
          CostItemsInitial() ||
          CostItemsLoading() => const Center(child: CoreLoadingIndicator()),
        },
      ),
      bottomNavigationBar: BlocBuilder<CostItemsBloc, CostItemsState>(
        bloc: _costItemsBloc,
        builder: (context, costs) =>
            BlocBuilder<EstimateSummaryBloc, EstimateSummaryState>(
              bloc: _summaryBloc,
              buildWhen: (_, current) =>
                  current is EstimateSummaryLoaded ||
                  current is EstimateSummaryFailure,
              builder: (context, summary) => AddCostBottomBar(
                total: summary is EstimateSummaryLoaded
                    ? summary.estimate.totalCost
                    : null,
                isEstimateEmpty: costs is CostItemsLoaded && costs.holdsNoCost,
                onAddCost: () => unawaited(_openAddCost(context)),
                // TODO: [CA-1611] Do not ship this button before the cost lines of an estimate can be read for the Preview page. https://ripplearc.youtrack.cloud/issue/CA-1611
                onPreview: costs is CostItemsLoaded && costs.items.isNotEmpty
                    ? () => unawaited(
                        widget.router.pushNamed(
                          '$fullPreviewRoute/${widget.estimationId}',
                        ),
                      )
                    : null,
              ),
            ),
      ),
    );
  }

  Widget _buildLoadFailure(BuildContext context, CostItemsFailure failure) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: CoreSpacing.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: CoreSpacing.space4,
          children: [
            Text(
              failure.failedLoads > 1
                  ? l10n.costItemsLoadFailedAgain
                  : l10n.costItemsLoadFailed,
              key: const Key('cost_items_load_failed'),
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMediumRegular.copyWith(
                color: context.colorTheme.textBody,
              ),
            ),
            Text(
              l10n.costItemsLoadFailedHint,
              key: const Key('cost_items_load_failed_hint'),
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMediumRegular.copyWith(
                color: context.colorTheme.textBody,
              ),
            ),
            CoreButton(
              key: const Key('cost_items_retry_button'),
              label: l10n.costItemsRetryButton,
              variant: CoreButtonVariant.secondary,
              fullWidth: false,
              onPressed: () => _costItemsBloc.add(const CostItemsRefreshed()),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddCost(BuildContext context) async {
    final type = await AddCostCategorySheet.show(context);
    if (type == null || !context.mounted) return;
    switch (type) {
      case CostItemType.material:
        await _openRecentsThenForm(
          context,
          CostItemType.material,
          _openMaterialSheet,
        );
      case CostItemType.labor:
        await widget.router.pushNamed(
          '$fullAddLabourCostRoute/${widget.estimationId}',
        );
        if (!mounted) return;
        _summaryBloc.add(EstimateSummaryRequested(widget.estimationId));
        _costItemsBloc.add(const CostItemsRefreshed());
      case CostItemType.equipment:
        await _openRecentsThenForm(
          context,
          CostItemType.equipment,
          _openEquipmentSheet,
        );
    }
  }

  Future<void> _openRecentsThenForm(
    BuildContext context,
    CostItemType category,
    Future<void> Function(YourRateEntry? entry, {String? name}) openForm,
  ) async {
    final result = await YourRatesRecentsSheet.show(
      context: context,
      clock: widget.clock,
      category: category,
      blocFactory: widget.yourRatesBlocFactory,
    );
    if (!context.mounted) return;
    switch (result) {
      case YourRatesRecentsDismissed():
        return;
      case YourRatesRecentsPicked(:final entry):
        await openForm(entry);
      case YourRatesRecentsNewCost(:final name):
        await openForm(null, name: name);
    }
  }
}
