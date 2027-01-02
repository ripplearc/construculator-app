import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/last_used_unit_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/your_rates_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/identifiers/interfaces/id_generator.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'material_cost_form_event.dart';
part 'material_cost_form_state.dart';

const double _minRate = 0.01;
const double _maxRate = 999999.99;
const double _quantityColumnLimit = 1e14;
const double _lineTotalColumnLimit = 1e16;

/// BLoC for managing the material cost form: name, quantity, unit and rate,
/// and the validation that decides when Add is enabled.
///
/// Add saves the line on the phone and finishes without waiting for the
/// server. The line gets its id when the form opens and keeps it through every
/// retry, so a line the server already has is updated and never added twice.
///
/// After every change it keeps the form as the unfinished line on the phone,
/// so the line survives the phone closing the app. A form that is still as it
/// opened keeps nothing. Adding or saving the line, deleting it, discarding
/// it, or changing it back to how it opened removes the line this form kept.
class MaterialCostFormBloc
    extends Bloc<MaterialCostFormEvent, MaterialCostFormState> {
  final CostItemRepository _repository;
  final LastUsedUnitRepository _lastUsedUnitRepository;
  final YourRatesRepository _yourRatesRepository;
  final UnfinishedCostLineRepository _unfinishedLineRepository;
  final Clock _clock;
  final String _lineId;

  MaterialCostFormData _formValuesAtOpening = const MaterialCostFormData();
  RememberedUnits _rememberedUnits = RememberedUnits.none;
  bool _unitPicked = false;
  String _estimateId = '';
  bool _openingValuesKnown = false;
  bool _hasSavedUnfinishedLine = false;
  final Completer<void> _startFinished = Completer<void>();

  /// Completes when [MaterialCostFormStarted] has been handled, on every
  /// path out of the handler.
  @visibleForTesting
  Future<void> get startFinished => _startFinished.future;

  MaterialCostFormBloc({
    required this._repository,
    required this._lastUsedUnitRepository,
    required this._yourRatesRepository,
    required this._unfinishedLineRepository,
    required this._clock,
    required IdGenerator idGenerator,
  }) : _lineId = idGenerator.newId(),
       super(const MaterialCostFormInitial()) {
    on<MaterialCostFormStarted>(_onStarted);
    on<MaterialSavedRateRecalled>(_onSavedRateRecalled);
    on<MaterialNamePrefilled>(_onNamePrefilled);
    on<MaterialRateLookedUp>(
      (e, emit) => _emit(
        emit,
        (d) => d.copyWith(
          itemName: d.isItemNameValid ? d.itemName : e.entry.itemName,
          rate: e.entry.rate.amount,
          unit: e.entry.unit ?? d.unit,
          attachedPrice: _attach(e.entry.unit),
          rateStatus: RateStatus.ownRateConfirmed,
          recalledRateId: e.entry.id,
          wastePercent: d.isWasteSuggested ? null : d.wastePercent,
          isFromSampleFile: false,
          typedSearchName: null,
          savedDefaultRate: null,
        ),
      ),
    );
    on<MaterialSampleRatePicked>(
      (e, emit) => _emit(
        emit,
        (d) => d.copyWith(
          itemName: e.itemName,
          rate: e.rate,
          unit: e.unit ?? d.unit,
          attachedPrice: _attach(e.unit, e.measureUnit),
          rateStatus: RateStatus.sampleRateUnverified,
          recalledRateId: null,
          isFromSampleFile: true,
          typedSearchName: e.typedName.trim().isEmpty ? null : e.typedName,
          savedDefaultRate: null,
        ),
      ),
    );
    on<MaterialRateSavedAsDefault>(
      (e, emit) => _emit(
        emit,
        (d) => d.rate == e.rate
            ? d.copyWith(
                rateStatus: RateStatus.ownRateConfirmed,
                // Your rates holds the price for this unit only.
                attachedPrice: d.attachedPrice ?? _attach(d.unit),
                isFromSampleFile: false,
                recalledRateId: e.savedRateId,
                savedDefaultRate: e.rate,
              )
            : d,
      ),
    );
    on<MaterialRateSaveRunningChanged>(
      (e, emit) =>
          _emit(emit, (d) => d.copyWith(isRateSaveRunning: e.isRunning)),
    );
    on<MaterialCostItemTypeChanged>(
      (e, emit) => _emit(
        emit,
        (d) => _withRememberedUnit(
          d.copyWith(
            itemName: e.value,
            recalledRateId: null,
            typedSearchName: _isOpenedName(e.value)
                ? _formValuesAtOpening.typedSearchName
                : null,
            savedDefaultRate: null,
          ),
        ),
      ),
    );
    on<MaterialQuantityUpdated>(
      (e, emit) =>
          _emit(emit, (d) => d.copyWith(quantity: double.tryParse(e.value))),
    );
    on<MaterialUnitSelected>((e, emit) {
      _unitPicked = true;
      _emit(emit, (d) => _withPickedUnit(d, e.unit));
    });
    on<MaterialRateUpdated>(_onRateUpdated);
    on<MaterialWasteUpdated>(_onWasteUpdated);
    on<MaterialNoteUpdated>(
      (e, emit) => _emit(
        emit,
        (d) => d.copyWith(note: e.value.trim().isEmpty ? null : e.value),
      ),
    );
    on<MaterialCostFormSubmitted>(_onSubmitted);
    on<MaterialCostEditOpened>(_onEditOpened);
    on<MaterialCostFormResumed>(_onResumed);
    on<MaterialCostDeleteRequested>(_onDeleteRequested);
    on<MaterialCostFormDiscarded>((_, _) => _removeUnfinishedLine());
  }

  void _onEditOpened(
    MaterialCostEditOpened event,
    Emitter<MaterialCostFormState> emit,
  ) {
    final opened = _validated(_valuesOf(event.item));
    _formValuesAtOpening = opened;
    _openingValuesKnown = true;
    emit(MaterialCostFormEditing(opened));
  }

  MaterialCostFormData _valuesOf(MaterialCostItem item) {
    final isSampleRate = item.rateStatus == RateStatus.sampleRateUnverified;
    return MaterialCostFormData(
      itemName: item.itemName,
      quantity: item.quantity.value,
      unit: item.quantity.unit,
      rate: item.unitPrice.amount,
      rateStatus: item.rateStatus,
      // A saved line keeps one unit, so a change to any other unit clears a
      // sample price.
      attachedPrice: isSampleRate ? _attach(item.quantity.unit) : null,
      wastePercent: item.wastePercent,
      note: item.description,
      editedItem: item,
      isFromSampleFile: isSampleRate,
      typedSearchName: item.typedSearchName,
    );
  }

  void _onResumed(
    MaterialCostFormResumed event,
    Emitter<MaterialCostFormState> emit,
  ) {
    final line = event.line;
    final saved = event.savedItem;
    final opened = saved == null
        ? const MaterialCostFormData()
        : _valuesOf(saved);
    final buyUnit = line.attachedBuyUnit;
    final resumed = _validated(
      opened.copyWith(
        itemName: line.itemName,
        quantity: line.quantity,
        unit: line.unit,
        rate: line.rate,
        rateStatus: line.rateStatus,
        attachedPrice: buyUnit == null
            ? null
            : AttachedPrice(
                buyUnit: buyUnit,
                measureUnit: line.attachedMeasureUnit,
              ),
        wastePercent: line.wastePercent,
        note: line.note,
        isFromSampleFile: line.isFromSampleFile,
        typedSearchName: line.typedSearchName,
        savedDefaultRate: line.savedDefaultRate,
      ),
    );
    _formValuesAtOpening = _validated(opened);
    _openingValuesKnown = true;
    _hasSavedUnfinishedLine = true;
    _unitPicked = line.unit != null;
    emit(
      MaterialCostFormEditing(
        resumed.copyWith(hasUnsavedChanges: _differsFromOpened(resumed)),
      ),
    );
  }

  Future<void> _onDeleteRequested(
    MaterialCostDeleteRequested event,
    Emitter<MaterialCostFormState> emit,
  ) async {
    final draft = state.data;
    final edited = draft.editedItem;
    if (edited == null ||
        state is MaterialCostFormSubmitting ||
        state is MaterialCostFormSuccess ||
        state is MaterialCostFormDeleted) {
      return;
    }
    emit(MaterialCostFormSubmitting(draft));
    final result = await _repository.deleteCostItem(edited.id);
    emit(
      result.fold(
        (failure) =>
            MaterialCostFormFailure(draft, failure, whileDeleting: true),
        (_) {
          _removeUnfinishedLine();
          return MaterialCostFormDeleted(draft);
        },
      ),
    );
  }

  Future<void> _onStarted(
    MaterialCostFormStarted event,
    Emitter<MaterialCostFormState> emit,
  ) async {
    try {
      await _start(event, emit);
    } finally {
      if (!_startFinished.isCompleted) _startFinished.complete();
    }
  }

  Future<void> _start(
    MaterialCostFormStarted event,
    Emitter<MaterialCostFormState> emit,
  ) async {
    _estimateId = event.estimateId;
    _rememberedUnits = await _lastUsedUnitRepository.getLastUnits(
      CostItemType.material,
    );
    if (_current().isEditingExistingLine || _openingValuesKnown) return;
    // A recalled rate brings its own unit, or none so the user picks one.
    if (_formValuesAtOpening.recalledRateId != null) return;
    final current = _current();
    if (_withRememberedUnit(current).unit != current.unit) {
      _emit(emit, _withRememberedUnit);
    }
    _formValuesAtOpening = _current();
    _openingValuesKnown = true;
  }

  MaterialCostFormData _withRememberedUnit(MaterialCostFormData data) {
    // A name change must not swap the unit under a number already entered.
    if (_keepsShownUnit(data)) return data;
    return data.copyWith(unit: _rememberedUnits.forItem(data.itemName));
  }

  bool _keepsShownUnit(MaterialCostFormData data) =>
      data.unit != null &&
      (_unitPicked || data.quantity != null || data.rate != null);

  MaterialCostFormData _withPickedUnit(MaterialCostFormData data, Unit unit) {
    final picked = data.copyWith(unit: unit);
    final price = data.attachedPrice;
    if (price == null || price.allows(unit)) return picked;
    return picked.copyWith(
      rate: null,
      rateStatus: RateStatus.missing,
      attachedPrice: null,
    );
  }

  AttachedPrice? _attach(Unit? buyUnit, [Unit? measureUnit]) {
    // A rate without a unit fits any unit, so no unit change clears it.
    if (buyUnit == null) return null;
    return AttachedPrice(buyUnit: buyUnit, measureUnit: measureUnit);
  }

  void _onSavedRateRecalled(
    MaterialSavedRateRecalled event,
    Emitter<MaterialCostFormState> emit,
  ) {
    final entry = event.entry;
    _emit(emit, (d) {
      final recalled = d.copyWith(
        itemName: entry.itemName,
        rate: entry.rate.amount,
        unit: entry.unit,
        attachedPrice: _attach(entry.unit),
        rateStatus: RateStatus.ownRateConfirmed,
        recalledRateId: entry.id,
        wastePercent: null,
        quantityOnlyRate: entry.unit == null ? null : entry,
        savedDefaultRate: null,
      );
      _formValuesAtOpening = recalled;
      return recalled;
    });
  }

  void _onNamePrefilled(
    MaterialNamePrefilled event,
    Emitter<MaterialCostFormState> emit,
  ) {
    _emit(emit, (d) {
      final prefilled = _withRememberedUnit(
        d.copyWith(itemName: event.name, recalledRateId: null),
      );
      _formValuesAtOpening = _formValuesAtOpening.copyWith(
        itemName: event.name,
        unit: prefilled.unit,
      );
      return prefilled;
    });
  }

  void _onRateUpdated(
    MaterialRateUpdated event,
    Emitter<MaterialCostFormState> emit,
  ) {
    final rate = double.tryParse(event.value);
    _emit(emit, (d) {
      final isStoredRate = _isStoredRate(rate, d);
      return d.copyWith(
        rate: rate,
        rateStatus: switch (rate) {
          null => RateStatus.missing,
          _ when isStoredRate => _formValuesAtOpening.rateStatus,
          _ => RateStatus.ownRateUnconfirmed,
        },
        attachedPrice: isStoredRate ? _formValuesAtOpening.attachedPrice : null,
        isFromSampleFile:
            d.isFromSampleFile ||
            (isStoredRate && _formValuesAtOpening.isFromSampleFile),
        recalledRateId: null,
      );
    });
  }

  bool _isStoredRate(double? rate, MaterialCostFormData data) {
    final opened = _formValuesAtOpening;
    // The number of a sample price is the sample price only in its own unit,
    // and only until it is saved as the default.
    return data.isEditingExistingLine &&
        rate == opened.rate &&
        rate != data.savedDefaultRate &&
        (opened.attachedPrice == null || data.unit == opened.unit);
  }

  void _onWasteUpdated(
    MaterialWasteUpdated event,
    Emitter<MaterialCostFormState> emit,
  ) {
    final waste = double.tryParse(event.value);
    if (waste != null &&
        !(waste >= 0 && waste <= MaterialCostFormData.maxWastePercent)) {
      return;
    }
    _emit(emit, (d) => d.copyWith(wastePercent: waste));
  }

  void _emit(
    Emitter<MaterialCostFormState> emit,
    MaterialCostFormData Function(MaterialCostFormData) update,
  ) {
    if (state is MaterialCostFormSubmitting ||
        state is MaterialCostFormSuccess ||
        state is MaterialCostFormDeleted) {
      return;
    }
    final updated = _validated(update(_current()));
    final next = updated.copyWith(
      hasUnsavedChanges: _differsFromOpened(updated),
    );
    emit(switch (state) {
      MaterialCostFormFailure(whileDeleting: false, :final failure) =>
        MaterialCostFormFailure(next, failure),
      _ => MaterialCostFormEditing(next),
    });
    if (!_openingValuesKnown) return;
    next.hasUnsavedChanges
        ? _keepUnfinishedLine(next)
        : _removeUnfinishedLine();
  }

  void _keepUnfinishedLine(MaterialCostFormData data) {
    _hasSavedUnfinishedLine = true;
    unawaited(
      _unfinishedLineRepository.save(
        UnfinishedCostLine(
          category: CostItemType.material,
          estimateId: data.editedItem?.estimateId ?? _estimateId,
          costItemId: data.editedItem?.id,
          itemName: data.itemName,
          quantity: data.quantity,
          unit: data.unit,
          rate: data.rate,
          rateStatus: data.rateStatus,
          attachedBuyUnit: data.attachedPrice?.buyUnit,
          attachedMeasureUnit: data.attachedPrice?.measureUnit,
          wastePercent: data.wastePercent,
          note: data.note,
          isFromSampleFile: data.isFromSampleFile,
          typedSearchName: data.typedSearchName,
          savedDefaultRate: data.savedDefaultRate,
          updatedAt: _clock.now(),
        ),
      ),
    );
  }

  void _removeUnfinishedLine() {
    if (!_hasSavedUnfinishedLine) return;
    _hasSavedUnfinishedLine = false;
    unawaited(_unfinishedLineRepository.remove());
  }

  Future<void> _onSubmitted(
    MaterialCostFormSubmitted event,
    Emitter<MaterialCostFormState> emit,
  ) async {
    if (state is MaterialCostFormSubmitting ||
        state is MaterialCostFormSuccess ||
        state is MaterialCostFormDeleted ||
        _current().isRateSaveRunning) {
      return;
    }
    final draft = _validated(_current());
    final quantity = draft.quantity;
    final rate = draft.rate;
    final unit = draft.unit;
    if (!draft.isValid || quantity == null || rate == null || unit == null) {
      emit(MaterialCostFormEditing(draft));
      return;
    }
    emit(MaterialCostFormSubmitting(draft));
    final edited = draft.editedItem;
    final line = _buildCostItem(
      draft,
      event.estimateId,
      quantity: quantity,
      rate: rate,
      unit: unit,
      existing: edited,
    );
    final result = edited == null
        ? await _repository.addCostItemOnPhone(line)
        : await _repository.updateCostItem(line);
    await result.fold(
      (failure) async => emit(MaterialCostFormFailure(draft, failure)),
      (saved) async {
        if (edited == null) {
          await _lastUsedUnitRepository.saveLastUnit(
            CostItemType.material,
            draft.itemName,
            unit,
          );
        }
        if (draft.recalledRateId case final rateId?) {
          // The line is already added, so a failed record must not stop the
          // user. The rate then keeps its older "Used" date.
          await _yourRatesRepository.recordRateUse(rateId);
        }
        _removeUnfinishedLine();
        emit(MaterialCostFormSuccess(draft, saved));
      },
    );
  }

  MaterialCostItem _buildCostItem(
    MaterialCostFormData draft,
    String estimateId, {
    required double quantity,
    required double rate,
    required Unit unit,
    MaterialCostItem? existing,
  }) {
    final now = _clock.now().toUtc();
    return MaterialCostItem(
      id: existing?.id ?? _lineId,
      estimateId: estimateId,
      itemName: draft.itemName.trim(),
      calculation: {
        ...?existing?.calculation,
        'unit_price': rate,
        'quantity': quantity,
      },
      itemTotalCost: draft.lineTotal,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      // TODO: [CA-1223] no multi-currency support yet. https://ripplearc.youtrack.cloud/issue/CA-1223
      currency: 'USD',
      unitPrice: Money(amount: rate),
      quantity: Quantity(value: quantity, unit: unit),
      wastePercent: draft.wastePercent,
      rateStatus: draft.rateStatus,
      quantityProvenance:
          existing != null && quantity == existing.quantity.value
          ? existing.quantityProvenance
          : QuantityProvenance.manual,
      calculatorFormula: existing != null && quantity == existing.quantity.value
          ? existing.calculatorFormula
          : null,
      productLink: existing?.productLink,
      description: draft.note,
      typedSearchName: draft.typedSearchName?.trim(),
    );
  }

  bool _isOpenedName(String name) =>
      name.trim() == _formValuesAtOpening.itemName.trim();

  bool _differsFromOpened(MaterialCostFormData data) =>
      !_isOpenedName(data.itemName) ||
      data.quantity != _formValuesAtOpening.quantity ||
      data.unit != _formValuesAtOpening.unit ||
      data.rate != _formValuesAtOpening.rate ||
      data.isSampleRate != _formValuesAtOpening.isSampleRate ||
      data.wastePercent != _formValuesAtOpening.wastePercent ||
      data.note != _formValuesAtOpening.note;

  MaterialCostFormData _current() {
    return switch (state) {
      MaterialCostFormEditing(:final data) => data,
      MaterialCostFormSubmitting(:final data) => data,
      MaterialCostFormSuccess(:final data) => data,
      MaterialCostFormFailure(:final data) => data,
      MaterialCostFormDeleted(:final data) => data,
      MaterialCostFormInitial() => const MaterialCostFormData(),
    };
  }

  MaterialCostFormData _validated(MaterialCostFormData draft) {
    final errors = <MaterialFormField, MaterialFieldError>{};
    final hasQuantity = _validateQuantity(draft.quantity, errors);
    final hasRate = _validateRate(draft.rate, errors);
    final fitsLineTotal = switch ((
      hasQuantity,
      hasRate,
      draft.quantity,
      draft.rate,
    )) {
      (true, true, final quantity?, final rate?) => _validateLineTotal(
        quantity * (1 + (draft.wastePercent ?? 0) / 100),
        rate,
        errors,
      ),
      _ => true,
    };
    return draft.copyWith(
      isValid:
          draft.isItemNameValid &&
          hasQuantity &&
          draft.unit != null &&
          hasRate &&
          fitsLineTotal,
      fieldErrors: errors,
    );
  }

  bool _validateLineTotal(
    double quantity,
    double rate,
    Map<MaterialFormField, MaterialFieldError> errors,
  ) {
    if (quantity * rate < _lineTotalColumnLimit) return true;
    errors[MaterialFormField.quantity] = MaterialFieldError.quantityTooLarge;
    return false;
  }

  bool _validateQuantity(
    double? quantity,
    Map<MaterialFormField, MaterialFieldError> errors,
  ) {
    if (quantity == null) return false;
    if (!(quantity > 0 && quantity.isFinite)) {
      errors[MaterialFormField.quantity] =
          MaterialFieldError.quantityNotPositive;
      return false;
    }
    if (quantity >= _quantityColumnLimit) {
      errors[MaterialFormField.quantity] = MaterialFieldError.quantityTooLarge;
      return false;
    }
    return true;
  }

  bool _validateRate(
    double? rate,
    Map<MaterialFormField, MaterialFieldError> errors,
  ) {
    if (rate == null) return false;
    final inRange =
        !rate.isNaN && !rate.isInfinite && rate >= _minRate && rate <= _maxRate;
    if (!inRange) {
      errors[MaterialFormField.rate] = MaterialFieldError.rateOutOfRange;
    }
    return inRange;
  }
}
