import 'dart:async';

import 'package:construculator/features/calculator/domain/repositories/calculator_preferences_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

part 'calculator_dependent_key.dart';
part 'calculator_display_label.dart';
part 'calculator_event.dart';
part 'calculator_group_id.dart';
part 'dependent_key_id.dart';
part 'calculator_state.dart';
part 'calculator_strip_note.dart';
part 'calculator_suggestion.dart';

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
/// read off the chip being typed wherever it is. Nothing here reads a
/// store or the recents.
///
/// The strip is the state's reading of the same tape (CA-1088, S1b):
/// accepting a chip lands the answer the engine had already computed, so
/// nothing is recalculated on tap (Section 1.2). An answer lands through
/// [Tape.landAnswer], the running total through =, a conversion through
/// [Tape.acceptConversion], the unit key of its spelling (rule 4.3) with a
/// ft-in chip read as the strip wrote it (3ft 3-3/8in; decision tree row
/// 201), and an angle's other spelling through the D:M:S key (Section
/// 3.5). A chip the strip no longer offers — tapped again before the strip
/// redrew — changes nothing. = lands the leading suggestion when the strip
/// has one (term 2.15: "= still lands that suggestion"), else the tape's
/// own equals.
///
/// The settings (W1, CA-1103) are the signed-in user's, watched from the
/// [CalculatorPreferencesRepository]: the tape renders under whatever
/// arrives (rule 4.14, "a setting re-renders a value; it never changes
/// what was typed"), the System of units pill re-renders at once and then
/// saves, so the tape and the keyboard agree on one value, and a save that
/// fails says so without taking the choice back. The four setting sheets
/// save the same way (2/4).
class CalculatorBloc extends Bloc<CalculatorEvent, CalculatorState> {
  final CalculatorPreferencesRepository _preferencesRepository;

  late final StreamSubscription<CalculatorPreferences> _preferencesSubscription;

  // The settings saved from here whose echo has not arrived yet. The
  // repository re-emits every save a moment after it lands, and the echo
  // of an older save arriving after a newer choice was applied would take
  // that choice back; the screen already shows every save, so each echo is
  // consumed once and not applied. A save equal to the stream's last
  // emission — what last arrived, or the last echo still expected — is
  // never echoed (the stream is distinct), so none is expected for it. A
  // change from another device that happens to equal a pending echo is
  // taken for it, and arrives with the next profile read. Two saves in
  // flight at once race to the profile, the last to land winning, which a
  // user tapping twice within one round trip sees as the second tap.
  final List<CalculatorPreferences> _echoesExpected = [];

  CalculatorPreferences _lastArrived = CalculatorPreferences.defaults;

  CalculatorPreferences get _lastEmitted =>
      _echoesExpected.isNotEmpty ? _echoesExpected.last : _lastArrived;

  CalculatorBloc({
    required CalculatorPreferencesRepository preferencesRepository,
  }) : _preferencesRepository = preferencesRepository,
       super(CalculatorState.initial()) {
    on<CalculatorPreferencesArrived>(_onPreferencesArrived);
    on<CalculatorUnitSystemToggled>(_onUnitSystemToggled);
    on<CalculatorKeySelected>(_onKeySelected);
    on<CalculatorDigitPressed>(_onDigitPressed);
    on<CalculatorFractionPressed>(_onFractionPressed);
    on<CalculatorUnitSelected>(_onUnitSelected);
    on<CalculatorOperatorPressed>(_onOperatorPressed);
    on<CalculatorEqualsPressed>(_onEqualsPressed);
    on<CalculatorSuggestionAccepted>(_onSuggestionAccepted);
    on<CalculatorReadAsAccepted>(_onReadAsAccepted);
    on<CalculatorControlActioned>(_onControlActioned);
    on<CalculatorCloseRequested>(_onCloseRequested);
    on<CalculatorGroupSelected>(_onGroupSelected);
    on<CalculatorGroupsReordered>(_onGroupsReordered);
    on<CalculatorUnitSystemChanged>(_onUnitSystemChanged);
    on<CalculatorResetRequested>(_onResetRequested);
    _preferencesSubscription = preferencesRepository.watchPreferences().listen(
      (preferences) => add(CalculatorPreferencesArrived(preferences)),
    );
  }

  @override
  Future<void> close() async {
    await _preferencesSubscription.cancel();
    return super.close();
  }

  void _onPreferencesArrived(
    CalculatorPreferencesArrived event,
    Emitter<CalculatorState> emit,
  ) {
    _lastArrived = event.preferences;
    if (_echoesExpected.remove(event.preferences)) return;
    // Settings arriving are not a key: what the last key said stays.
    emit(state.copyWith(tape: state.tape.withPreferences(event.preferences)));
  }

  Future<void> _onUnitSystemToggled(
    CalculatorUnitSystemToggled event,
    Emitter<CalculatorState> emit,
  ) => _applySystem(emit, switch (state.tape.preferences.system) {
    MeasurementSystem.imperial => MeasurementSystem.metric,
    MeasurementSystem.metric => MeasurementSystem.imperial,
  });

  Future<void> _saved(
    Emitter<CalculatorState> emit,
    CalculatorPreferences preferences,
  ) async {
    final result = await _preferencesRepository.savePreferences(preferences);
    emit(
      result.fold(
        (failure) => state.copyWith(settingSaveFailure: () => failure),
        (saved) {
          if (saved != _lastEmitted) _echoesExpected.add(saved);
          return state;
        },
      ),
    );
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

  void _onKeySelected(
    CalculatorKeySelected event,
    Emitter<CalculatorState> emit,
  ) => _press(emit, (tape) {
    final id = event.id;
    if (_unitKeys[id] case final unit?) return _pressUnit(tape, unit);
    if (_trigKeys[id] case final function?) return tape.pressTrigKey(function);
    if (id == _dmsKey) return tape.pressDmsKey();
    return tape.pressFunctionKey(
      id,
      keyWantsUnit: !PlainNumberKeys.all.contains(id),
      readsDegrees: id == PlainNumberKeys.pitch,
    );
  });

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
  ) => _press(emit, (tape) => _pressUnit(tape, event.unit));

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

  void _onCloseRequested(
    CalculatorCloseRequested event,
    Emitter<CalculatorState> emit,
  ) {
    emit(
      state.copyWith(
        notice: () => null,
        refusal: () => null,
        closesCalculator: true,
      ),
    );
  }

  void _onOperatorPressed(
    CalculatorOperatorPressed event,
    Emitter<CalculatorState> emit,
  ) => _press(emit, (tape) => tape.pressOperator(event.operator));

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
    switch ((suggestion.kind, suggestion.key)) {
      case (CalculatorSuggestionKind.answer, final key?):
        _press(emit, (tape) => tape.landAnswer(key, suggestion.value));
      case (CalculatorSuggestionKind.runningTotal, _):
        _press(emit, (tape) => tape.pressEquals());
      case (CalculatorSuggestionKind.conversion, _):
        _press(emit, (tape) => _converted(tape, suggestion.value));
      case (CalculatorSuggestionKind.answer, null):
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
  ) => emit(state.silenced.copyWith(currentGroupIndex: event.groupIndex));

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

  Future<void> _onUnitSystemChanged(
    CalculatorUnitSystemChanged event,
    Emitter<CalculatorState> emit,
  ) async {
    if (!state.tape.isEmpty) return;
    await _applySystem(emit, switch (event.unitSystem) {
      UnitSystem.imperial => MeasurementSystem.imperial,
      UnitSystem.metric => MeasurementSystem.metric,
    });
  }

  Future<void> _applySystem(
    Emitter<CalculatorState> emit,
    MeasurementSystem system,
  ) async {
    final preferences = state.tape.preferences.copyWith(system: system);
    emit(
      state.silenced.copyWith(tape: state.tape.withPreferences(preferences)),
    );
    await _saved(emit, preferences);
  }

  void _onResetRequested(
    CalculatorResetRequested event,
    Emitter<CalculatorState> emit,
  ) => emit(_cleared());

  void _press(
    Emitter<CalculatorState> emit,
    TapeOutcome Function(Tape tape) press,
  ) => _fold(emit, press(state.tape));

  void _fold(Emitter<CalculatorState> emit, TapeOutcome outcome) {
    switch (outcome) {
      case TapeChanged(:final tape, :final notice):
        emit(
          state.silenced.copyWith(
            tape: tape,
            notice: () => notice,
            closesCalculator: false,
          ),
        );
      case final TapeOutcome refusal:
        emit(
          state.silenced.copyWith(
            refusal: () => refusal,
            closesCalculator: false,
          ),
        );
    }
  }

  CalculatorState _cleared() => CalculatorState(
    tape: Tape(preferences: state.tape.preferences),
    currentGroupIndex: state.currentGroupIndex,
    groupOrder: state.groupOrder,
  );
}
