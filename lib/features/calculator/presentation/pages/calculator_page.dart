import 'dart:async';
import 'dart:math' as math;

import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_setting_formatter.dart';
import 'package:construculator/features/calculator/presentation/widgets/calculator_history_empty_state.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The calculator screen: the display area, the suggestion strip and the
/// keyboard over one [CalculatorBloc], which the page creates from
/// [calculatorBlocFactory] for its lifetime and closes with it. It is
/// pushed above the shell, so ✕ in every state leaves it through [router]
/// and returns to Home (UX Design Doc Section 1.1). Folding the keypad, by a
/// drag or a tap on its handle, shows the detail panel under the strip, and
/// unfolding it brings the keys back (Section 1.4, term 2.17).
///
/// The settings (W1, CA-1103) show here as the System of units pill on the
/// empty tape row (1.1) — beside the display, in one row with the
/// placeholder text, so the text wraps before it at any width and text
/// size, hidden as soon as anything is typed — and as a setting sheet the
/// bloc asks for ([CalculatorState.openSettingSheet]).
///
/// The History button sits at the end of the display's top row at every
/// stage and is never disabled. One tap opens the full history list and
/// moves the focus to its title; when that list closes the focus comes back
/// to the button (decision tree row 608). The system Back closes a
/// pulled-down display before it leaves the page, and the typed number
/// stays.
class CalculatorPage extends StatefulWidget {
  /// Pops the page when the bloc says the calculator closes.
  final AppRouter router;

  /// Builds the bloc the page owns, resolved by the module.
  final CalculatorBloc Function() calculatorBlocFactory;

  /// Creates the page over the app's [router] and the bloc
  /// [calculatorBlocFactory] builds.
  const CalculatorPage({
    super.key,
    required this.router,
    required this.calculatorBlocFactory,
  });

  /// The key of the System of units pill, for tests.
  static const Key unitsPillKey = ValueKey('calc_units_pill');

  /// The key of the History button, for tests.
  static const Key historyButtonKey = ValueKey('calc_history_button');

  /// The key of the "Unable to load calculations" row in the history list,
  /// for tests.
  static const Key historyLoadErrorKey = ValueKey('calc_history_load_error');

  /// The key of a setting sheet's option, for tests.
  static Key settingOptionKey(String optionId) =>
      ValueKey('calc_setting_option_$optionId');

  /// The key of a setting sheet's Update button, for tests.
  static const Key settingUpdateKey = ValueKey('calc_setting_update');

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _CalculatorPageState extends State<CalculatorPage> {
  late final CalculatorBloc _bloc;

  void _undoBanking() {
    _bloc.add(const CalculatorUndoPressed());
    _moveFocusWithTheList = false;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _moveReaderToTheValue(),
    );
  }

  void _moveReaderToTheValue() {
    if (!mounted) return;
    final value = CalculatorLabelFormatter(context.l10n).valueText(_bloc.state);
    _valueBoxOf(value)?.sendSemanticsEvent(const FocusSemanticEvent());
  }

  @override
  void initState() {
    super.initState();
    _bloc = widget.calculatorBlocFactory();
  }

  @override
  void dispose() {
    unawaited(_bloc.close());
    _displayScroll.dispose();
    _historyButtonFocus.dispose();
    _historyTitleFocus.dispose();
    super.dispose();
  }

  static const String _attachmentsHeadingLeftBlank = '';

  Widget _unitsPill(
    CalculatorSettingFormatter settings,
    CalculatorState state,
  ) {
    final system = state.tape.preferences.system;
    return CoreButton(
      key: CalculatorPage.unitsPillKey,
      label: settings.unitsLabel(system),
      size: CoreButtonSize.large,
      variant: CoreButtonVariant.secondary,
      fullWidth: false,
      semanticsHint: settings.unitsHint(system),
      onPressed: () => _bloc.add(const CalculatorUnitSystemToggled()),
    );
  }

  final FocusNode _historyButtonFocus = FocusNode();
  final FocusNode _historyTitleFocus = FocusNode();
  bool _moveFocusWithTheList = false;

  Widget _historyButton(CalculatorLabelFormatter labels) =>
      CoreStandardIconButton(
        key: CalculatorPage.historyButtonKey,
        icon: CoreIcons.history,
        semanticLabel: labels.l10n.calculatorHistoryTitle,
        focusNode: _historyButtonFocus,
        onTap: () {
          _moveFocusWithTheList = true;
          _bloc.add(
            const CalculatorHistoryStageChanged(DisplayAreaStage.fullScreen),
          );
        },
      );

  Widget _historyLoadError(AppLocalizations l10n) => Padding(
    key: CalculatorPage.historyLoadErrorKey,
    padding: const EdgeInsets.all(CoreSpacing.space6),
    child: CoreInlineErrorRow(message: l10n.calculationsLoadError),
  );

  void _viewHistory() {
    _moveFocusWithTheList = true;
    _bloc.add(const CalculatorHistoryViewPressed());
  }

  void _onHistoryListOpenedOrClosed({required bool isOpen}) {
    if (isOpen && _displayScroll.hasClients) _showTheHistoryFromItsTop();
    if (!_moveFocusWithTheList) return;
    if (!isOpen) _moveFocusWithTheList = false;
    final target = isOpen ? _historyTitleFocus : _historyButtonFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) => _moveFocusTo(target));
  }

  void _moveFocusTo(FocusNode target) {
    if (!mounted) return;
    target.requestFocus();
    target.context?.findRenderObject()?.sendSemanticsEvent(
      const FocusSemanticEvent(),
    );
  }

  bool _isHistoryListOpen(CalculatorState state) =>
      state.historyStage == DisplayAreaStage.fullScreen;

  Future<void> _showSettingSheet(CalculatorSetting setting) async {
    await CoreQuickSheet.show<void>(
      context: context,
      child: _sheetFollowingSyncedSettings(setting),
    );
    if (!mounted) return;
    _bloc.add(const CalculatorSettingSheetClosed());
  }

  Widget _sheetFollowingSyncedSettings(CalculatorSetting setting) {
    final l10n = context.l10n;
    final settings = CalculatorSettingFormatter(l10n);
    return BlocBuilder<CalculatorBloc, CalculatorState>(
      bloc: _bloc,
      buildWhen: (previous, current) =>
          previous.tape.preferences != current.tape.preferences,
      builder: (context, state) => CorePreferenceOptionSheet(
        title: settings.title(setting),
        options: [
          for (final id in setting.optionIds)
            CorePreferenceOption(
              id: id,
              label: settings.optionLabel(setting, id),
            ),
        ],
        selectedOptionId: setting.selectedOptionId(state.tape.preferences),
        updateLabel: l10n.calculatorSettingUpdate,
        backSemanticsLabel: l10n.calculatorSettingBack,
        onUpdate: (id) => _bloc.add(CalculatorSettingUpdated(setting, id)),
        optionKeyOf: CalculatorPage.settingOptionKey,
        updateButtonKey: CalculatorPage.settingUpdateKey,
      ),
    );
  }

  void _onSettingsChanged(BuildContext context, CalculatorState state) {
    final l10n = context.l10n;
    final settings = CalculatorSettingFormatter(l10n);
    if (state.openSettingSheet case final setting?) {
      unawaited(_showSettingSheet(setting));
    }
    if (state.settingSaved case final setting?) {
      CoreToast.showSuccess(
        context,
        l10n.calculatorSettingUpdatedMessage,
        l10n.closeButton,
        title: settings.title(setting),
      );
    }
    if (state.settingSaveFailure != null) {
      CoreToast.showError(
        context,
        l10n.calculatorSettingSaveFailed,
        l10n.closeButton,
      );
    }
  }

  bool _settingsChanged(CalculatorState previous, CalculatorState current) =>
      (current.openSettingSheet != null &&
          previous.openSettingSheet != current.openSettingSheet) ||
      (current.settingSaved != null &&
          previous.settingSaved != current.settingSaved) ||
      (current.settingSaveFailure != null &&
          previous.settingSaveFailure != current.settingSaveFailure);

  final ScrollController _displayScroll = ScrollController();
  final GlobalKey _displayKey = GlobalKey();
  final GlobalKey _alertKey = GlobalKey();
  double? _displayOffsetBeforeAlert;
  ({double offset, Tape tape})? _beforeHistory;

  bool _onDisplayMoved(ScrollMetricsNotification _) {
    // the display still moves after the build that brings a message back
    _keepValueAboveAlert(
      CalculatorLabelFormatter(context.l10n).valueText(_bloc.state),
    );
    return false;
  }

  void _showTheHistoryFromItsTop() {
    // the earlier session and the list stand at the top, so the display
    // leaves its place until both are closed (row 322)
    _beforeHistory ??= (
      offset: _displayOffsetBeforeAlert ?? _displayScroll.offset,
      tape: _bloc.state.tape,
    );
    _displayScroll.jumpTo(0);
  }

  void _keepValueAboveAlert(String value) {
    if (!mounted || !_displayScroll.hasClients) return;
    final state = _bloc.state;
    if (state.historyStage == DisplayAreaStage.fullScreen) return;
    if (state.historyStage == DisplayAreaStage.expandedPrevious) {
      return _showTheHistoryFromItsTop();
    }
    final left = _beforeHistory;
    _beforeHistory = null;
    if (left != null) {
      _displayOffsetBeforeAlert = null;
      // a key pressed meanwhile made another tape, which starts at its top
      if (left.tape == state.tape) _displayScroll.jumpTo(left.offset);
    }
    final alert = _alertKey.currentContext?.findRenderObject();
    if (alert is! RenderBox) {
      if (_displayOffsetBeforeAlert case final offset?) {
        _displayScroll.jumpTo(offset);
        _displayOffsetBeforeAlert = null;
      }
      return;
    }
    final shown = _valueBoxOf(value);
    if (shown == null) return;
    // counted from the place before the message, so a display that has room
    // again, as after a turn to landscape and back, scrolls back too
    final before = _displayOffsetBeforeAlert ?? _displayScroll.offset;
    final hiddenHeight =
        shown.localToGlobal(shown.size.bottomLeft(Offset.zero)).dy +
        _displayScroll.offset -
        before -
        alert.localToGlobal(Offset.zero).dy;
    if (hiddenHeight <= 0 && _displayOffsetBeforeAlert == null) return;
    _displayOffsetBeforeAlert = before;
    _displayScroll.jumpTo(
      (before + math.max(hiddenHeight, 0)).clamp(
        0.0,
        _displayScroll.position.maxScrollExtent,
      ),
    );
  }

  RenderBox? _valueBoxOf(String value) {
    RenderBox? valueBox;
    void visit(Element element) {
      if (element.widget case Text(:final data) when data == value) {
        if (element.findRenderObject() case final RenderBox box) {
          valueBox = box;
        }
      }
      element.visitChildren(visit);
    }

    _displayKey.currentContext?.visitChildElements(visit);
    return valueBox;
  }

  Locale? _groupsLocale;
  Map<String, FunctionGroup>? _groupsById;
  List<String>? _orderedFor;
  Map<String, FunctionGroup>? _orderedFrom;
  List<FunctionGroup>? _orderedGroups;

  Map<String, FunctionGroup> _groupsFor(
    BuildContext context,
    CalculatorLabelFormatter labels,
  ) {
    final locale = Localizations.localeOf(context);
    var groups = _groupsById;
    if (groups == null || _groupsLocale != locale) {
      _groupsLocale = locale;
      groups = _buildGroups(labels);
      _groupsById = groups;
    }
    return groups;
  }

  List<FunctionGroup> _groupsInOrder(
    Map<String, FunctionGroup> groupsById,
    List<String> order,
  ) {
    // Built once per order and per group map: the keyboard refreshes its
    // "View all" sheet whenever it is handed a new list object, so a list
    // rebuilt on every state would refresh it on every key, and a list kept
    // across a new group map would keep the old language's words.
    if (_orderedGroups case final groups?
        when identical(_orderedFor, order) &&
            identical(_orderedFrom, groupsById)) {
      return groups;
    }
    _orderedFor = order;
    _orderedFrom = groupsById;
    return _orderedGroups = [
      for (final id in order)
        groupsById[id] ?? (throw StateError('No function group "$id"')),
    ];
  }

  static const List<({String groupId, List<String> keyIds})> _groupTable = [
    (
      groupId: CalculatorLabelFormatter.basicGeometryGroupId,
      keyIds: [
        'Width',
        'Length',
        'Height',
        'Pitch',
        'Run',
        'Rise',
        'Diag',
        'Slope',
      ],
    ),
    (
      groupId: CalculatorLabelFormatter.shapesGroupId,
      keyIds: [
        'Diameter',
        'Radius',
        'Sides',
        'Chord',
        'Rise',
        'Height',
        'Arc',
        'ColCon',
      ],
    ),
    (
      groupId: CalculatorLabelFormatter.materialsGroupId,
      keyIds: [
        'Msnry',
        'Drywal',
        'Footng',
        'Fence',
        'Qty@OC',
        'Cost',
        'Weight',
      ],
    ),
    (
      groupId: CalculatorLabelFormatter.unitGroupId,
      keyIds: ['bf', 'm', 'cm', 'mm', 'lbs', 'kg', 'ton', 'mton'],
    ),
    (
      groupId: CalculatorLabelFormatter.trigonometryGroupId,
      keyIds: ['SIN', 'COS', 'TAN', 'ASIN', 'ACOS', 'ATAN', 'DMS'],
    ),
  ];

  Color _accentFor(AppColorsExtension colors, String groupId) =>
      switch (groupId) {
        CalculatorLabelFormatter.basicGeometryGroupId =>
          colors.keyboardGroupGeometry,
        CalculatorLabelFormatter.shapesGroupId => colors.keyboardGroupShapes,
        CalculatorLabelFormatter.materialsGroupId =>
          colors.keyboardGroupMaterials,
        CalculatorLabelFormatter.unitGroupId => colors.keyboardGroupUnit,
        CalculatorLabelFormatter.trigonometryGroupId =>
          colors.keyboardGroupTrigonometry,
        _ => colors.keyboardFunctions,
      };

  KeyType _key({
    required String id,
    required String groupId,
    required CalculatorLabelFormatter labels,
  }) => KeyType(
    id: id,
    groupName: groupId,
    label: labels.displayLabel(id),
    semanticLabel: labels.fullName(id),
  );

  CalculatorEvent _unitEventFor(UnitType unit) => switch (unit) {
    UnitType.yards => const CalculatorUnitSelected(Unit.yard),
    UnitType.feet => const CalculatorUnitSelected(Unit.foot),
    UnitType.inch => const CalculatorUnitSelected(Unit.inch),
    UnitType.meter => const CalculatorUnitSelected(Unit.metre),
    UnitType.centimeter => const CalculatorUnitSelected(Unit.centimetre),
    UnitType.millimeter => const CalculatorUnitSelected(Unit.millimetre),
    UnitType.divideSymbol => const CalculatorFractionPressed(),
  };

  CalculatorEvent _operatorEventFor(
    OperatorType operator,
  ) => switch (operator) {
    OperatorType.add => const CalculatorOperatorPressed(Operator.add),
    OperatorType.subtract => const CalculatorOperatorPressed(Operator.subtract),
    OperatorType.multiply => const CalculatorOperatorPressed(Operator.multiply),
    OperatorType.divide => const CalculatorOperatorPressed(Operator.divide),
    OperatorType.percent => const CalculatorPercentPressed(),
  };

  List<SuggestionData> _stripRow(
    CalculatorLabelFormatter labels,
    CalculatorBloc bloc,
    List<CalculatorSuggestion> suggestions,
  ) => [
    for (final suggestion in suggestions)
      SuggestionData(
        label: labels.suggestionLabel(suggestion),
        value: labels.suggestionText(suggestion),
        semanticsLabel: labels.suggestionSemantics(suggestion),
        kind: switch (suggestion.kind) {
          CalculatorSuggestionKind.answer ||
          CalculatorSuggestionKind.runningTotal => SuggestionKind.deterministic,
          CalculatorSuggestionKind.materialCount ||
          CalculatorSuggestionKind.materialWeight ||
          CalculatorSuggestionKind.cost => SuggestionKind.predictive,
          CalculatorSuggestionKind.conversion => SuggestionKind.conversion,
        },
        onTap: () => bloc.add(CalculatorSuggestionAccepted(suggestion)),
      ),
  ];

  List<CoreDimensionData> _dimensionTiles(
    CalculatorLabelFormatter labels,
    List<CalculatorSuggestion> dimensions,
  ) => [
    for (final dimension in dimensions)
      CoreDimensionData(
        label: labels.suggestionLabel(dimension),
        value: dimension.text,
      ),
  ];

  static const String _sheetTableId = 'sheet-quantities';

  CoreSizesTableData _sheetTable(
    CalculatorLabelFormatter labels,
    CalculatorState state,
    CalculatorSizeTable table,
  ) => CoreSizesTableData(
    id: _sheetTableId,
    title: labels.l10n.calculatorSheetTableTitle(table.areaText),
    columns: [
      CoreSizesColumn(title: labels.l10n.calculatorSheetTableSizeColumn),
      CoreSizesColumn(title: labels.l10n.calculatorSheetTableCountColumn),
    ],
    rows: [
      for (final row in table.rows)
        CoreSizeCardData(id: row.id, values: [row.sizeText, row.countText]),
    ],
    deleteRowSemanticsLabelBuilder: (row) =>
        labels.l10n.calculatorSheetTableDeleteSemantics(row.values.first),
    onDeleted: (id) => _bloc.add(CalculatorSizeRowDeleted(id)),
    addLabel: labels.l10n.calculatorSheetTableAddButton,
    onAdd: () => _addSize(labels, state),
  );

  Future<void> _addSize(
    CalculatorLabelFormatter labels,
    CalculatorState state,
  ) async {
    final fields = await _sizeEditorFields(
      labels,
      state,
      resultLabel: labels.l10n.calculatorSizeEditorAddButton,
    );
    _bloc.add(CalculatorSizeEditorClosed(fields));
  }

  Future<void> _editSize(
    CalculatorLabelFormatter labels,
    CalculatorState state,
    CalculatorStoredSizePill pill,
  ) async {
    final fields = await _sizeEditorFields(
      labels,
      state,
      resultLabel: labels.l10n.calculatorSizeEditorUpdateButton,
      startsOn: CoreSizeCardData(id: pill.id.name, values: pill.editorFields),
    );
    _bloc.add(CalculatorSizePillEdited(fields));
  }

  // The value editor over the keyboard (Section 1.5), titled "Edit size"
  // when it starts on a stored size and "Add size" when it starts empty;
  // answers the fields as typed, or none when it closed any other way than
  // by its equals key: a swipe down, a tap above it or the back gesture.
  Future<List<String>> _sizeEditorFields(
    CalculatorLabelFormatter labels,
    CalculatorState state, {
    required String resultLabel,
    CoreSizeCardData? startsOn,
  }) async {
    final fields = [
      labels.l10n.calculatorSizeEditorLengthField,
      labels.l10n.calculatorSizeEditorWidthField,
    ];
    // CoreValueEditorSheet does not tell its validator which field it
    // reads; on Add it runs over every field in order, so the count names it.
    var validatedFields = 0;
    final entry = await CoreValueEditorSheet.show(
      context: context,
      initialData: startsOn,
      titles: fields,
      addSizeTitle: labels.l10n.calculatorSheetTableAddButton,
      editSizeTitle: labels.l10n.calculatorSizeEditorEditTitle,
      resultLabel: resultLabel,
      keyboardSemantics: labels.keyboardSemantics(isKeypadFolded: false),
      keyboardLabels: labels.keyboardLabels,
      validator: (text) => labels.sizeEntryError(
        state.sizeEntry(text),
        field: fields[validatedFields++ % fields.length],
      ),
    );
    return entry?.values ?? const [];
  }

  Widget _detailPanel(CalculatorLabelFormatter labels, CalculatorState state) =>
      SingleChildScrollView(
        key: const Key('calculator_detail_panel'),
        child: CoreGeometryArea(
          dimensionsLabel: labels.l10n.calculatorDetailDimensionsTitle,
          expandLabel: labels.l10n.calculatorDetailExpandButton,
          collapseLabel: labels.l10n.calculatorDetailCollapseButton,
          attachmentsTitleLabel: _attachmentsHeadingLeftBlank,
          dimensions: _dimensionTiles(labels, state.dimensions),
          tables: [
            if (state.sizeTable case final table?)
              _sheetTable(labels, state, table),
          ],
        ),
      );

  Map<String, FunctionGroup> _buildGroups(CalculatorLabelFormatter labels) => {
    for (final group in _groupTable)
      group.groupId: FunctionGroup(
        name: GroupNameType(
          id: group.groupId,
          label: labels.groupLabel(group.groupId),
        ),
        keys: [
          for (final id in group.keyIds)
            _key(id: id, groupId: group.groupId, labels: labels),
        ],
      ),
  };

  void _onSystemBack(bool didPop, Object? _) => _bloc.add(
    didPop
        ? const CalculatorPageLeft()
        : const CalculatorHistoryStageChanged(DisplayAreaStage.collapsed),
  );

  @override
  Widget build(BuildContext context) =>
      BlocSelector<CalculatorBloc, CalculatorState, bool>(
        bloc: _bloc,
        selector: (state) => state.historyStage == DisplayAreaStage.collapsed,
        builder: (context, isHistoryClosed) => PopScope(
          canPop: isHistoryClosed,
          onPopInvokedWithResult: _onSystemBack,
          child: NotificationListener(
            onNotification: _onDisplayMoved,
            child: _calculator(context),
          ),
        ),
      );

  Widget _calculator(BuildContext context) {
    final colors = context.colorTheme;
    final l10n = context.l10n;
    final labels = CalculatorLabelFormatter(l10n);
    final groupsById = _groupsFor(context, labels);
    final groupAccentColors = {
      for (final group in groupsById.values)
        group.name: _accentFor(colors, group.name.id),
    };

    final settings = CalculatorSettingFormatter(l10n);

    return BlocProvider<CalculatorBloc>.value(
      value: _bloc,
      child: Scaffold(
        backgroundColor: colors.pageBackground,
        body: SafeArea(
          child: MultiBlocListener(
            listeners: [
              BlocListener<CalculatorBloc, CalculatorState>(
                listenWhen: (previous, current) =>
                    _isHistoryListOpen(previous) != _isHistoryListOpen(current),
                listener: (context, state) => _onHistoryListOpenedOrClosed(
                  isOpen: _isHistoryListOpen(state),
                ),
              ),
              BlocListener<CalculatorBloc, CalculatorState>(
                listenWhen: (previous, current) =>
                    current.toastsRaised != previous.toastsRaised,
                listener: (context, state) {
                  // The red Alert is drawn in the page (below), where no key
                  // is under it; coreui's error toast is no live region, so a
                  // screen reader hears it from here. The receipt-look
                  // messages, "Editing this group" and the "Saved to history"
                  // card, are live regions of their own and are read once, by
                  // themselves.
                  if (state.toast case final toast?
                      when toast is! CalculatorEditingGroupToast &&
                          toast is! CalculatorSavedToHistoryToast) {
                    SemanticsService.sendAnnouncement(
                      View.of(context),
                      labels.toastBody(toast),
                      Directionality.of(context),
                    );
                  }
                },
              ),
            ],
            child: BlocConsumer<CalculatorBloc, CalculatorState>(
              listenWhen: (previous, current) =>
                  (current.closesCalculator && !previous.closesCalculator) ||
                  (!current.closesCalculator &&
                      _settingsChanged(previous, current)),
              listener: (context, state) => state.closesCalculator
                  ? widget.router.pop()
                  : _onSettingsChanged(context, state),
              builder: (context, state) {
                final bloc = context.read<CalculatorBloc>();
                final dependentKeys = state.dependentKeys;
                final groups = _groupsInOrder(groupsById, state.groupOrder);
                // a text size changed alone moves the number too, and only a
                // build that reads it comes after that change (row 583)
                MediaQuery.textScalerOf(context);
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _keepValueAboveAlert(labels.valueText(state)),
                );

                return Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          CustomMultiChildLayout(
                            delegate: _DisplayStripPanelLayout(
                              showsPanel: state.showsDetailPanel,
                            ),
                            children: [
                              LayoutId(
                                id: _PageSlot.display,
                                child: SingleChildScrollView(
                                  key: _displayKey,
                                  controller: _displayScroll,
                                  physics:
                                      state.historyStage !=
                                          DisplayAreaStage.collapsed
                                      ? const NeverScrollableScrollPhysics()
                                      : const AlwaysScrollableScrollPhysics(),
                                  child: CoreDisplayArea(
                                    stage: state.historyStage,
                                    stageActions: labels.displayStageActions,
                                    topRowTrailing: _historyButton(labels),
                                    historyTitle: l10n.calculatorHistoryTitle,
                                    historyTitleFocusNode: _historyTitleFocus,
                                    historyEmptyState: state.historyLoadFailed
                                        ? _historyLoadError(l10n)
                                        : const CalculatorHistoryEmptyState(),
                                    emptyTapeTrailing: state.showsUnitsPill
                                        ? _unitsPill(settings, state)
                                        : null,
                                    label: switch (state.displayLabel) {
                                      final label? => labels.labelText(label),
                                      null => null,
                                    },
                                    value: labels.valueText(state),
                                    isTyping:
                                        state.displayLabel?.isTyping ?? false,
                                    closeSemanticLabel: l10n.closeButton,
                                    historyPlaceholder:
                                        l10n.calculatorHistoryPlaceholder,
                                    chipsList: labels.localizeChips(
                                      state.chipsList,
                                      onChipTap: (index) =>
                                          bloc.add(CalculatorChipTapped(index)),
                                    ),
                                    previousSessions: labels.historySessions(
                                      state.historyCards,
                                    ),
                                    dependentKeys: [
                                      for (final key in dependentKeys)
                                        labels.dependentKey(
                                          key,
                                          onPressed: switch (key) {
                                            CalculatorReadAsPill() =>
                                              () => bloc.add(
                                                const CalculatorReadAsAccepted(),
                                              ),
                                            final CalculatorStoredSizePill
                                            pill =>
                                              () => _editSize(
                                                labels,
                                                state,
                                                pill,
                                              ),
                                          },
                                        ),
                                    ],
                                    onClose: () => bloc.add(
                                      const CalculatorCloseRequested(),
                                    ),
                                    onStageChanged: (stage) => bloc.add(
                                      CalculatorHistoryStageChanged(stage),
                                    ),
                                  ),
                                ),
                              ),
                              LayoutId(
                                id: _PageSlot.strip,
                                child: CoreSuggestionArea(
                                  layout: CoreSuggestionLayout.twoRows,
                                  suggestionAreaPlaceholder:
                                      state.showsStripPlaceholder
                                      ? l10n.calculatorStripPlaceholder
                                      : '',
                                  note: labels.noteText(state.stripNote),
                                  aiSuggestions: _stripRow(
                                    labels,
                                    bloc,
                                    state.suggestions,
                                  ),
                                  conversionSuggestions: _stripRow(
                                    labels,
                                    bloc,
                                    state.conversions,
                                  ),
                                  hiddenChipsTextBuilder:
                                      l10n.calculatorStripHiddenChips,
                                  expandToggleSemanticsLabelBuilder:
                                      l10n.calculatorStripExpandSemantics,
                                  collapseToggleSemanticsLabel:
                                      l10n.calculatorStripCollapseSemantics,
                                  toggleSemanticsLabel:
                                      l10n.calculatorStripToggleSemantics,
                                  conversionsRowTagLabel:
                                      l10n.calculatorStripConversionsTag,
                                  conversionsRowSemanticsLabel:
                                      l10n.calculatorStripConversionsSemantics,
                                  secondRowHidden: state.conversionsRowYields,
                                ),
                              ),
                              if (state.showsDetailPanel)
                                LayoutId(
                                  id: _PageSlot.panel,
                                  child: state.hasDetails
                                      ? _detailPanel(labels, state)
                                      : const SizedBox.shrink(),
                                ),
                            ],
                          ),
                          if (state.toast case final toast?
                              when !state.toastClosed)
                            Positioned(
                              key: _alertKey,
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Padding(
                                key: const ValueKey('calculator_alert'),
                                // Drawn over the bottom of the display area, so
                                // the key sheet never moves and nothing
                                // overflows on a short phone; the box ends 4 px
                                // above the top edge of the key sheet, and the
                                // display scrolls the value out from under it,
                                // since it may cover neither a key nor the
                                // result value (term 2.21).
                                padding: const EdgeInsets.fromLTRB(
                                  CoreSpacing.space4,
                                  0,
                                  CoreSpacing.space4,
                                  CoreSpacing.space1,
                                ),
                                child: switch (toast) {
                                  // a plain message in the receipt look (Section 1.7),
                                  // with no timer (Section 5.6)
                                  // TODO: [CA-1464] the receipt look holds its
                                  // message to two lines, so the Section 5.6
                                  // sentence is cut after "If you typ…" until
                                  // CoreUI lets a message with no Undo wrap.
                                  // https://ripplearc.youtrack.cloud/issue/CA-1464
                                  CalculatorEditingGroupToast() =>
                                    Toast.receipt(
                                      description: labels.toastBody(toast),
                                      actionLabel: l10n.closeButton,
                                      onAction: () => bloc.add(
                                        CalculatorToastClosed(
                                          raised: state.toastsRaised,
                                        ),
                                      ),
                                      onClose: () => bloc.add(
                                        CalculatorToastClosed(
                                          raised: state.toastsRaised,
                                        ),
                                      ),
                                      duration: null,
                                    ),
                                  // the "Saved to history" card: no timer, Undo
                                  // and View (Section 1.7, term 2.19)
                                  CalculatorSavedToHistoryToast() =>
                                    Toast.receipt(
                                      description: labels.toastBody(toast),
                                      highlight: labels.toastHighlight(toast),
                                      actionLabel: l10n.calculatorUndoButton,
                                      onAction: _undoBanking,
                                      secondaryLabel:
                                          l10n.calculatorViewHistoryButton,
                                      onSecondary: _viewHistory,
                                      onClose: () => bloc.add(
                                        CalculatorToastClosed(
                                          raised: state.toastsRaised,
                                        ),
                                      ),
                                      duration: null,
                                    ),
                                  CalculatorToast() => Toast.error(
                                    description: labels.toastBody(toast),
                                    closeLabel: l10n.closeButton,
                                    title: labels.toastTitle(toast),
                                    onClose: () => bloc.add(
                                      CalculatorToastClosed(
                                        raised: state.toastsRaised,
                                      ),
                                    ),
                                  ),
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        begin: 1.0,
                        end: switch (state.historyStage) {
                          DisplayAreaStage.collapsed => 1.0,
                          DisplayAreaStage.expandedCurrent => 0.95,
                          DisplayAreaStage.expandedPrevious => 0.75,
                          DisplayAreaStage.fullScreen => 0.0,
                        },
                      ),
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                      builder: (context, factor, child) => ClipRect(
                        child: Align(
                          alignment: Alignment.topCenter,
                          heightFactor: factor,
                          child: child,
                        ),
                      ),
                      child: CoreKeyboard(
                        currentGroup:
                            groups[state.currentGroupIndex.clamp(
                                  0,
                                  groups.length - 1,
                                )]
                                .name,
                        allGroups: groups,
                        groupAccentColors: groupAccentColors,
                        currentUnitSystem: state.currentUnitSystem,
                        result: ResultType(
                          label: labels.equalsLabel(state.equalsKeyId),
                        ),
                        onDigitPressed: (digit) =>
                            bloc.add(CalculatorDigitPressed(digit.label)),
                        onUnitSelected: (unit) => bloc.add(_unitEventFor(unit)),
                        onOperatorPressed: (op) =>
                            bloc.add(_operatorEventFor(op)),
                        onControlAction: (action) =>
                            bloc.add(CalculatorControlActioned(action)),
                        onResultTapped: () =>
                            bloc.add(const CalculatorEqualsPressed()),
                        onGroupSelected: (groupName) {
                          final index = groups.indexWhere(
                            (g) => g.name == groupName,
                          );
                          bloc.add(CalculatorGroupSelected(index));
                        },
                        onGroupsReordered: (oldIndex, newIndex) => bloc.add(
                          CalculatorGroupsReordered(
                            oldIndex: oldIndex,
                            newIndex: newIndex,
                          ),
                        ),
                        semantics: labels.keyboardSemantics(
                          isKeypadFolded: state.isKeypadFolded,
                        ),
                        labels: labels.keyboardLabels,
                        onKeyTapped: (key) =>
                            bloc.add(CalculatorKeySelected(key.id)),
                        onUnitSystemChanged: (unitSystem) =>
                            bloc.add(CalculatorUnitSystemChanged(unitSystem)),
                        onCollapseChanged: (isFolded) =>
                            bloc.add(CalculatorKeypadFoldChanged(isFolded)),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

enum _PageSlot { display, strip, panel }

class _DisplayStripPanelLayout extends MultiChildLayoutDelegate {
  final bool showsPanel;

  _DisplayStripPanelLayout({required this.showsPanel});

  @override
  void performLayout(Size size) {
    final width = size.width;
    final strip = layoutChild(
      _PageSlot.strip,
      BoxConstraints(minWidth: width, maxWidth: width, maxHeight: size.height),
    );
    final room = math.max(0.0, size.height - strip.height);
    final display = layoutChild(
      _PageSlot.display,
      showsPanel
          ? BoxConstraints(minWidth: width, maxWidth: width, maxHeight: room)
          : BoxConstraints.tightFor(width: width, height: room),
    );
    positionChild(_PageSlot.display, Offset.zero);
    positionChild(_PageSlot.strip, Offset(0, display.height));
    if (hasChild(_PageSlot.panel)) {
      layoutChild(
        _PageSlot.panel,
        BoxConstraints.tightFor(width: width, height: room - display.height),
      );
      positionChild(_PageSlot.panel, Offset(0, display.height + strip.height));
    }
  }

  @override
  bool shouldRelayout(_DisplayStripPanelLayout oldDelegate) =>
      oldDelegate.showsPanel != showsPanel;
}
