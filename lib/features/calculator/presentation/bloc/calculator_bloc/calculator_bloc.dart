import 'dart:async';

import 'package:construculator/features/calculator/domain/entities/history_entry.dart';
import 'package:construculator/features/calculator/domain/repositories/calculator_preferences_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/group_order_repository.dart';
import 'package:construculator/features/calculator/domain/usecases/add_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/bank_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/update_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_history_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_trade_stores_usecase.dart';
import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/libraries/calculation/domain/repositories/unsaved_tape_repository.dart';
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
part 'calculator_setting.dart';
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
/// recents.
///
/// The stores it reads are the trade stores, through
/// [WatchTradeStoresUseCase] (S2a, CA-1090; G1, CA-1072; requirement R9):
/// while the state's [CalculatorState.areaForCounts] names an area the bloc
/// watches the stores under the unit system in force, and every answer —
/// the first, and each change to a store after it — arrives as
/// [CalculatorTradeStoresArrived] and is kept in the state for the ladder.
/// The watch ends when the area leaves the display, and with the bloc.
/// Apart from it, the bloc watches the stores under the unit system in
/// force from the start, so that a trade key knows at once whether its
/// store is empty and acts in the order the keys were pressed: a store that
/// has not answered yet, or cannot be read, is not called empty (Section
/// 1.4, "A store may be empty").
/// Which area is counted and what the strip offers for it is the engine's
/// [Arbiter], which the state asks.
///
/// The strip is the ladder's reading of the same tape (CA-1088, S1b; G1):
/// accepting a chip lands the answer the engine had already computed, so
/// nothing is recalculated on tap (Section 1.2). An answer lands through
/// [Tape.landAnswer], as does a sheet count of the area on the display
/// ([CalculatorState.materialCounts]; S2a, CA-1090), under
/// the trade's result key, Number of sheets; the running total through =, a conversion through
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
/// what was typed"; a System of units that arrives re-renders a mixed
/// result too, 12ft + 1m = reading 4.66m under Metric), the System of
/// units pill and a setting sheet's Update re-render at once and then save
/// (the pill and the toggle only on an empty tape, where the pill shows,
/// Section 1.1), so the tape, the keyboard and the
/// sheet agree on one value, and a save that fails says so without taking
/// the choice back. The toast after Update is raised from the save
/// ([CalculatorState.settingSaved]), not from a toast queue (S2b); Update
/// on the choice already in force closes the sheet with no save and no
/// toast, and the pill's save raises none. A sheet opening or closing is
/// not a key either: the Alert of the last key stays under the sheet and
/// is still there when it closes, as settings that arrive leave what the
/// last key said alone (decided 1 November 2026).
///
/// A save sends the change, never the whole row: the repository applies it
/// to the settings it holds once the signed-in profile has been read, so a
/// choice made before that profile arrives changes its own setting only
/// and the other four keep what the user saved. What the screen shows is
/// what last arrived with the saves still in flight applied on top — the
/// profile that lands after such a choice is shown with the choice still
/// on it, the echo of an older save cannot take a newer choice back, and a
/// change from another device during a save is shown with the in-flight
/// change on top until the save's own echo arrives, which is what the
/// profile then holds: the newest write wins, in the order the server took
/// them (decided 1 November 2026). A save stays in flight until its echo
/// arrives, and the echo of a newer save ends the older ones with it (the
/// repository lets only the newest echo due through); a save whose result
/// equals what the stream last sent is never echoed, since the distinct
/// stream never repeats itself and the repository holds back the older
/// echoes, so that save and every older one still in flight leave the list
/// as it returns. What the stream last sent is what it delivered, not what
/// the bloc has handled: the echo of an older save can be delivered while
/// a newer save is on its way and handled only after that save returned,
/// and a save compared with the arrival before it would end itself too
/// soon and let that echo take its choice back for a moment. The bloc
/// never guesses what the stream will send: two quick taps on the pill,
/// metric then imperial, leave nothing in flight, so a later change from
/// another device is shown as the profile holds it.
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
///
/// History can refuse either step (CA-1555; decision tree row 600). A tape
/// it did not take raises the red Alert "Not saved to history"
/// ([CalculatorSessionNotBanked]), with no Undo; when ✕ or leaving the page
/// banked it, the Alert waits in [UnsavedTapeRepository] and shows once,
/// the next time the calculator opens in this session, or at once when it
/// opened again before history answered. A tape Undo brought back while
/// history kept its session raises "Still in history"
/// ([CalculatorState.tapeLeftInHistory]). The next key closes either, and a
/// message closed before one of these two Alerts does not come back with it
/// ([CalculatorState.withoutMessage]).
class CalculatorBloc extends Bloc<CalculatorEvent, CalculatorState> {
  final CalculatorPreferencesRepository _preferencesRepository;

  final WatchTradeStoresUseCase _tradeStores;
  final DeleteMaterialSizeUseCase _deleteMaterialSize;
  final AddMaterialSizeUseCase _addMaterialSize;
  final UpdateMaterialSizeUseCase _updateMaterialSize;
  final BankCalculationSessionUseCase _bankSession;
  final DeleteCalculationSessionUseCase _deleteSession;
  final WatchHistoryUseCase _watchHistory;
  final UnsavedTapeRepository _unsavedTapes;

  late final StreamSubscription<CalculatorPreferences> _preferencesSubscription;
  late final StreamSubscription<void> _unsavedTapesSubscription;

  static final _logger = AppLogger().tag('CalculatorBloc');

  StreamSubscription<TradeStores>? _storesSubscription;
  StreamSubscription<List<HistoryEntry>>? _historySubscription;

  final GroupOrderRepository _groupOrder;
  late final StreamSubscription<List<String>> _groupOrderSubscription;
  List<String>? _lastStoredOrder;
  List<String>? _orderBeingSaved;
  final List<List<String>> _earlierSaves = [];
  MeasurementSystem? _watchedSystem;
  CalculatorPreferences? _historyPreferences;

  StreamSubscription<TradeStores>? _emptyStoresSubscription;

  MeasurementSystem? _emptyStoresSystem;

  Set<Trade>? _emptyStores;

  final List<_SaveInFlight> _savesInFlight = [];

  CalculatorPreferences _lastStreamed = CalculatorPreferences.defaults;

  bool _isLeaving = false;

  int _tapesLeft = 0;

  CalculatorState? _broughtBack;

  /// Creates the bloc over the settings repository it watches, the use
  /// cases that read the trade stores, add a size to a store, rewrite one or
  /// remove one, bank a tape to history or take it out again, read the
  /// history back for the history stage, keep a tape history refused after
  /// the calculator was left for the next open, and keep the order of the
  /// function-key groups on this phone (L3). The bloc starts from that order,
  /// on its first group unless a group was picked before it arrived, and
  /// writes every drag in View all back to it. While a drag's order is being
  /// saved, the echo of an earlier drag's save, and the order the phone held
  /// before the first drag when it arrives late, are passed over, so two drags
  /// in a row never show the first order again; any other order the store
  /// sends (a clear for a different user) is shown, so a save the store does
  /// not echo never leaves the keyboard deaf to it. A save the store refuses
  /// stops the wait. A watch the store cannot read keeps the order shown.
  CalculatorBloc({
    required CalculatorPreferencesRepository preferencesRepository,
    required this._tradeStores,
    required this._deleteMaterialSize,
    required this._addMaterialSize,
    required this._updateMaterialSize,
    required this._bankSession,
    required this._deleteSession,
    required this._watchHistory,
    required this._groupOrder,
    required this._unsavedTapes,
  }) : _preferencesRepository = preferencesRepository,
       super(CalculatorState.initial()) {
    on<CalculatorPreferencesArrived>(_onPreferencesArrived);
    on<CalculatorUnitSystemToggled>(_onUnitSystemToggled);
    on<CalculatorSettingSheetOpened>(_onSettingSheetOpened);
    on<CalculatorSettingSheetClosed>(_onSettingSheetClosed);
    on<CalculatorSettingUpdated>(_onSettingUpdated);
    on<CalculatorTradeStoresArrived>(_onTradeStoresArrived);
    on<CalculatorHistoryArrived>(_onHistoryArrived);
    on<CalculatorGroupOrderArrived>(_onGroupOrderArrived);
    on<CalculatorSizeRowDeleted>(_onSizeRowDeleted);
    on<CalculatorSizeSubmitted>(_onSizeSubmitted);
    on<CalculatorSizeEditorOpened>(_onSizeEditorOpened);
    on<CalculatorSizePillEdited>(_onSizePillEdited);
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
    on<CalculatorPageLeft>((_, _) => _isLeaving = true);
    on<CalculatorChipTapped>(_onChipTapped);
    on<CalculatorGroupSelected>(_onGroupSelected);
    on<CalculatorGroupsReordered>(_onGroupsReordered);
    on<CalculatorHistoryStageChanged>(_onHistoryStageChanged);
    on<CalculatorKeypadFoldChanged>(_onKeypadFoldChanged);
    on<CalculatorSessionBanked>(_onSessionBanked);
    on<CalculatorSessionNotBanked>(_onSessionNotBanked);
    on<CalculatorUndoPressed>(_onUndoPressed);
    on<CalculatorHistoryViewPressed>(_onHistoryViewPressed);
    on<CalculatorUnitSystemChanged>(_onUnitSystemChanged);
    on<CalculatorResetRequested>(_onResetRequested);
    on<CalculatorToastClosed>(_onToastClosed);
    _preferencesSubscription = preferencesRepository.watchPreferences().listen((
      preferences,
    ) {
      _lastStreamed = preferences;
      add(CalculatorPreferencesArrived(preferences));
    });
    _watchEmptyStores(state.tape.preferences.system);
    _followThePreferences(state);
    _groupOrderSubscription = _groupOrder.watchGroupOrder().listen(
      (order) => add(CalculatorGroupOrderArrived(order)),
      // The keyboard keeps the order it shows. The repository logs the
      // error at the store's boundary; here it is a warning only.
      onError: (Object error, StackTrace stackTrace) =>
          _logger.warning('The group order watch failed', error, stackTrace),
    );
    _unsavedTapesSubscription = _unsavedTapes.arrivals.listen(
      (_) => _showTheUnsavedTape(),
    );
    _showTheUnsavedTape();
  }

  void _showTheUnsavedTape() {
    // a tape this calculator kept on its own way out is the next one's
    if (_isLeaving || state.closesCalculator) return;
    if (_unsavedTapes.take() case final unsaved?) {
      add(CalculatorSessionNotBanked(unsaved));
    }
  }

  @override
  Future<void> close() async {
    _isLeaving = true;
    // not awaited, so the save below starts at once
    unawaited(_unsavedTapesSubscription.cancel());
    if (!isClosed && state.holdsWorkToBank) {
      final left = state.tape;
      final banked = await _bankSession(left);
      banked.fold((failure) => _onRefused(failure, left), (_) {});
    }
    await _preferencesSubscription.cancel();
    await _storesSubscription?.cancel();
    await _emptyStoresSubscription?.cancel();
    await _historySubscription?.cancel();
    await _groupOrderSubscription.cancel();
    return super.close();
  }

  void _onPreferencesArrived(
    CalculatorPreferencesArrived event,
    Emitter<CalculatorState> emit,
  ) {
    final echoed = _savesInFlight.indexWhere(
      (save) => save.saved == event.preferences,
    );
    if (echoed >= 0) _savesInFlight.removeRange(0, echoed + 1);
    final shown = _savesInFlight.fold(
      event.preferences,
      (preferences, save) => save.change(preferences),
    );
    emit(state.copyWith(tape: state.tape.withPreferences(shown)));
  }

  Future<void> _onUnitSystemToggled(
    CalculatorUnitSystemToggled event,
    Emitter<CalculatorState> emit,
  ) => _applySystem(emit, switch (state.tape.preferences.system) {
    MeasurementSystem.imperial => MeasurementSystem.metric,
    MeasurementSystem.metric => MeasurementSystem.imperial,
  });

  void _onSettingSheetOpened(
    CalculatorSettingSheetOpened event,
    Emitter<CalculatorState> emit,
  ) => emit(state.copyWith(openSettingSheet: () => event.setting));

  void _onSettingSheetClosed(
    CalculatorSettingSheetClosed event,
    Emitter<CalculatorState> emit,
  ) {
    if (state.openSettingSheet == null) return;
    emit(state.copyWith(openSettingSheet: () => null));
  }

  Future<void> _onSettingUpdated(
    CalculatorSettingUpdated event,
    Emitter<CalculatorState> emit,
  ) async {
    if (event.setting.selectedOptionId(state.tape.preferences) ==
        event.optionId) {
      return emit(state.copyWith(openSettingSheet: () => null));
    }
    CalculatorPreferences change(CalculatorPreferences current) =>
        event.setting.applied(current, event.optionId);
    emit(
      state.copyWith(
        tape: state.tape.withPreferences(change(state.tape.preferences)),
        openSettingSheet: () => null,
        settingSaved: () => null,
        settingSaveFailure: () => null,
      ),
    );
    await _saved(emit, change, setting: event.setting);
  }

  Future<void> _saved(
    Emitter<CalculatorState> emit,
    CalculatorPreferences Function(CalculatorPreferences) change, {
    CalculatorSetting? setting,
  }) async {
    final save = _SaveInFlight(change);
    _savesInFlight.add(save);
    final result = await _preferencesRepository.updatePreferences(change);
    emit(
      result.fold(
        (failure) {
          _savesInFlight.remove(save);
          return state.copyWith(settingSaveFailure: () => failure);
        },
        (saved) {
          if (saved == _lastStreamed) {
            _savesInFlight.removeRange(0, _savesInFlight.indexOf(save) + 1);
          } else {
            save.saved = saved;
          }
          return setting == null
              ? state
              : state.copyWith(settingSaved: () => setting);
        },
      ),
    );
  }

  @override
  void onChange(Change<CalculatorState> change) {
    super.onChange(change);
    if (_broughtBack case final broughtBack?
        when change.nextState.leavesTheTapeOf(broughtBack)) {
      _tapesLeft++;
    }
    _followTheMeasureOnScreen(change.nextState);
    _watchEmptyStores(change.nextState.tape.preferences.system);
    _followThePreferences(change.nextState);
  }

  void _watchEmptyStores(MeasurementSystem system) {
    if (system == _emptyStoresSystem) return;
    unawaited(_emptyStoresSubscription?.cancel());
    _emptyStoresSystem = system;
    _emptyStores = null;
    _emptyStoresSubscription = _tradeStores(system: system).listen(
      (stores) => _emptyStores = {
        for (final trade in Trade.values)
          if (stores.sizesFor(trade).isEmpty) trade,
      },
      onError: (Object error, StackTrace stackTrace) =>
          _logger.warning('The empty stores watch failed', error, stackTrace),
    );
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

  void _followTheMeasureOnScreen(CalculatorState next) {
    final system = next.areaForCounts == null && next.volumeForWeights == null
        ? null
        : next.tape.preferences.system;
    if (system == _watchedSystem) return;
    unawaited(_storesSubscription?.cancel());
    _storesSubscription = null;
    _watchedSystem = system;
    if (system == null) {
      if (next.stores != const TradeStores()) {
        add(const CalculatorTradeStoresArrived(TradeStores()));
      }
      return;
    }
    _storesSubscription = _tradeStores(system: system).listen(
      (stores) => add(CalculatorTradeStoresArrived(stores)),
      // The strip keeps what it showed. Warning level: the error-level
      // log belongs to the store's own boundary, not to a bloc.
      onError: (Object error, StackTrace stackTrace) =>
          _logger.warning('The trade stores watch failed', error, stackTrace),
    );
  }

  void _onGroupOrderArrived(
    CalculatorGroupOrderArrived event,
    Emitter<CalculatorState> emit,
  ) {
    final isFirstStoredOrder = _lastStoredOrder == null;
    _lastStoredOrder = event.order;
    if (_orderBeingSaved case final saving?) {
      if (listEquals(event.order, saving)) {
        _stopWaitingForSaves();
      } else if (isFirstStoredOrder || _isEarlierSave(event.order)) {
        return;
      }
    }
    if (listEquals(event.order, state.groupOrder)) return;
    final opensOnFirstGroup =
        isFirstStoredOrder && state.currentGroupIndex == 0;
    final shown = state.groupOrder.elementAtOrNull(state.currentGroupIndex);
    final index = opensOnFirstGroup
        ? 0
        : (shown == null ? -1 : event.order.indexOf(shown));
    emit(
      state.copyWith(
        groupOrder: List.unmodifiable(event.order),
        currentGroupIndex: index < 0 ? 0 : index,
      ),
    );
  }

  void _onTradeStoresArrived(
    CalculatorTradeStoresArrived event,
    Emitter<CalculatorState> emit,
  ) {
    // stores that answered for an area no longer on the display
    if (_watchedSystem == null && event.stores != const TradeStores()) return;
    emit(state.copyWith(stores: event.stores));
  }

  Future<void> _onSizeRowDeleted(
    CalculatorSizeRowDeleted event,
    Emitter<CalculatorState> emit,
  ) async {
    final row = state.sizeTable?.rows
        .where((row) => row.id == event.rowId)
        .firstOrNull;
    if (row == null) return;
    final stores = state.stores;
    final remaining = stores.copyWith(
      sheetSizes: [
        for (final size in stores.sheetSizes)
          if (!identical(size, row.count.size)) size,
      ],
    );
    // A swiped row must be gone by the next frame, so it leaves before the
    // store answers.
    emit(state.copyWith(stores: remaining));
    try {
      final deleted = await _deleteMaterialSize(
        trade: row.count.trade,
        size: row.count.size,
        system: state.tape.preferences.system,
      );
      if (deleted.isLeft() && identical(state.stores, remaining)) {
        emit(state.copyWith(stores: stores));
      }
    } catch (error, stackTrace) {
      // A store that broke instead of answering deleted nothing, so the
      // row comes back as it does after a refusal.
      if (identical(state.stores, remaining)) {
        emit(state.copyWith(stores: stores));
      }
      addError(error, stackTrace);
    }
  }

  Future<void> _onSizeSubmitted(
    CalculatorSizeSubmitted event,
    Emitter<CalculatorState> emit,
  ) async {
    CalculatorToast? said;
    try {
      said = await _addSize(event.fields);
    } catch (error, stackTrace) {
      // A store that broke instead of answering still answers the editor,
      // or its Add key would stay held; the error is reported on the bloc.
      said = const CalculatorSizeNotAddedToast();
      addError(error, stackTrace);
    }
    if (said != null && !event.isEditorOpen()) {
      // The editor was dragged closed while Add waited, so its words have
      // nowhere to go: the page says them in its red Alert (row 683).
      _emitCountingToast(
        emit,
        state.copyWith(sizeNotAdded: true, toastClosed: false),
      );
      said = null;
    }
    event.answer.complete(said);
  }

  void _onSizeEditorOpened(
    CalculatorSizeEditorOpened event,
    Emitter<CalculatorState> emit,
  ) => emit(
    state.copyWith(
      sizeNotAdded: false,
      toastClosed: state.toastClosed || state.sizeNotAdded,
    ),
  );

  Future<CalculatorToast?> _addSize(List<String> fields) async {
    // The editor refuses a field that spells no size before Add, so a size
    // the parser cannot read is answered as not added, never as added.
    if (fields case [final lengthText, final widthText]) {
      final width = state.sizeEntryLength(lengthText);
      final height = state.sizeEntryLength(widthText);
      if (width == null || height == null) {
        return const CalculatorSizeNotAddedToast();
      }
      final added = await _addMaterialSize(
        trade: Trade.drywall,
        width: width,
        height: height,
      );
      // Nobody signed in is the app's to answer, with the sign-in screen;
      // any other refusal keeps the editor open with its words.
      return added.fold(
        (failure) => switch (failure) {
          CalculatorFailure(errorType: CalculatorErrorType.notSignedIn) => null,
          _ => const CalculatorSizeNotAddedToast(),
        },
        (_) => null,
      );
    }
    return const CalculatorSizeNotAddedToast();
  }

  Future<void> _onSizePillEdited(
    CalculatorSizePillEdited event,
    Emitter<CalculatorState> emit,
  ) async {
    final counted = state.tape;
    if ((event.fields, state.countOnDisplay) case (
      [final lengthText, final widthText],
      (:final trade, :final size)?,
    )) {
      final width = _editedLength(lengthText, size.width);
      final height = _editedLength(widthText, size.height);
      if (width == null || height == null) return;
      // A deleted row's pill goes to the store even with the size kept, so
      // it names a stored row again (rows 409, 527).
      final rowStored = state.stores.sizesFor(trade).contains(size);
      if (rowStored && width == size.width && height == size.height) return;
      final updated = await _updateMaterialSize(
        trade: trade,
        size: size,
        width: width,
        height: height,
        system: counted.preferences.system,
      );
      updated.fold(
        (failure) => _tellUnlessSignedOut(
          emit,
          failure,
          state.copyWith(sizeNotAdded: true, toastClosed: false),
        ),
        (stored) {
          // A key pressed while the store answered put another tape on the
          // display: the store keeps the new size and that tape is left
          // as it is.
          if (state.tape != counted) return;
          final recounted = counted.withLastCountAt(stored.piece);
          if (recounted != null) _fold(emit, recounted);
        },
      );
    }
  }

  // A field left as the editor opened it keeps the stored measure exactly:
  // the field shows it as the pill does, to two decimals (7-5/8in reads
  // 7.63in), and reading that back would round the store.
  Length? _editedLength(String field, Length stored) =>
      field == state.sizeEntryFaces(stored)
      ? stored
      : state.sizeEntryLength(field);

  void _tellUnlessSignedOut(
    Emitter<CalculatorState> emit,
    Failure failure,
    CalculatorState told,
  ) {
    // Nobody signed in is the app's to answer, with the sign-in screen; any
    // other refusal of the store the user is told about here.
    // TODO: [CA-1741] Keep the pill's editor open with both values instead,
    // as Add does (decision tree row 525).
    // https://ripplearc.youtrack.cloud/issue/CA-1741
    if (failure case CalculatorFailure(
      errorType: CalculatorErrorType.notSignedIn,
    )) {
      return;
    }
    _emitCountingToast(emit, told);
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

  // The Materials keys that name the area on the tape for their trade
  // (Section 3.3; walkthrough 19.1). On a tape with nothing to name the
  // key still does what every function key does.
  static const Map<String, Trade> _tradeKeys = {'Drywal': Trade.drywall};

  static const Map<String, MaterialsKey> _materialsKeyIds = {
    'Footng': MaterialsKey.footing,
    'Fence': MaterialsKey.fence,
    'Qty@OC': MaterialsKey.quantityAtSpacing,
    'Weight': MaterialsKey.weight,
    'Cost': MaterialsKey.cost,
    'Msnry': MaterialsKey.masonry,
    'Drywal': MaterialsKey.drywall,
  };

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
    final trade = _tradeKeys[id];
    final storeIsEmpty = _emptyStores?.contains(trade) ?? false;
    _press(emit, (tape) {
      if (_trigKeys[id] case final function?) {
        return tape.pressTrigKey(function);
      }
      if (id == _dmsKey) return tape.pressDmsKey();
      if (trade != null) {
        final answered = tape.pressTradeKey(trade, storeIsEmpty: storeIsEmpty);
        if (answered != null) return answered;
      }
      if (_materialsKeyIds[id] case final materials?) {
        if (tape.pressMaterialsKey(materials) case final refused?) {
          return refused;
        }
      }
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
    if (state.tape.beingTyped?.entry.endsWithOpenInchPart ?? false) {
      _press(emit, (tape) => tape.pressEquals());
      if (state.notice != TapeNotice.entryClosedNothingToCompute) return;
      if (state.equalsLands case final leading?) {
        _accept(emit, leading, keepsTheCard: false);
      }
      return;
    }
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
      // under the offer's name (Drywall), with the size it was made at
      case (CalculatorSuggestionKind.materialCount, _, final count?):
        land(
          (tape) => tape.landAnswer(
            count.trade.resultKey,
            count.value,
            size: count.size,
          ),
        );
      case (CalculatorSuggestionKind.materialWeight, _, _):
        land(
          (tape) => tape.landAnswer(
            MaterialWeight.key,
            suggestion.value,
            density: suggestion.weight?.density,
          ),
        );
      // the cost lands with the rate it was priced at, which its Rate and
      // Waste pills state
      case (CalculatorSuggestionKind.cost, _, _):
        land(
          (tape) => tape.landAnswer(
            MaterialCost.key,
            suggestion.value,
            rate: suggestion.cost?.rate,
          ),
        );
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
    Scalar() || Money() => TapeChanged(tape),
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
  ) => emit(state.silenced.copyWith(currentGroupIndex: event.groupIndex));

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

  void _onSessionNotBanked(
    CalculatorSessionNotBanked event,
    Emitter<CalculatorState> emit,
  ) => _emitCountingToast(
    emit,
    state.withoutMessage.copyWith(
      unsavedTape: () => event.tape,
      toastClosed: false,
    ),
  );

  Future<void> _onUndoPressed(
    CalculatorUndoPressed event,
    Emitter<CalculatorState> emit,
  ) async {
    final banked = state.bankedTape;
    if (banked == null) return;
    final sessionId = state.bankedSessionId;
    // the tape comes back under the settings in force, a units change made
    // while the card was up included (rule 4.14; row 609)
    final restored = banked.withPreferences(state.tape.preferences);
    emit(
      state.silenced.withHistoryClosed().copyWith(
        landedAnError: false,
        tape: restored,
        bankedTape: () => null,
        bankedCarriedForward: false,
        bankedSessionId: () => null,
      ),
    );
    if (sessionId == null) return;
    _broughtBack = state;
    final leftBefore = ++_tapesLeft;
    final deleted = await _deleteSession(sessionId);
    // The tape was cleared or saved again before history answered, so it is
    // no longer "back on screen" and the second entry is allowed (row 600).
    if (leftBefore != _tapesLeft) return;
    // A session history no longer has is out of it already; any other
    // refusal leaves the tape on screen and in history both.
    final leftInHistory = deleted.fold(
      (failure) => !_isNotFound(failure),
      (_) => false,
    );
    // "Not saved to history" stays: it may be all that still names its tape
    if (leftInHistory && state.unsavedTape == null) {
      _emitCountingToast(
        emit,
        state.withoutMessage.copyWith(
          tapeLeftInHistory: () => restored,
          toastClosed: false,
        ),
      );
    }
  }

  static bool _isNotFound(Failure failure) => switch (failure) {
    CalculatorFailure(errorType: CalculatorErrorType.notFound) => true,
    _ => false,
  };

  static bool _isNotSignedIn(Failure failure) => switch (failure) {
    CalculatorFailure(errorType: CalculatorErrorType.notSignedIn) => true,
    _ => false,
  };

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
    // The repository reports a refused save; the keyboard keeps the order
    // it shows either way.
    final saving = List<String>.unmodifiable(order);
    if (_orderBeingSaved case final earlier?) _earlierSaves.add(earlier);
    _orderBeingSaved = saving;
    unawaited(_save(saving));
  }

  Future<void> _save(List<String> order) async {
    final saved = await _groupOrder.saveGroupOrder(order);
    if (saved.isLeft() && identical(_orderBeingSaved, order)) {
      _stopWaitingForSaves();
    }
  }

  bool _isEarlierSave(List<String> order) =>
      _earlierSaves.any((earlier) => listEquals(earlier, order));

  void _stopWaitingForSaves() {
    _orderBeingSaved = null;
    _earlierSaves.clear();
  }

  Future<void> _onUnitSystemChanged(
    CalculatorUnitSystemChanged event,
    Emitter<CalculatorState> emit,
  ) => _applySystem(emit, switch (event.unitSystem) {
    UnitSystem.imperial => MeasurementSystem.imperial,
    UnitSystem.metric => MeasurementSystem.metric,
  });

  Future<void> _applySystem(
    Emitter<CalculatorState> emit,
    MeasurementSystem system,
  ) async {
    if (!state.tape.isEmpty) return;
    CalculatorPreferences change(CalculatorPreferences current) =>
        current.copyWith(system: system);
    emit(
      state.copyWith(
        tape: state.tape.withPreferences(change(state.tape.preferences)),
        settingSaveFailure: () => null,
      ),
    );
    await _saved(emit, change);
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
            unsavedTape: () => null,
            tapeLeftInHistory: () => null,
          );
    switch (outcome) {
      case TapeChanged(:final tape, :final notice, :final removed):
        final session = goesOnWithTheTape
            ? null
            : _newSessionOpenedBy(state.tape, tape);
        _emitKeepingTheCard(
          emit,
          base.silenced.copyWith(
            tape: session?.fresh ?? tape,
            landedAnError: _landsAnError(state.tape, session?.fresh ?? tape),
            notice: () => notice,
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
          base.silenced.copyWith(
            landedAnError: false,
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

  static bool _landsAnError(Tape before, Tape after) =>
      switch ((before.chips.lastOrNull, after.chips.lastOrNull)) {
        (final was, final ErrorChip landed) => was != landed,
        _ => false,
      };

  Future<void> _bank(Tape tape, {bool carriedForward = false}) async {
    _tapesLeft++;
    // The card says "Saved to history", so it shows only once the store has
    // taken the tape.
    final banked = await _bankSession(tape);
    banked.fold((failure) => _onRefused(failure, tape), (session) {
      if (isClosed || _isLeaving) return;
      add(
        CalculatorSessionBanked(
          tape,
          sessionId: session.id,
          carriedForward: carriedForward,
        ),
      );
    });
  }

  void _onRefused(Failure failure, Tape tape) {
    // Nobody signed in is the sign-in screen's to answer (row 505); once the
    // calculator has been left the Alert waits for the next open (row 600).
    if (_isNotSignedIn(failure)) return;
    if (isClosed || _isLeaving || state.closesCalculator) {
      return _unsavedTapes.keep(tape);
    }
    add(CalculatorSessionNotBanked(tape));
  }

  void _emitKeepingTheCard(
    Emitter<CalculatorState> emit,
    CalculatorState next,
  ) {
    // a card or a history Alert the strip left up stays as it was: closed if
    // the user closed it, and not announced again
    if (next.toast is CalculatorHistoryToast) {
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
  ) {
    // a close that belonged to an Alert since replaced leaves the new one
    if (event.raised case final raised? when raised != state.toastsRaised) {
      return;
    }
    // a history Alert the user closed is over, so the next card is not
    // drawn as that Alert again (row 457)
    emit(
      state.copyWith(
        toastClosed: true,
        unsavedTape: () => null,
        tapeLeftInHistory: () => null,
      ),
    );
  }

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

class _SaveInFlight {
  final CalculatorPreferences Function(CalculatorPreferences) change;

  CalculatorPreferences? saved;

  _SaveInFlight(this.change);
}
