import 'dart:async';
import 'dart:math' as math;

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/sample_rate_row.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/helpers/number_pad_put_back_label.dart';
import 'package:construculator/features/estimation/presentation/helpers/sample_rate_explanation.dart';
import 'package:construculator/features/estimation/presentation/helpers/trimmed_number_format.dart';
import 'package:construculator/features/estimation/presentation/helpers/unit_display_name.dart';
import 'package:construculator/features/estimation/presentation/widgets/entry_label_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/height_reporter.dart';
import 'package:construculator/features/estimation/presentation/widgets/material_rate_lookup_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/number_pad_session.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_field_row.dart';
import 'package:construculator/features/estimation/presentation/widgets/tap_zone.dart';
import 'package:construculator/features/estimation/presentation/widgets/unit_pill.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/formatting/currency_display_controller.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

const int _maxNameLength = 80;

final _nameLengthFormatter = TextInputFormatter.withFunction((
  oldValue,
  newValue,
) {
  final oldLength = oldValue.text.characters.length;
  final newLength = newValue.text.characters.length;
  // A name over 80 came from a list (storyboard "Appended product names"):
  // an edit may shorten it, but must never cut it to 80.
  if (newLength <= _maxNameLength || newLength <= oldLength) return newValue;
  if (oldLength >= _maxNameLength) return oldValue;
  return LengthLimitingTextInputFormatter(
    _maxNameLength,
  ).formatEditUpdate(oldValue, newValue);
});

const int _maxWholeDigits = 9;

const double _lookupButtonTapSize = 48;

const double _rateSuffixGap =
    CoreSpacing.space1 - _SheetTextField._cursorAllowance;

const int _pluralUnitCount = 2;

enum _DefaultSave { idle, saving, saved, failed }

final RegExp _wasteDigits = RegExp(r'^\d{0,3}(\.\d?)?$');

/// The material name, quantity with its unit, and rate rows of the "New
/// material cost" sheet, or only the quantity when the form opened on a saved
/// rate with a unit ([MaterialCostFormData.opensQuantityOnly]). That is the
/// storyboard's quantity screen (CUJ 4 Sub-flow B): it asks one question, so
/// it enlarges its one number.
///
/// A name too wide for its row ends in "…" while its field is not focused
/// (storyboard CUJ 4, "Display truncation"). The field keeps the whole name
/// under the cut text, so a tap puts the caret where the user tapped and a
/// screen reader reads the whole name.
class MaterialCostFormFields extends StatefulWidget {
  /// Where Quantity, Rate and Waste put the app's own number pad. While one
  /// of them has focus it holds that field's [NumberPadSession], and the
  /// phone's keyboard stays down; otherwise it holds null. Without it the
  /// number fields open the phone's number keyboard.
  final ValueNotifier<NumberPadSession?>? numberPad;

  /// Drawn after the last row, inside the scrolling area, in place of the
  /// 16 dp gap that ends the form. It is empty where the pinned summary card
  /// brings its own gap; on a phone too short to pin the card it is the card,
  /// which ends the form right above the 16 dp gap of the pad or the button.
  final Widget? trailing;

  /// Set to the height of the tallest field row after each layout that
  /// changes it: Name, Quantity and Rate, or the quantity question on the
  /// quantity screen. The screen pins the summary card over the number pad
  /// or the button only while the form has room for this row plus 12
  /// (storyboard CUJ 4, "When a keyboard comes up").
  final ValueNotifier<double>? tallestFieldRow;

  /// The line already on the estimate that this form edits and fills its
  /// fields from, or `null` when the form adds a new line.
  final MaterialCostItem? editedItem;

  /// The unfinished line the form opens on, filled in as it was left, or
  /// `null` otherwise. For a change to a saved line, [editedItem] is that
  /// line.
  final UnfinishedCostLine? unfinishedLine;

  /// A rate picked on the Your recents sheet before the form opened. Fills the
  /// name, rate and unit.
  final YourRateEntry? initialRateEntry;

  /// A name typed on the Your recents search before the form opened. Fills the
  /// name and leaves the rate empty. Ignored when [initialRateEntry] is set.
  final String? initialName;

  /// Creates the bloc behind the Look up a rate sheet, opened from the search
  /// button in the Rate row.
  final YourRatesBloc Function() yourRatesBlocFactory;

  /// Dates the "Used …" and "Saved …" line under each rate on the Look up a
  /// rate sheet.
  final Clock clock;

  /// The sample cost file rates the Look up a rate sheet lists for a search.
  final List<SampleRateRow> Function(String query) sampleRatesFor;

  const MaterialCostFormFields({
    super.key,
    this.numberPad,
    this.trailing,
    this.tallestFieldRow,
    this.editedItem,
    this.unfinishedLine,
    this.initialRateEntry,
    this.initialName,
    required this.yourRatesBlocFactory,
    required this.clock,
    this.sampleRatesFor = noSampleRates,
  });

  @override
  State<MaterialCostFormFields> createState() => _MaterialCostFormFieldsState();
}

class _MaterialCostFormFieldsState extends State<MaterialCostFormFields> {
  final _nameController = TextEditingController();
  String? _typedNameBeforeSample;
  final _quantityController = TextEditingController();
  final _nameFocus = FocusNode();
  final _quantityFocus = FocusNode();
  final _rateFocus = FocusNode();
  final _wasteController = TextEditingController(
    text: MaterialCostFormData.newMaterialWastePercent.toStringAsFixed(0),
  );
  final _wasteFocus = FocusNode();
  final _noteController = TextEditingController();
  final _noteFocus = FocusNode();
  bool _wasteExpanded = false;
  late final _quantityFormatter = _decimalLimitFormatter(decimals: 4);
  late final _rateFormatter = _decimalLimitFormatter(decimals: 2);
  late final CurrencyDisplayController _rateController;
  late final YourRatesBloc _saveBloc;
  _DefaultSave _defaultSave = _DefaultSave.idle;
  double? _rateBeingSaved;
  String? _savedItemName;
  final _fieldRowHeights = <_FieldRow, double>{};
  final _quantityQuestionKey = GlobalKey();
  bool _isTallestFieldRowScheduled = false;
  bool _isAskingForLabel = false;

  @override
  void initState() {
    super.initState();
    _saveBloc = widget.yourRatesBlocFactory();
    // Made before the pad's focus listener below, so the controller's caret
    // move on focus runs first and the pad's select-all wins.
    _rateController = CurrencyDisplayController(focusNode: _rateFocus);
    _quantityFocus.addListener(() {
      _followFocus(
        _quantityFocus,
        _quantityController,
        _quantityFormatter,
        (value) => _bloc.add(MaterialQuantityUpdated(value)),
      );
      if (!_quantityFocus.hasFocus) _showWholeQuantityQuestion();
    });
    _rateFocus.addListener(
      () => _followFocus(
        _rateFocus,
        _rateController,
        _rateFormatter,
        (value) => _bloc.add(MaterialRateUpdated(value)),
        shown: context.l10n.numberPadRateValue,
      ),
    );
    _wasteFocus.addListener(() {
      _followFocus(
        _wasteFocus,
        _wasteController,
        _wasteFormatter,
        (value) => _bloc.add(MaterialWasteUpdated(value)),
        shown: context.l10n.numberPadWasteValue,
      );
      if (!_wasteFocus.hasFocus) _foldEmptiedWaste();
    });
    _noteFocus.addListener(() {
      if (!_noteFocus.hasFocus) _foldEmptiedWaste();
    });
    if (widget.unfinishedLine case final line?) {
      _fillFromUnfinishedLine(line);
    } else if (widget.editedItem case final item?) {
      _fillFromEditedItem(item);
    } else if (widget.initialRateEntry case final entry?) {
      _nameController.text = entry.itemName;
      _rateController.text = formatTrimmedNumber(entry.rate.amount);
      _wasteController.text = '';
      _bloc.add(MaterialSavedRateRecalled(entry));
    } else if (widget.initialName case final name?) {
      _nameController.text = name;
      _bloc.add(MaterialNamePrefilled(name));
    }
  }

  Future<void> _openRateLookup() async {
    final pick = await MaterialRateLookupSheet.show(
      context: context,
      initialQuery: _nameController.text.trim(),
      clock: widget.clock,
      blocFactory: widget.yourRatesBlocFactory,
      sampleRatesFor: widget.sampleRatesFor,
    );
    if (pick == null || !mounted) return;
    _rateController.text = formatTrimmedNumber(pick.rate.amount);
    final bloc = context.read<MaterialCostFormBloc>();
    switch (pick) {
      case MaterialLookupYourRate(:final entry):
        if (_typedNameBeforeSample case final typedName?) {
          _typedNameBeforeSample = null;
          _nameController.text = typedName;
          bloc.add(MaterialCostItemTypeChanged(typedName));
        }
        if (_nameController.text.trim().isEmpty) {
          _nameController.text = entry.itemName;
        }
        bloc.add(MaterialRateLookedUp(entry));
      case MaterialLookupSampleRate(:final row):
        final typedName = _typedNameBeforeSample ??= _nameController.text;
        _nameController.text = row.materialNameAfter(typedName);
        bloc.add(
          MaterialSampleRatePicked(
            itemName: _nameController.text,
            rate: row.rate.amount,
            unit: row.unit,
            measureUnit: row.coverageUnit,
            typedName: typedName,
          ),
        );
    }
  }

  void _saveAsDefault(MaterialCostFormData data) {
    final rate = data.rate;
    if (rate == null || _isSaving(_bloc.state)) return;
    _rateBeingSaved = rate;
    _savedItemName = data.itemName.trim();
    _saveBloc.add(
      YourRatesSaveRequested(
        YourRateEntry(
          id: '',
          companyId: '',
          itemName: data.itemName.trim(),
          category: CostItemType.material,
          rate: Money(amount: rate),
          unit: data.unit,
          savedAt: widget.clock.now(),
          entryLabel: data.unit?.name,
        ),
      ),
    );
  }

  void _reportSaveRunning(BuildContext context, {required bool isRunning}) =>
      context.read<MaterialCostFormBloc>().add(
        MaterialRateSaveRunningChanged(isRunning: isRunning),
      );

  void _onDefaultSaveState(BuildContext context, YourRatesState state) {
    switch (state) {
      case YourRatesSaving():
        setState(() => _defaultSave = _DefaultSave.saving);
        _reportSaveRunning(context, isRunning: true);
      case YourRatesSaveCollision(:final entry) ||
          YourRatesSaveLabelTaken(:final entry):
        setState(() => _defaultSave = _DefaultSave.idle);
        _reportSaveRunning(context, isRunning: false);
        if (!_isAskingForLabel) unawaited(_askForLabel(entry));
      case YourRatesSaveSucceeded(:final saved):
        setState(() => _defaultSave = _DefaultSave.saved);
        if (_rateBeingSaved case final rate?) {
          context.read<MaterialCostFormBloc>().add(
            MaterialRateSavedAsDefault(rate, savedRateId: saved.id),
          );
        }
        _reportSaveRunning(context, isRunning: false);
      case YourRatesSaveFailed() || YourRatesSaveNoCompany():
        setState(() => _defaultSave = _DefaultSave.failed);
        _reportSaveRunning(context, isRunning: false);
      case YourRatesLoading() ||
          YourRatesRetrying() ||
          YourRatesLoaded() ||
          YourRatesSearchResults() ||
          YourRatesError():
        break;
    }
  }

  Future<void> _askForLabel(YourRateEntry entry) async {
    _isAskingForLabel = true;
    await showDialog<void>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: _saveBloc,
        child: EntryLabelDialog(entry: entry.copyWith(entryLabel: clearField)),
      ),
    );
    _isAskingForLabel = false;
  }

  void _foldEmptiedWaste() {
    // Storyboard CUJ 4 "Backspaced empty": fold once focus leaves the row.
    if (_wasteFocus.hasFocus || _noteFocus.hasFocus) return;
    if (_bloc.state.data.wastePercent != null) return;
    setState(() => _wasteExpanded = false);
  }

  @override
  void dispose() {
    unawaited(_saveBloc.close());
    _nameController.dispose();
    _quantityController.dispose();
    _rateController.dispose();
    _nameFocus.dispose();
    _quantityFocus.dispose();
    _rateFocus.dispose();
    _wasteController.dispose();
    _wasteFocus.dispose();
    _noteController.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<YourRatesBloc, YourRatesState>(
      bloc: _saveBloc,
      listener: _onDefaultSaveState,
      child: TapZoneScope(child: _buildFields(context)),
    );
  }

  Widget _buildFields(BuildContext context) {
    final l10n = context.l10n;
    final bloc = context.read<MaterialCostFormBloc>();
    return BlocConsumer<MaterialCostFormBloc, MaterialCostFormState>(
      // An attached price fills or clears the rate without the user typing.
      // A second price can share the first one's units, so its rate is
      // watched too. A looked-up saved rate can empty the waste the same way.
      listenWhen: (previous, current) =>
          previous.data.attachedPrice != current.data.attachedPrice ||
          previous.data.rate != current.data.rate ||
          previous.data.wastePercent != current.data.wastePercent,
      listener: (context, state) {
        _showAttachedRate(state.data);
        _showEmptiedWaste(state.data);
      },
      buildWhen: (previous, current) =>
          previous.data.unit != current.data.unit ||
          previous.data.rateStatus != current.data.rateStatus ||
          previous.data.offersSaveAsDefault !=
              current.data.offersSaveAsDefault ||
          ((current.data.offersSaveAsDefault ||
                  _defaultSave == _DefaultSave.saved) &&
              (previous.data.rate != current.data.rate ||
                  previous.data.itemName != current.data.itemName)) ||
          _isSaving(previous) != _isSaving(current) ||
          previous.data.opensQuantityOnly != current.data.opensQuantityOnly ||
          (current.data.opensQuantityOnly &&
              previous.data.quantity != current.data.quantity),
      builder: (context, state) => switch (state.data.quantityOnlyRate?.unit) {
        final unit? => _buildQuantityOnly(context, state, unit),
        null => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _RevealedFieldRow(
                key: const Key('material_name_row'),
                focusNode: _nameFocus,
                label: l10n.materialNameLabel,
                onHeightChanged: _reportsFieldRow(_FieldRow.name),
                onTap: _nameFocus.requestFocus,
                child: _SheetTextField(
                  key: const Key('material_name_field'),
                  readOnly: _isSaving(state),
                  controller: _nameController,
                  focusNode: _nameFocus,
                  cutsLongTextWhenIdle: true,
                  label: l10n.materialNameLabel,
                  hintText: l10n.materialNamePlaceholder,
                  inputFormatters: [_nameLengthFormatter],
                  onChanged: (value) {
                    _typedNameBeforeSample = null;
                    bloc.add(MaterialCostItemTypeChanged(value));
                  },
                ),
              ),
              _RevealedFieldRow(
                key: const Key('material_quantity_row'),
                focusNode: _quantityFocus,
                label: l10n.materialQuantityLabel,
                onHeightChanged: _reportsFieldRow(_FieldRow.quantity),
                onTap: _quantityFocus.requestFocus,
                child: Row(
                  spacing: CoreSpacing.space2,
                  children: [
                    Flexible(
                      child: _SheetTextField(
                        key: const Key('material_quantity_field'),
                        fitsText: true,
                        readOnly: _isSaving(state),
                        controller: _quantityController,
                        focusNode: _quantityFocus,
                        label: l10n.materialQuantityLabel,
                        hintText: l10n.materialQuantityPlaceholder,
                        keyboardType: _numberKeyboard,
                        onTap: _selectAll(_quantityController),
                        inputFormatters: [_quantityFormatter],
                        onChanged: (value) =>
                            bloc.add(MaterialQuantityUpdated(value)),
                      ),
                    ),
                    UnitPill(
                      key: const Key('material_unit_pill'),
                      unit: state.data.unit,
                      isEnabled: !_isSaving(state),
                      onUnitSelected: (unit) =>
                          bloc.add(MaterialUnitSelected(unit)),
                    ),
                  ],
                ),
              ),
              _RevealedWithGap(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SheetFieldRow(
                      key: const Key('material_rate_row'),
                      focusNode: _rateFocus,
                      label: l10n.materialRateLabel,
                      onHeightChanged: _reportsFieldRow(_FieldRow.rate),
                      labelTrailing:
                          state.data.rateStatus ==
                              RateStatus.sampleRateUnverified
                          ? CoreStatusBadge(
                              key: const Key('rate_status_badge'),
                              label: l10n.materialSampleRateBadge,
                              size: CoreStatusBadgeSize.compact,
                            )
                          : null,
                      trailingInset: CoreSpacing.space5,
                      onTap: _rateFocus.requestFocus,
                      child: Row(
                        spacing: CoreSpacing.space1,
                        children: [
                          Expanded(
                            child: Row(
                              // The field ends a cursor's width after its
                              // text, so the suffix starts 4 dp after the
                              // text as in the frame (`.fval .u`).
                              spacing: _rateSuffixGap,
                              children: [
                                Flexible(
                                  child: _SheetTextField(
                                    key: const Key('material_rate_field'),
                                    fitsText: true,
                                    readOnly: _isSaving(state),
                                    controller: _rateController,
                                    focusNode: _rateFocus,
                                    label: l10n.materialRateLabel,
                                    hintText: l10n.materialRatePlaceholder,
                                    keyboardType: _numberKeyboard,
                                    onTap: _selectAll(_rateController),
                                    inputFormatters: [_rateFormatter],
                                    onChanged: (value) =>
                                        bloc.add(MaterialRateUpdated(value)),
                                  ),
                                ),
                                if (state.data.unit case final unit?
                                    when _rateController.text.isNotEmpty)
                                  Flexible(
                                    child: Text(
                                      l10n.materialRatePerUnitSuffix(
                                        unit.symbol(l10n),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.textTheme.bodySmallRegular
                                          .copyWith(
                                            color: context.colorTheme.textBody,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (state.data.offersSaveAsDefault)
                            _SaveAsDefaultLink(
                              // Storyboard CUJ 4 "pressing a save button":
                              // while either save runs, both stay off.
                              isSaving:
                                  _defaultSave == _DefaultSave.saving ||
                                  _isSaving(state),
                              onTap: () => _saveAsDefault(state.data),
                            ),
                          if (_isRateMissing(state))
                            TapZone(
                              child: SizedBox(
                                width: _lookupButtonTapSize,
                                height: CoreOutlinedIconButton.boxSize,
                                child: OverflowBox(
                                  maxHeight:
                                      CoreOutlinedIconButton.tapTargetSize,
                                  child: CoreOutlinedIconButton(
                                    key: const Key('lookup_rate_button'),
                                    icon: CoreIcons.search,
                                    semanticLabel: l10n.yourRatesLookupButton,
                                    onTap: () => unawaited(_openRateLookup()),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_isRateMissing(state))
                      _FieldHint(
                        key: const Key('material_rate_lookup_hint'),
                        text: l10n.materialRateLookupHint(
                          l10n.materialRateLookupHintSearchIcon,
                        ),
                        emphasis: l10n.materialRateLookupHintSearchIcon,
                      ),
                    if (state.data.offersSaveAsDefault)
                      _SaveAsDefaultHint(data: state.data),
                    if (state.data.offersSaveAsDefault &&
                        _defaultSave == _DefaultSave.failed &&
                        state.data.rate == _rateBeingSaved)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          CoreSpacing.space5,
                          CoreSpacing.space2,
                          CoreSpacing.space5,
                          0,
                        ),
                        child: CoreInlineErrorRow(
                          key: const Key('save_as_default_error'),
                          message: l10n.yourRatesSaveFailedError,
                        ),
                      ),
                    if (_defaultSave == _DefaultSave.saved &&
                        state.data.rateStatus == RateStatus.ownRateConfirmed &&
                        state.data.itemName.trim() == _savedItemName)
                      _FieldHint(
                        key: const Key('saved_as_default_helper_text'),
                        text: l10n.materialSavedToYourRatesHint(
                          l10n.yourRatesName,
                          state.data.nameToFindRateBy.toLowerCase(),
                        ),
                        emphasis: l10n.yourRatesName,
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CoreSpacing.space5,
                  CoreSpacing.space4,
                  CoreSpacing.space5,
                  0,
                ),
                child: _buildWasteRow(context, isSaving: _isSaving(state)),
              ),
              widget.trailing ?? const SizedBox(height: CoreSpacing.space4),
            ],
          ),
        ),
      },
    );
  }

  Widget _buildWasteRow(BuildContext context, {required bool isSaving}) {
    final l10n = context.l10n;
    return BlocBuilder<MaterialCostFormBloc, MaterialCostFormState>(
      buildWhen: (previous, current) =>
          previous.data.wastePercent != current.data.wastePercent ||
          previous.data.isWasteSuggested != current.data.isWasteSuggested,
      builder: (context, state) {
        final data = state.data;
        final waste = data.wastePercent;
        return CoreDetailsRow(
          key: const Key('material_waste_row'),
          label: l10n.materialWasteLabel,
          value: switch (waste) {
            null => l10n.materialWasteUnsetText,
            _ => '${formatTrimmedNumber(waste)}%',
          },
          expanded: _wasteExpanded,
          onToggle: _toggleWasteRow,
          actionLabel: l10n.materialAddNoteLink,
          onAction: _openNoteField,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CoreUnderlineTextField(
                key: const Key('material_waste_field'),
                size: CoreUnderlineTextFieldSize.compact,
                label: l10n.materialWasteLabel,
                controller: _wasteController,
                focusNode: _wasteFocus,
                readOnly: isSaving,
                keyboardType: _numberKeyboard,
                inputFormatters: [_wasteFormatter],
                suffixText: '%',
                selectAllOnFocus: true,
                onChanged: (value) => _bloc.add(MaterialWasteUpdated(value)),
                helperText: switch (waste) {
                  null => l10n.materialWasteNoSuggestionHint,
                  _ when data.isWasteSuggested =>
                    l10n.materialWasteSuggestedHint,
                  _ => null,
                },
              ),
              const SizedBox(height: CoreSpacing.space4),
              CoreUnderlineTextField(
                key: const Key('material_note_field'),
                size: CoreUnderlineTextFieldSize.compact,
                label: l10n.materialNoteLabel,
                hintText: l10n.materialNotePlaceholder,
                controller: _noteController,
                focusNode: _noteFocus,
                readOnly: isSaving,
                onChanged: (value) => _bloc.add(MaterialNoteUpdated(value)),
              ),
            ],
          ),
        );
      },
    );
  }

  void _toggleWasteRow() {
    if (_wasteExpanded) {
      _wasteFocus.unfocus();
      _noteFocus.unfocus();
    }
    setState(() => _wasteExpanded = !_wasteExpanded);
  }

  void _openNoteField() {
    setState(() => _wasteExpanded = true);
    _noteFocus.requestFocus();
  }

  Widget _buildQuantityOnly(
    BuildContext context,
    MaterialCostFormState state,
    Unit unit,
  ) {
    final l10n = context.l10n;
    final quantity = state.data.quantity;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeightReporter(
            key: _quantityQuestionKey,
            onHeightChanged: _reportsFieldRow(_FieldRow.quantityQuestion),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                CoreSpacing.space5,
                CoreSpacing.space3,
                CoreSpacing.space5,
                0,
              ),
              child: CoreUnderlineTextField(
                key: const Key('material_quantity_field'),
                size: CoreUnderlineTextFieldSize.large,
                label: l10n.materialQuantityQuestion(
                  unit.countName(l10n, _pluralUnitCount),
                ),
                hintText: l10n.materialQuantityPlaceholder,
                controller: _quantityController,
                focusNode: _quantityFocus,
                readOnly: _isSaving(state),
                keyboardType: _numberKeyboard,
                onTap: _selectAll(_quantityController),
                inputFormatters: [_quantityFormatter],
                unitText: quantity == null
                    ? null
                    : unit.countName(l10n, quantity),
                onChanged: (value) => _bloc.add(MaterialQuantityUpdated(value)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              CoreSpacing.space5,
              CoreSpacing.space4,
              CoreSpacing.space5,
              0,
            ),
            child: _buildWasteRow(context, isSaving: _isSaving(state)),
          ),
          widget.trailing ?? const SizedBox(height: CoreSpacing.space4),
        ],
      ),
    );
  }

  void _showWholeQuantityQuestion() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _wasteFocus.hasFocus || _noteFocus.hasFocus) return;
      // On a short phone the pad scrolls the form to the number, which cuts
      // the question above it. Without the pad there is room for both.
      _quantityQuestionKey.currentContext?.findRenderObject()?.showOnScreen();
    });
  }

  void _showAttachedRate(MaterialCostFormData data) {
    final rate = data.rate;
    if (double.tryParse(_rateController.text) == rate) return;
    _rateController.text = rate?.toStringAsFixed(2) ?? '';
  }

  void _showEmptiedWaste(MaterialCostFormData data) {
    if (data.wastePercent != null || _wasteFocus.hasFocus) return;
    _wasteController.text = '';
  }

  MaterialCostFormBloc get _bloc => context.read<MaterialCostFormBloc>();

  ValueChanged<double?> _reportsFieldRow(_FieldRow row) => (height) {
    switch (height) {
      case null:
        _fieldRowHeights.remove(row);
      case final height:
        _fieldRowHeights[row] = height;
    }
    _publishTallestFieldRowAfterLayout();
  };

  void _publishTallestFieldRowAfterLayout() {
    if (_isTallestFieldRowScheduled || widget.tallestFieldRow == null) return;
    _isTallestFieldRowScheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _isTallestFieldRowScheduled = false;
        final tallestFieldRow = widget.tallestFieldRow;
        if (!mounted || tallestFieldRow == null) return;
        tallestFieldRow.value = _fieldRowHeights.values.fold(0, math.max);
      })
      ..ensureVisualUpdate();
  }

  TextInputType get _numberKeyboard {
    // TextInputType.none, not readOnly, keeps the caret and Paste while the
    // phone's keyboard stays down (CoreNumberKeypad docs).
    return widget.numberPad == null
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.none;
  }

  VoidCallback? _selectAll(TextEditingController controller) =>
      widget.numberPad == null
      ? null
      : () => controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: controller.text.length,
        );

  void _followFocus(
    FocusNode focus,
    TextEditingController controller,
    TextInputFormatter formatter,
    ValueChanged<String> onChanged, {
    String Function(String value)? shown,
  }) {
    final numberPad = widget.numberPad;
    if (numberPad == null) return;
    if (focus.hasFocus) {
      _selectAll(controller)?.call();
      final l10n = context.l10n;
      numberPad.value = NumberPadSession(
        controller: controller,
        formatter: formatter,
        onChanged: onChanged,
        putBackLabelOf: (value) =>
            numberPadPutBackLabel(l10n, value, shown: shown),
      );
    } else {
      // Flutter tells the field losing focus before the one gaining it, so a
      // move to the other number field puts its session back after this.
      numberPad.value = null;
    }
  }

  void _fillFromEditedItem(MaterialCostItem item) {
    context.read<MaterialCostFormBloc>().add(MaterialCostEditOpened(item));
    _nameController.text = item.itemName;
    _quantityController.text = formatTrimmedNumber(item.quantity.value);
    _rateController.text = formatTrimmedNumber(item.unitPrice.amount);
    _wasteController.text = switch (item.wastePercent) {
      final waste? => formatTrimmedNumber(waste),
      null => '',
    };
    _noteController.text = item.description ?? '';
    _wasteExpanded = item.description != null;
  }

  void _fillFromUnfinishedLine(UnfinishedCostLine line) {
    _bloc.add(MaterialCostFormResumed(line, savedItem: widget.editedItem));
    _nameController.text = line.itemName;
    _quantityController.text = _typedNumber(line.quantity);
    _rateController.text = _typedNumber(line.rate);
    _wasteController.text = _typedNumber(line.wastePercent);
    _noteController.text = line.note ?? '';
    _wasteExpanded = line.note != null;
  }

  String _typedNumber(double? value) =>
      value == null ? '' : formatTrimmedNumber(value);

  bool _isRateMissing(MaterialCostFormState state) =>
      state.data.rateStatus == RateStatus.missing;

  bool _isSaving(MaterialCostFormState state) =>
      state is MaterialCostFormSubmitting ||
      state is MaterialCostFormSuccess ||
      state is MaterialCostFormDeleted;

  late final TextInputFormatter _wasteFormatter =
      TextInputFormatter.withFunction((previous, next) {
        final text = next.text.replaceAll(',', '.');
        final fits =
            _wasteDigits.hasMatch(text) &&
            (double.tryParse(text) ?? 0) <=
                MaterialCostFormData.maxWastePercent;
        return fits ? next.copyWith(text: text) : previous;
      });

  TextInputFormatter _decimalLimitFormatter({required int decimals}) {
    final allowed = RegExp('^\\d{0,$_maxWholeDigits}(\\.\\d{0,$decimals})?\$');
    return TextInputFormatter.withFunction((previous, next) {
      // A phone set to a comma-decimal language shows a comma key.
      final text = next.text.replaceAll(',', '.');
      return allowed.hasMatch(text) ? next.copyWith(text: text) : previous;
    });
  }
}

class _SaveAsDefaultHint extends StatelessWidget {
  final MaterialCostFormData data;

  const _SaveAsDefaultHint({required this.data});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _FieldHint(
      key: const Key('save_as_default_helper_text'),
      text: SampleRateExplanation.text(
        l10n,
        rate: data.rate,
        unit: data.unit,
        itemName: data.nameToFindRateBy,
      ),
      emphasis: l10n.yourRatesName,
    );
  }
}

// TODO: [CA-1510] use CoreUI's text link once it exists. https://ripplearc.youtrack.cloud/issue/CA-1510
class _SaveAsDefaultLink extends StatelessWidget {
  final bool isSaving;
  final VoidCallback onTap;

  const _SaveAsDefaultLink({required this.isSaving, required this.onTap});

  @override
  Widget build(BuildContext context) => TapZone(child: _buildLink(context));

  Widget _buildLink(BuildContext context) {
    final label = context.l10n.materialSaveAsDefaultLink;
    final style = context.textTheme.bodyLargeSemiBold.copyWith(
      color: isSaving
          ? context.colorTheme.textDisable
          : context.colorTheme.textLink,
    );
    final drawnSize = _textSize(context, label, style);
    final tapAction = isSaving ? null : onTap;
    // The link is drawn at its text height, and its screen-reader node is
    // 48 dp tall around it, so the tap-target check measures the link.
    return SizedBox.fromSize(
      size: drawnSize,
      child: OverflowBox(
        minHeight: math.max(TapZone.minSize, drawnSize.height),
        maxHeight: math.max(TapZone.minSize, drawnSize.height),
        child: Semantics(
          button: true,
          enabled: !isSaving,
          label: label,
          onTap: tapAction,
          excludeSemantics: true,
          child: GestureDetector(
            key: const Key('save_as_default_link'),
            behavior: HitTestBehavior.opaque,
            onTap: tapAction,
            child: Center(child: Text(label, style: style)),
          ),
        ),
      ),
    );
  }

  Size _textSize(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }
}

class _FieldHint extends StatelessWidget {
  final String text;
  final String? emphasis;

  const _FieldHint({super.key, required this.text, this.emphasis});

  @override
  Widget build(BuildContext context) {
    final colorTheme = context.colorTheme;
    final style = context.textTheme.bodySmallRegular.copyWith(
      color: colorTheme.textBody,
    );
    final emphasis = this.emphasis;
    final at = emphasis == null ? -1 : text.indexOf(emphasis);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CoreSpacing.space5,
        CoreSpacing.space3,
        CoreSpacing.space5,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: CoreSpacing.space2,
        children: [
          CoreIconWidget(
            icon: CoreIcons.info,
            size: CoreIconSize.size16,
            color: colorTheme.iconGrayMid,
          ),
          Expanded(
            // A translation without the bold words shows as plain text.
            child: emphasis == null || at < 0
                ? Text(text, style: style)
                : Text.rich(
                    TextSpan(
                      style: style,
                      children: [
                        TextSpan(text: text.substring(0, at)),
                        TextSpan(
                          text: emphasis,
                          style: context.textTheme.bodySmallSemiBold.copyWith(
                            color: colorTheme.textHeadline,
                          ),
                        ),
                        TextSpan(text: text.substring(at + emphasis.length)),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// TODO: [CA-1158] replace with CoreUI's underline-style text field once it exists. https://ripplearc.youtrack.cloud/issue/CA-1158
class _SheetTextField extends StatelessWidget {
  static const double _minDrawnHeight = CoreSpacing.space6;
  static const double _minTapHeight = CoreSpacing.space12;
  static const double _tapWidth = CoreSpacing.space12;
  static const double _cursorAllowance = 3;
  static const double _selectionAlpha = 0.30;

  final TextEditingController controller;
  final FocusNode focusNode;
  final String label;
  final String hintText;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String> onChanged;
  final VoidCallback? onTap;
  final bool readOnly;

  final bool fitsText;

  final bool cutsLongTextWhenIdle;

  const _SheetTextField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.label,
    required this.hintText,
    required this.onChanged,
    required this.readOnly,
    this.fitsText = false,
    this.cutsLongTextWhenIdle = false,
    this.keyboardType,
    this.inputFormatters,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => TapZone(
    child: LayoutBuilder(
      builder: (context, constraints) =>
          _buildField(context, constraints.maxWidth),
    ),
  );

  Widget _buildField(BuildContext context, double maxWidth) {
    final colorTheme = context.colorTheme;
    final textTheme = context.textTheme;
    final textStyle = textTheme.bodyLargeRegular.copyWith(
      color: colorTheme.textHeadline,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([controller, focusNode]),
      builder: (context, _) {
        final textSize = _measureText(context, textStyle);
        final showsCutText =
            cutsLongTextWhenIdle &&
            !focusNode.hasFocus &&
            controller.text.isNotEmpty &&
            textSize.width > maxWidth;
        // Never wider than the row leaves, so large text scrolls in the field
        // instead of pushing the row off the screen.
        final width = fitsText ? math.min(textSize.width, maxWidth) : null;
        // As tall as one line at the user's text size, so large text sits
        // below the label instead of being clipped over it.
        final drawnHeight = math.max(_minDrawnHeight, textSize.height);
        final tapHeight = math.max(_minTapHeight, drawnHeight);
        return SizedBox(
          height: drawnHeight,
          width: width,
          // The tap area grows up from the text's bottom edge, over the
          // label, so it ends where the row ends and never reaches the row
          // below. A tap under the text still lands on this field's row.
          child: OverflowBox(
            alignment: Alignment.bottomLeft,
            minHeight: tapHeight,
            maxHeight: tapHeight,
            minWidth: width == null ? null : math.max(width, _tapWidth),
            maxWidth: width == null ? null : math.max(width, _tapWidth),
            child: Semantics(
              label: label,
              child: TextSelectionTheme(
                data: TextSelectionTheme.of(context).copyWith(
                  // The storyboard tints a selection with the accent at 30 %,
                  // the alpha Android uses (cuj456_screen.css .tsel).
                  selectionColor: colorTheme.outlineFocus.withValues(
                    alpha: _selectionAlpha,
                  ),
                ),
                child: Stack(
                  children: [
                    TextField(
                      controller: controller,
                      focusNode: focusNode,
                      readOnly: readOnly,
                      keyboardType: keyboardType,
                      inputFormatters: inputFormatters,
                      onChanged: onChanged,
                      onTap: onTap,
                      maxLines: 1,
                      cursorColor: colorTheme.textHeadline,
                      style: showsCutText
                          ? textStyle.copyWith(
                              color: textStyle.color?.withValues(alpha: 0),
                            )
                          : textStyle,
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.only(
                          top: tapHeight - drawnHeight,
                        ),
                        hintText: hintText,
                        hintStyle: textTheme.bodyLargeRegular.copyWith(
                          color: colorTheme.textBody,
                        ),
                      ),
                    ),
                    if (showsCutText)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: Align(
                              alignment: Alignment.bottomLeft,
                              child: Text(
                                controller.text,
                                key: const Key('sheet_field_cut_text'),
                                style: _fieldStyle(context, textStyle),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  TextStyle _fieldStyle(BuildContext context, TextStyle style) =>
      Theme.of(context).textTheme.bodyLarge?.merge(style) ?? style;

  Size _measureText(BuildContext context, TextStyle style) {
    final shownStyle = _fieldStyle(context, style);
    final painter = TextPainter(
      // Measures what the controller paints, such as "$52.00" for "52".
      text: controller.text.isEmpty
          ? TextSpan(text: hintText, style: shownStyle)
          : controller.buildTextSpan(
              context: context,
              style: shownStyle,
              withComposing: false,
            ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final size = Size(painter.width + _cursorAllowance, painter.height);
    painter.dispose();
    return size;
  }
}

class _RevealedFieldRow extends SheetFieldRow {
  const _RevealedFieldRow({
    super.key,
    required super.label,
    required super.child,
    super.onTap,
    super.focusNode,
    super.onHeightChanged,
  });

  @override
  Widget build(BuildContext context) => _RevealedWithGap(super.build(context));
}

class _RevealedWithGap extends SingleChildRenderObjectWidget {
  const _RevealedWithGap(Widget child) : super(child: child);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRevealedWithGap();
}

class _RenderRevealedWithGap extends RenderProxyBox {
  static const _gap = EdgeInsets.only(bottom: CoreSpacing.space3);

  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    // Storyboard "Reserve then scroll": whole row + 12, after the pad's layout.
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        if (!attached) return;
        super.showOnScreen(
          rect: _gap.inflateRect(Offset.zero & size),
          duration: duration,
          curve: curve,
        );
      })
      ..ensureVisualUpdate();
  }
}

enum _FieldRow { name, quantity, rate, quantityQuestion }
