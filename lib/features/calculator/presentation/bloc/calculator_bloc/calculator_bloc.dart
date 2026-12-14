import 'dart:async';

import 'package:construculator/features/calculator/domain/entities/history_entry.dart';
import 'package:construculator/features/calculator/domain/usecases/add_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/bank_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_history_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_material_counts_usecase.dart';
import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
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
part 'calculator_history_card.dart';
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
///
/// A finished tape is banked to history without being asked (U1, CA-1097;
/// rule 4.9, term 2.19): when a key opens a fresh chip straight after an
/// answer or an error — a digit, a function key, a trig key that cannot use
/// the answer, the bracket key, or an operator, which carries the answer
/// forward as the Calc chip of the new tape — when C clears a tape that
/// holds a result, and when the calculator is left with more on the tape
/// than a value still being typed. A dimension key after an answer banks
/// too, whatever the tape holds (decision tree row 32: "Rise 6 in Run 12 in
/// = then Width: Pitch tape goes to history"). A Materials key goes on with
/// the tape and banks nothing: it asks for a calculation on what the tape
/// holds (term 2.7; rows 457 and 460). The key does its job at
/// once; the "Saved to history" card shows when the store has taken the
/// tape ([CalculatorSessionBanked]), and Undo takes the session out of
/// history again behind the tape it brings back (walkthrough 13.2). Leaving
/// banks once, however often the bloc is closed.
///
/// The history stage reads the same store back (U2, CA-1098; Section 1.6,
/// rule 4.13): from the first state on, the bloc watches the past sessions
/// through [WatchHistoryUseCase] under the tape's preferences — again
/// under the new ones whenever they change, since a stored tape is
/// rendered by the settings in force (rule 4.14) — and every answer
/// arrives as [CalculatorHistoryArrived]. How far the display is pulled
/// down is the display's own gesture; the bloc keeps the stage it settled
/// on ([CalculatorHistoryStageChanged]). C, Undo and a reset put the
/// display back to its normal, closed stage before they do their usual
/// job, at any stage (decision tree row 607;
/// [CalculatorState.withHistoryClosed]).
class CalculatorBloc extends Bloc<CalculatorEvent, CalculatorState> {
  final WatchMaterialCountsUseCase _materialCounts;
  final DeleteMaterialSizeUseCase _deleteMaterialSize;
  final AddMaterialSizeUseCase _addMaterialSize;
  final BankCalculationSessionUseCase _bankSession;
  final DeleteCalculationSessionUseCase _deleteSession;
  final WatchHistoryUseCase _watchHistory;

  static final _logger = AppLogger().tag('CalculatorBloc');

  StreamSubscription<List<TradeCount>>? _countsSubscription;
  StreamSubscription<List<HistoryEntry>>? _historySubscription;

  Area? _watchedArea;
  MeasurementSystem? _watchedSystem;
  CalculatorPreferences? _historyPreferences;

  /// Creates the bloc over the use cases that count the stored sheet sizes
  /// for an area, add a size to the store or remove one, and bank a tape
  /// to history or take it out again, and read the history back for the
  /// history stage.
  CalculatorBloc({
    required this._materialCounts,
    required this._deleteMaterialSize,
    required this._addMaterialSize,
    required this._bankSession,
    required this._deleteSession,
    required this._watchHistory,
  }) : super(CalculatorState.initial()) {
    on<CalculatorMaterialCountsArrived>(_onMaterialCountsArrived);
    on<CalculatorHistoryArrived>(_onHistoryArrived);
    on<CalculatorSizeRowDeleted>(_onSizeRowDeleted);
    on<CalculatorSizeEditorClosed>(_onSizeEditorClosed);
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
    on<CalculatorHistoryStageChanged>(_onHistoryStageChanged);
    on<CalculatorKeypadFoldChanged>(_onKeypadFoldChanged);
    on<CalculatorSessionBanked>(_onSessionBanked);
    on<CalculatorUndoPressed>(_onUndoPressed);
    on<CalculatorHistoryViewPressed>(_onHistoryViewPressed);
    on<CalculatorUnitSystemChanged>(_onUnitSystemChanged);
    on<CalculatorResetRequested>(_onResetRequested);
    on<CalculatorToastClosed>(_onToastClosed);
    _followThePreferences(state);
  }

  @override
  void onChange(Change<CalculatorState> change) {
    super.onChange(change);
    _followTheAreaOnScreen(change.nextState);
    _followThePreferences(change.nextState);
  }

  @override
  Future<void> close() async {
    if (!isClosed && state.holdsWorkToBank) await _bankSession(state.tape);
    await _countsSubscription?.cancel();
    await _historySubscription?.cancel();
    return super.close();
  }

  void _followThePreferences(CalculatorState next) {
    // A stored tape is rendered by the settings in force (rule 4.14), so
    // the history is read again under every change of the preferences.
    final preferences = next.tape.preferences;
    if (preferences == _historyPreferences) return;
    unawaited(_historySubscription?.cancel());
    _historyPreferences = preferences;
    _historySubscription = _watchHistory(preferences: preferences).listen(
      (history) => add(CalculatorHistoryArrived(history)),
      // The stage keeps the cards it showed. Warning level: the error-level
      // log belongs to the store's own boundary, not to a bloc.
      onError: (Object error, StackTrace stackTrace) =>
          _logger.warning('The history watch failed', error, stackTrace),
    );
  }

  void _onHistoryArrived(
    CalculatorHistoryArrived event,
    Emitter<CalculatorState> emit,
  ) => emit(state.copyWith(history: event.history));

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
    final deleted = await _deleteMaterialSize(
      trade: row.count.trade,
      size: row.count.size,
      system: state.tape.preferences.system,
    );
    if (deleted.isLeft() && identical(state.materialCounts, remaining)) {
      emit(state.copyWith(materialCounts: counts));
    }
  }

  Future<void> _onSizeEditorClosed(
    CalculatorSizeEditorClosed event,
    Emitter<CalculatorState> emit,
  ) async {
    if (event.fields case [final lengthText, final widthText]) {
      final width = state.sizeEntryLength(lengthText);
      final height = state.sizeEntryLength(widthText);
      if (width == null || height == null) return;
      final added = await _addMaterialSize(
        trade: Trade.drywall,
        width: width,
        height: height,
      );
      added.fold((failure) {
        // Nobody signed in is the app's to answer, with the sign-in
        // screen; any other refusal the user is told about here.
        // TODO: [CA-1538] Keep the editor open with both values instead,
        // once CoreUI lets the app answer Add before the sheet closes.
        // https://ripplearc.youtrack.cloud/issue/CA-1538
        if (failure case CalculatorFailure(
          errorType: CalculatorErrorType.notSignedIn,
        )) {
          return;
        }
        _emitCountingToast(
          emit,
          state.copyWith(sizeNotAdded: true, toastClosed: false),
        );
      }, (_) {});
    }
  }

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

  static const Set<String> _materialsKeys = {
    'Msnry',
    'Drywal',
    'Footng',
    'Fence',
    'Qty@OC',
    'Cost',
    'Weight',
  };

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
    }, goesOnWithTheTape: _materialsKeys.contains(id));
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
      return _accept(emit, leading, keepsTheCard: false);
    }
    _press(emit, (tape) => tape.pressEquals());
  }

  void _onSuggestionAccepted(
    CalculatorSuggestionAccepted event,
    Emitter<CalculatorState> emit,
  ) => _accept(emit, event.suggestion, keepsTheCard: true);

  void _accept(
    Emitter<CalculatorState> emit,
    CalculatorSuggestion suggestion, {
    required bool keepsTheCard,
  }) {
    // a strip chip leaves the "Saved to history" card up and = closes it,
    // as every keypad key does (rows 56 and 609)
    void land(TapeOutcome Function(Tape tape) press) =>
        _press(emit, press, keepsTheCard: keepsTheCard);
    if (!state.suggestions.contains(suggestion) &&
        !state.conversions.contains(suggestion)) {
      return land(TapeChanged.new);
    }
    switch ((suggestion.kind, suggestion.key, suggestion.count)) {
      case (CalculatorSuggestionKind.answer, final key?, _):
        land((tape) => tape.landAnswer(key, suggestion.value));
      case (CalculatorSuggestionKind.runningTotal, _, _):
        land((tape) => tape.pressEquals());
      case (CalculatorSuggestionKind.conversion, _, _):
        land((tape) => _converted(tape, suggestion.value));
      // the count lands under the trade's result key (Number of sheets), not
      // under the offer's name (Drywall)
      case (CalculatorSuggestionKind.materialCount, _, final count?):
        land((tape) => tape.landAnswer(count.trade.resultKey, count.value));
      case (CalculatorSuggestionKind.answer, null, _) ||
          (CalculatorSuggestionKind.materialCount, _, null):
        land(TapeChanged.new);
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
        final cleared = state.tape;
        emit(_cleared());
        if (cleared.chips.any((chip) => chip is ResultChip)) {
          unawaited(_bank(cleared));
        }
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

  void _onHistoryStageChanged(
    CalculatorHistoryStageChanged event,
    Emitter<CalculatorState> emit,
  ) => emit(state.copyWith(historyStage: event.stage));

  void _onKeypadFoldChanged(
    CalculatorKeypadFoldChanged event,
    Emitter<CalculatorState> emit,
  ) => emit(state.copyWith(isKeypadFolded: event.isFolded));

  void _onSessionBanked(
    CalculatorSessionBanked event,
    Emitter<CalculatorState> emit,
  ) {
    final banked = state.copyWith(
      bankedTape: () => event.tape,
      bankedSessionId: () => event.sessionId,
      bankedCarriedForward: event.carriedForward,
      toastClosed: false,
    );
    // a bank behind a stronger message leaves that message on screen, and
    // counting it would have the page say that message again (rule 4.12)
    emit(
      banked.toast is CalculatorSavedToHistoryToast
          ? banked.copyWith(toastsRaised: banked.toastsRaised + 1)
          : banked,
    );
  }

  Future<void> _onUndoPressed(
    CalculatorUndoPressed event,
    Emitter<CalculatorState> emit,
  ) async {
    final banked = state.bankedTape;
    if (banked == null) return;
    final sessionId = state.bankedSessionId;
    // the tape comes back under the settings in force, a units change made
    // while the card was up included (rule 4.14; row 609)
    emit(
      state.withHistoryClosed().copyWith(
        tape: banked.withPreferences(state.tape.preferences),
        bankedTape: () => null,
        bankedCarriedForward: false,
        bankedSessionId: () => null,
      ),
    );
    if (sessionId != null) await _deleteSession(sessionId);
  }

  void _onHistoryViewPressed(
    CalculatorHistoryViewPressed event,
    Emitter<CalculatorState> emit,
  ) {
    // TODO: [CA-1594] Open history full screen once CoreDisplayArea takes
    // its stage from the bloc: today it keeps the stage to itself, so a
    // stage set here would hide the keypad under a display that stays
    // collapsed. https://ripplearc.youtrack.cloud/issue/CA-1594
    emit(
      state.copyWith(
        bankedTape: () => null,
        bankedCarriedForward: false,
        bankedSessionId: () => null,
      ),
    );
  }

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
    bool goesOnWithTheTape = false,
    bool keepsTheCard = false,
  }) => _fold(
    emit,
    press(state.tape),
    unit: unit,
    goesOnWithTheTape: goesOnWithTheTape,
    keepsTheCard: keepsTheCard,
  );

  void _fold(
    Emitter<CalculatorState> emit,
    TapeOutcome outcome, {
    Unit? unit,
    bool goesOnWithTheTape = false,
    bool keepsTheCard = false,
  }) {
    final base = keepsTheCard
        ? state
        : state.copyWith(
            bankedTape: () => null,
            bankedCarriedForward: false,
            bankedSessionId: () => null,
          );
    switch (outcome) {
      case TapeChanged(:final tape, :final notice, :final removed):
        final session = goesOnWithTheTape
            ? null
            : _newSessionOpenedBy(state.tape, tape);
        _emitKeepingTheCard(
          emit,
          base.copyWith(
            tape: session?.fresh ?? tape,
            notice: () => notice,
            refusal: () => null,
            closesCalculator: false,
            removedResults: removed,
            refusedUnit: () => null,
            toastClosed: false,
            sizeNotAdded: false,
            groupEditsNoticed: notice == TapeNotice.editingThisGroup
                ? state.groupEditsNoticed + 1
                : null,
          ),
        );
        if (session != null) {
          unawaited(
            _bank(session.finished, carriedForward: session.carriedForward),
          );
        }
      case final TapeOutcome refusal:
        _emitKeepingTheCard(
          emit,
          base.copyWith(
            notice: () => null,
            refusal: () => refusal,
            closesCalculator: false,
            removedResults: const [],
            refusedUnit: () => unit,
            toastClosed: false,
            sizeNotAdded: false,
          ),
        );
    }
  }

  // A fresh chip opened straight after an answer or an error starts a new
  // session (rules 4.9 and 4.12): what stood before the chip goes to
  // history and the chip opens a clean tape, behind the answer as a Calc
  // chip when an operator carried it forward. A dimension key after an
  // answer starts one only when the tape holds no named value to build on.
  // `null` for any other key.
  ({Tape finished, Tape fresh, bool carriedForward})? _newSessionOpenedBy(
    Tape before,
    Tape after,
  ) {
    if (after.chips.length != before.chips.length + 1) return null;
    final opened = after.chips.last;
    final finished = after.chips.sublist(0, before.chips.length);
    final opensAfresh = switch ((before.chips.lastOrNull, opened)) {
      (ResultChip() || ErrorChip(), ValueChip() || BracketChip(isOpen: true)) =>
        true,
      _ => false,
    };
    if (!opensAfresh) return null;
    final carried = switch ((finished.last, opened)) {
      (ResultChip(:final value), ValueChip(operator: _?)) => ResultChip(
        key: Tape.calcKey,
        value: value,
      ),
      _ => null,
    };
    return (
      finished: Tape(chips: finished, preferences: after.preferences),
      fresh: Tape(chips: [?carried, opened], preferences: after.preferences),
      carriedForward: carried != null,
    );
  }

  // The card says "Saved to history", so it shows only once the store has
  // taken the tape; a tape the store refused shows none.
  Future<void> _bank(Tape tape, {bool carriedForward = false}) async {
    final banked = await _bankSession(tape);
    if (isClosed) return;
    banked.fold(
      (_) {},
      (session) => add(
        CalculatorSessionBanked(
          tape,
          sessionId: session.id,
          carriedForward: carriedForward,
        ),
      ),
    );
  }

  void _emitKeepingTheCard(
    Emitter<CalculatorState> emit,
    CalculatorState next,
  ) {
    // a card the strip left up stays as it was: closed if the user closed
    // it, and not announced again
    if (next.toast is CalculatorSavedToHistoryToast) {
      return emit(next.copyWith(toastClosed: state.toastClosed));
    }
    _emitCountingToast(emit, next);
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
    historyStage: state.historyStage,
    historyStageResets: state.historyStageResets,
    isKeypadFolded: state.isKeypadFolded,
    toastsRaised: state.toastsRaised,
    groupEditsNoticed: state.groupEditsNoticed,
    history: state.history,
  ).withHistoryClosed();
}
