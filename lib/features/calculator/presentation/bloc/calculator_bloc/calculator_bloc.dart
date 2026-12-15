import 'dart:async';

import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/usecases/add_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/find_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/update_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_material_counts_usecase.dart';
import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

part 'calculator_dependent_key.dart';
part 'calculator_display_label.dart';
part 'calculator_event.dart';
part 'calculator_group_id.dart';
part 'dependent_key_id.dart';
part 'calculator_size_table.dart';
part 'calculator_state.dart';
part 'calculator_strip_note.dart';
part 'calculator_suggestion.dart';
part 'calculator_toast.dart';

/// Presses the keyboard's keys on the engine's tape and keeps the tape as
/// its state (UX Design Doc Sections 1.1, 1.3 and 4; CA-1087, S1a).
///
/// The bloc holds no arithmetic and no rule of its own: each event is one
/// call on [Tape], whose outcome is folded into the state — a changed tape
/// with its notice, or the same tape with the refusal. What it does know
/// is which key is which: the Unit group's keys press their unit, a trig
/// key and the D:M:S key press theirs, Pitch, Slope and Sides take a plain
/// number ([PlainNumberKeys]), and a unit under a length-only key (Section
/// 3, "Takes: A length"), under Pitch (which takes a bare number, a length
/// or a D:M:S entry and never an area or a weight: Section 5, "keeps", "at
/// any time under Pitch") or under Slope goes to the tape with that said,
/// read off the chip being typed wherever it is. Nothing here reads the
/// recents or the preferences repository; the System of units toggle sets
/// the tape's own preferences, so the tape and the keyboard agree on one
/// value.
///
/// The one store it reads is the sheet-size store, through
/// [WatchMaterialCountsUseCase] (S2a, CA-1090; requirement R9): whenever
/// the state's [CalculatorState.areaForCounts] or the unit system changes
/// the bloc watches the counts of that area, and every answer — the first,
/// and each change to the store after it — arrives as
/// [CalculatorMaterialCountsArrived] and is kept in the state for the
/// strip. The watch ends with the bloc. Which area is counted, and what
/// the strip makes of the counts, is the state's reading; the counting is
/// the engine's.
///
/// The strip is the state's reading of the same tape (CA-1088, S1b):
/// accepting a chip lands the answer the engine had already computed, so
/// nothing is recalculated on tap (Section 1.2). An answer lands through
/// [Tape.landAnswer], as does a sheet count the store answered for the area
/// on the display ([CalculatorState.materialCounts]; S2a, CA-1090), under
/// the trade's result key, Number of sheets; the running total through =, a conversion through
/// [Tape.acceptConversion], the unit key of its spelling (rule 4.3) with a
/// ft-in chip read as the strip wrote it (3ft 3-3/8in; decision tree row
/// 201), and an angle's other spelling through the D:M:S key (Section
/// 3.5). A chip the strip no longer offers — tapped again before the strip
/// redrew — changes nothing. = lands the leading suggestion when the strip
/// has one (term 2.15: "= still lands that suggestion"), else the tape's
/// own equals.
class CalculatorBloc extends Bloc<CalculatorEvent, CalculatorState> {
  final WatchMaterialCountsUseCase _materialCounts;
  final DeleteMaterialSizeUseCase _deleteMaterialSize;
  final AddMaterialSizeUseCase _addMaterialSize;
  final UpdateMaterialSizeUseCase _updateMaterialSize;
  final FindMaterialSizeUseCase _findMaterialSize;

  static final _logger = AppLogger().tag('CalculatorBloc');

  StreamSubscription<List<TradeCount>>? _countsSubscription;

  Area? _watchedArea;
  MeasurementSystem? _watchedSystem;

  /// Creates the bloc over the use cases that count the stored sheet sizes
  /// for an area, and add a size to the store, find, rewrite or remove one.
  CalculatorBloc({
    required this._materialCounts,
    required this._deleteMaterialSize,
    required this._addMaterialSize,
    required this._updateMaterialSize,
    required this._findMaterialSize,
  }) : super(CalculatorState.initial()) {
    on<CalculatorMaterialCountsArrived>(_onMaterialCountsArrived);
    on<CalculatorSizeRowDeleted>(_onSizeRowDeleted);
    on<CalculatorSizeSubmitted>(_onSizeSubmitted);
    on<CalculatorSizeRowEdited>(_onSizeRowEdited);
    on<CalculatorKeySelected>(_onKeySelected);
    on<CalculatorDigitPressed>(_onDigitPressed);
    on<CalculatorFractionPressed>(_onFractionPressed);
    on<CalculatorUnitSelected>(_onUnitSelected);
    on<CalculatorOperatorPressed>(_onOperatorPressed);
    on<CalculatorPercentPressed>(_onPercentPressed);
    on<CalculatorEqualsPressed>(_onEqualsPressed);
    on<CalculatorSuggestionAccepted>(_onSuggestionAccepted);
    on<CalculatorReadAsAccepted>(_onReadAsAccepted);
    on<CalculatorControlActioned>(_onControlActioned);
    on<CalculatorCloseRequested>(_onCloseRequested);
    on<CalculatorChipTapped>(_onChipTapped);
    on<CalculatorGroupSelected>(_onGroupSelected);
    on<CalculatorGroupsReordered>(_onGroupsReordered);
    on<CalculatorUnitSystemChanged>(_onUnitSystemChanged);
    on<CalculatorResetRequested>(_onResetRequested);
    on<CalculatorToastClosed>(_onToastClosed);
  }

  @override
  void onChange(Change<CalculatorState> change) {
    super.onChange(change);
    _followTheAreaOnScreen(change.nextState);
  }

  @override
  Future<void> close() async {
    await _countsSubscription?.cancel();
    return super.close();
  }

  void _followTheAreaOnScreen(CalculatorState next) {
    final area = next.areaForCounts;
    final system = next.tape.preferences.system;
    if (area == _watchedArea && system == _watchedSystem) return;
    unawaited(_countsSubscription?.cancel());
    _countsSubscription = null;
    _watchedArea = area;
    _watchedSystem = system;
    if (area == null) {
      if (next.materialCounts.isNotEmpty) {
        add(const CalculatorMaterialCountsArrived([]));
      }
      return;
    }
    _countsSubscription =
        _materialCounts(
          trade: Trade.drywall,
          area: area,
          system: system,
        ).listen(
          (counts) => add(CalculatorMaterialCountsArrived(counts)),
          // The strip keeps what it showed. Warning level: the error-level
          // log belongs to the store's own boundary, not to a bloc.
          onError: (Object error, StackTrace stackTrace) => _logger.warning(
            'The sheet counts watch failed',
            error,
            stackTrace,
          ),
        );
  }

  void _onMaterialCountsArrived(
    CalculatorMaterialCountsArrived event,
    Emitter<CalculatorState> emit,
  ) {
    if (event.counts.any((count) => count.area != _watchedArea)) return;
    emit(state.copyWith(materialCounts: event.counts));
  }

  Future<void> _onSizeRowDeleted(
    CalculatorSizeRowDeleted event,
    Emitter<CalculatorState> emit,
  ) async {
    final row = state.sizeTable?.rows
        .where((row) => row.id == event.rowId)
        .firstOrNull;
    if (row == null) return;
    final counts = state.materialCounts;
    final remaining = [...counts]..remove(row.count);
    // A swiped row must be gone by the next frame, so it leaves before the
    // store answers.
    emit(state.copyWith(materialCounts: remaining));
    try {
      final deleted = await _deleteMaterialSize(
        trade: row.count.trade,
        size: row.count.size,
        system: state.tape.preferences.system,
      );
      if (deleted.isLeft() && identical(state.materialCounts, remaining)) {
        emit(state.copyWith(materialCounts: counts));
      }
    } catch (error, stackTrace) {
      // A store that broke instead of answering deleted nothing, so the
      // row comes back as it does after a refusal.
      if (identical(state.materialCounts, remaining)) {
        emit(state.copyWith(materialCounts: counts));
      }
      addError(error, stackTrace);
    }
  }

  Future<void> _onSizeSubmitted(
    CalculatorSizeSubmitted event,
    Emitter<CalculatorState> emit,
  ) async {
    try {
      event.answer.complete(await _addSize(event.fields));
    } catch (error, stackTrace) {
      // A store that broke instead of answering still answers the editor,
      // or its Add key would stay held; the error is reported on the bloc.
      event.answer.complete(const CalculatorSizeNotAddedToast());
      addError(error, stackTrace);
    }
  }

  Future<void> _onSizeRowEdited(
    CalculatorSizeRowEdited event,
    Emitter<CalculatorState> emit,
  ) async {
    try {
      event.answer.complete(await _rewriteSize(event.row, event.fields));
    } catch (error, stackTrace) {
      event.answer.complete(const CalculatorSizeNotAddedToast());
      addError(error, stackTrace);
    }
  }

  Future<CalculatorToast?> _addSize(List<String> fields) async {
    // The editor refuses a field that spells no size before Add, so a size
    // the parser cannot read is answered as not added, never as added.
    final size = _sizeOf(fields);
    if (size == null) return const CalculatorSizeNotAddedToast();
    return _storeAnswer(
      await _addMaterialSize(
        trade: Trade.drywall,
        width: size.width,
        height: size.height,
      ),
    );
  }

  Future<CalculatorToast?> _rewriteSize(
    CalculatorSizeRow row,
    List<String> fields,
  ) async {
    // A size left as it opened is written only when its row was deleted
    // while the editor was open, and is then added back (decision tree row
    // 409); a default another phone edited meanwhile leaves the table under
    // a new name but is still stored, and its edit stands.
    if (row.isStartedBy(fields)) {
      final stored = await _findMaterialSize(
        trade: row.count.trade,
        size: row.count.size,
      );
      if (stored != null) return null;
    }
    final size = _rewrittenSizeOf(row, fields);
    if (size == null) return const CalculatorSizeNotAddedToast();
    return _storeAnswer(
      await _updateMaterialSize(
        trade: row.count.trade,
        size: row.count.size,
        width: size.width,
        height: size.height,
        system: state.tape.preferences.system,
      ),
    );
  }

  PieceSize? _rewrittenSizeOf(CalculatorSizeRow row, List<String> fields) {
    // A face is the stored side rounded for the table, so a field still
    // holding the face it opened on keeps the stored side; only a retyped
    // field is read, and a size left as it opened is not written at all.
    if (fields case [final lengthText, final widthText]) {
      final [openedLength, openedWidth] = row.editorFields;
      final width = lengthText == openedLength
          ? row.count.size.width
          : state.sizeEntryLength(lengthText);
      final height = widthText == openedWidth
          ? row.count.size.height
          : state.sizeEntryLength(widthText);
      if (width != null && height != null) {
        return PieceSize(width: width, height: height);
      }
    }
    return null;
  }

  PieceSize? _sizeOf(List<String> fields) {
    if (fields case [final lengthText, final widthText]) {
      final width = state.sizeEntryLength(lengthText);
      final height = state.sizeEntryLength(widthText);
      if (width != null && height != null) {
        return PieceSize(width: width, height: height);
      }
    }
    return null;
  }

  static CalculatorToast? _storeAnswer(Either<Failure, StoredSize> stored) =>
      stored.fold(
        // Nobody signed in is the app's to answer, with the sign-in screen;
        // any other refusal keeps the editor open with its words.
        (failure) => switch (failure) {
          CalculatorFailure(errorType: CalculatorErrorType.notSignedIn) => null,
          _ => const CalculatorSizeNotAddedToast(),
        },
        (_) => null,
      );

  static const Map<String, Unit> _unitKeys = {
    'bf': Unit.boardFoot,
    'm': Unit.metre,
    'cm': Unit.centimetre,
    'mm': Unit.millimetre,
    'lbs': Unit.pound,
    'kg': Unit.kilogram,
    'ton': Unit.ton,
    'mton': Unit.metricTon,
  };

  static const Map<String, TrigFunction> _trigKeys = {
    'SIN': TrigFunction.sine,
    'COS': TrigFunction.cosine,
    'TAN': TrigFunction.tangent,
    'ASIN': TrigFunction.arcsine,
    'ACOS': TrigFunction.arccosine,
    'ATAN': TrigFunction.arctangent,
  };

  static const String _dmsKey = 'DMS';

  void _onKeySelected(
    CalculatorKeySelected event,
    Emitter<CalculatorState> emit,
  ) {
    final id = event.id;
    if (_unitKeys[id] case final unit?) {
      return _press(emit, (tape) => _pressUnit(tape, unit), unit: unit);
    }
    _press(emit, (tape) {
      if (_trigKeys[id] case final function?) {
        return tape.pressTrigKey(function);
      }
      if (id == _dmsKey) return tape.pressDmsKey();
      return tape.pressFunctionKey(
        id,
        keyWantsUnit: !PlainNumberKeys.all.contains(id),
        readsDegrees: id == PlainNumberKeys.pitch,
      );
    });
  }

  void _onDigitPressed(
    CalculatorDigitPressed event,
    Emitter<CalculatorState> emit,
  ) => _press(emit, (tape) => tape.typeDigit(event.digit));

  void _onFractionPressed(
    CalculatorFractionPressed event,
    Emitter<CalculatorState> emit,
  ) => _press(emit, (tape) => tape.typeFraction());

  void _onUnitSelected(
    CalculatorUnitSelected event,
    Emitter<CalculatorState> emit,
  ) => _press(emit, (tape) => _pressUnit(tape, event.unit), unit: event.unit);

  TapeOutcome _pressUnit(Tape tape, Unit unit) => tape.pressUnit(
    unit,
    holdsLengthOnly: _holdsLengthOnly(tape),
    takesAGrade: _takesAGrade(tape),
    takesACount: _takesACount(tape),
  );

  bool _holdsLengthOnly(Tape tape) {
    final key = tape.beingTyped?.key;
    return LengthOnlyKeys.all.contains(key) || key == PlainNumberKeys.pitch;
  }

  bool _takesAGrade(Tape tape) => tape.beingTyped?.key == PlainNumberKeys.slope;

  bool _takesACount(Tape tape) => tape.beingTyped?.key == PlainNumberKeys.sides;

  void _onReadAsAccepted(
    CalculatorReadAsAccepted event,
    Emitter<CalculatorState> emit,
  ) => _press(emit, (tape) => tape.reInput());

  void _onChipTapped(
    CalculatorChipTapped event,
    Emitter<CalculatorState> emit,
  ) => _press(emit, (tape) => tape.tapChip(event.index));

  void _onCloseRequested(
    CalculatorCloseRequested event,
    Emitter<CalculatorState> emit,
  ) {
    emit(
      state.copyWith(
        notice: () => null,
        refusal: () => null,
        removedResults: const [],
        refusedUnit: () => null,
        closesCalculator: true,
      ),
    );
  }

  void _onOperatorPressed(
    CalculatorOperatorPressed event,
    Emitter<CalculatorState> emit,
  ) => _press(emit, (tape) => tape.pressOperator(event.operator));

  void _onPercentPressed(
    CalculatorPercentPressed event,
    Emitter<CalculatorState> emit,
  ) => _press(emit, (tape) => tape.pressPercent());

  void _onEqualsPressed(
    CalculatorEqualsPressed event,
    Emitter<CalculatorState> emit,
  ) {
    if (state.equalsLands case final leading?) {
      return _accept(emit, leading);
    }
    _press(emit, (tape) => tape.pressEquals());
  }

  void _onSuggestionAccepted(
    CalculatorSuggestionAccepted event,
    Emitter<CalculatorState> emit,
  ) => _accept(emit, event.suggestion);

  void _accept(Emitter<CalculatorState> emit, CalculatorSuggestion suggestion) {
    if (!state.suggestions.contains(suggestion) &&
        !state.conversions.contains(suggestion)) {
      return _press(emit, TapeChanged.new);
    }
    switch ((suggestion.kind, suggestion.key, suggestion.count)) {
      case (CalculatorSuggestionKind.answer, final key?, _):
        _press(emit, (tape) => tape.landAnswer(key, suggestion.value));
      case (CalculatorSuggestionKind.runningTotal, _, _):
        _press(emit, (tape) => tape.pressEquals());
      case (CalculatorSuggestionKind.conversion, _, _):
        _press(emit, (tape) => _converted(tape, suggestion.value));
      // the count lands under the trade's result key (Number of sheets), not
      // under the offer's name (Drywall)
      case (CalculatorSuggestionKind.materialCount, _, final count?):
        _press(
          emit,
          (tape) => tape.landAnswer(count.trade.resultKey, count.value),
        );
      case (CalculatorSuggestionKind.answer, null, _) ||
          (CalculatorSuggestionKind.materialCount, _, null):
        _press(emit, TapeChanged.new);
    }
  }

  TapeOutcome _converted(Tape tape, Quantity spelling) => switch (spelling) {
    Angle() => tape.pressDmsKey(),
    Length() || Area() || Volume() || Weight() => tape.acceptConversion(
      spelling,
      holdsLengthOnly: _holdsLengthOnly(tape),
      takesAGrade: _takesAGrade(tape),
    ),
    Scalar() => TapeChanged(tape),
  };

  void _onControlActioned(
    CalculatorControlActioned event,
    Emitter<CalculatorState> emit,
  ) {
    switch (event.action) {
      case ControlAction.delete:
        _press(emit, (tape) => tape.backspace());
      case ControlAction.clearAll:
        emit(_cleared());
      case ControlAction.paren:
        _press(emit, (tape) => tape.pressBracket());
      // TODO: [CA-1195] Delete this arm when coreui removes moreOptions.
      // ignore: deprecated_member_use
      case ControlAction.moreOptions:
        break;
    }
  }

  void _onGroupSelected(
    CalculatorGroupSelected event,
    Emitter<CalculatorState> emit,
  ) => emit(state.copyWith(currentGroupIndex: event.groupIndex));

  void _onGroupsReordered(
    CalculatorGroupsReordered event,
    Emitter<CalculatorState> emit,
  ) {
    final order = [...state.groupOrder];
    final CalculatorGroupsReordered(:oldIndex, :newIndex) = event;
    bool inRange(int index) => index >= 0 && index < order.length;
    if (!inRange(oldIndex) || !inRange(newIndex) || oldIndex == newIndex) {
      return;
    }
    final shown = order[state.currentGroupIndex];
    order.insert(newIndex, order.removeAt(oldIndex));
    emit(
      state.copyWith(
        groupOrder: List.unmodifiable(order),
        currentGroupIndex: order.indexOf(shown),
      ),
    );
  }

  void _onUnitSystemChanged(
    CalculatorUnitSystemChanged event,
    Emitter<CalculatorState> emit,
  ) {
    if (!state.tape.isEmpty) return;
    final system = switch (event.unitSystem) {
      UnitSystem.imperial => MeasurementSystem.imperial,
      UnitSystem.metric => MeasurementSystem.metric,
    };
    emit(
      state.copyWith(
        tape: state.tape.withPreferences(
          state.tape.preferences.copyWith(system: system),
        ),
      ),
    );
  }

  void _onResetRequested(
    CalculatorResetRequested event,
    Emitter<CalculatorState> emit,
  ) => emit(_cleared());

  void _press(
    Emitter<CalculatorState> emit,
    TapeOutcome Function(Tape tape) press, {
    Unit? unit,
  }) => _fold(emit, press(state.tape), unit: unit);

  void _fold(Emitter<CalculatorState> emit, TapeOutcome outcome, {Unit? unit}) {
    switch (outcome) {
      case TapeChanged(:final tape, :final notice, :final removed):
        _emitCountingToast(
          emit,
          state.copyWith(
            tape: tape,
            notice: () => notice,
            refusal: () => null,
            closesCalculator: false,
            removedResults: removed,
            refusedUnit: () => null,
            toastClosed: false,
            groupEditsNoticed: notice == TapeNotice.editingThisGroup
                ? state.groupEditsNoticed + 1
                : null,
          ),
        );
      case final TapeOutcome refusal:
        _emitCountingToast(
          emit,
          state.copyWith(
            notice: () => null,
            refusal: () => refusal,
            closesCalculator: false,
            removedResults: const [],
            refusedUnit: () => unit,
            toastClosed: false,
          ),
        );
    }
  }

  void _emitCountingToast(
    Emitter<CalculatorState> emit,
    CalculatorState next,
  ) => emit(
    // the same guard raised twice over is a new state twice over, so the
    // page announces it again (rule 4.12)
    next.toast == null
        ? next
        : next.copyWith(toastsRaised: next.toastsRaised + 1),
  );

  void _onToastClosed(
    CalculatorToastClosed event,
    Emitter<CalculatorState> emit,
  ) => emit(state.copyWith(toastClosed: true));

  CalculatorState _cleared() => CalculatorState(
    tape: Tape(preferences: state.tape.preferences),
    currentGroupIndex: state.currentGroupIndex,
    groupOrder: state.groupOrder,
    toastsRaised: state.toastsRaised,
    groupEditsNoticed: state.groupEditsNoticed,
  );
}
