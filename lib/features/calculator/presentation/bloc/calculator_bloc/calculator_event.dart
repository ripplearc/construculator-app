// coverage:ignore-file
part of 'calculator_bloc.dart';

/// What the keyboard and the display area ask of the tape (UX Design Doc
/// Section 1.3). Every event names a key; the bloc presses it on the tape
/// and the tape decides what it means.
sealed class CalculatorEvent extends Equatable {
  const CalculatorEvent();

  @override
  List<Object?> get props => [];
}

/// A function key was tapped, on the strip or in the "View all" sheet.
class CalculatorKeySelected extends CalculatorEvent {
  /// The stable, locale-independent id of the key — never its displayed
  /// label, which changes with locale.
  final String id;

  const CalculatorKeySelected(this.id);

  @override
  List<Object?> get props => [id];
}

/// A digit or the decimal point was pressed.
class CalculatorDigitPressed extends CalculatorEvent {
  /// The digit, or `.`.
  final String digit;

  const CalculatorDigitPressed(this.digit);

  @override
  List<Object?> get props => [digit];
}

/// The fraction key `/` was pressed: 1 [Feet] 1 [/] 16 [Inch] is 1ft 1/16in.
class CalculatorFractionPressed extends CalculatorEvent {
  const CalculatorFractionPressed();
}

/// A unit key of the keyboard's unit column was pressed.
class CalculatorUnitSelected extends CalculatorEvent {
  /// The unit the key stands for.
  final Unit unit;

  const CalculatorUnitSelected(this.unit);

  @override
  List<Object?> get props => [unit];
}

/// An arithmetic operator key was pressed.
class CalculatorOperatorPressed extends CalculatorEvent {
  /// The operator the key stands for.
  final Operator operator;

  const CalculatorOperatorPressed(this.operator);

  @override
  List<Object?> get props => [operator];
}

/// The % key was pressed (UX Design Doc Section 7, "Percent").
class CalculatorPercentPressed extends CalculatorEvent {
  const CalculatorPercentPressed();
}

/// The equals key was pressed.
class CalculatorEqualsPressed extends CalculatorEvent {
  const CalculatorEqualsPressed();
}

/// A control key was pressed: ⌫, C or the bracket key.
class CalculatorControlActioned extends CalculatorEvent {
  /// The control that was pressed.
  final ControlAction action;

  const CalculatorControlActioned(this.action);

  @override
  List<Object?> get props => [action];
}

/// A chip of the suggestion strip was tapped (Section 1.2): its answer
/// lands on the tape, or its conversion re-spells the value in place.
class CalculatorSuggestionAccepted extends CalculatorEvent {
  /// The chip that was tapped, as the state offered it.
  final CalculatorSuggestion suggestion;

  const CalculatorSuggestionAccepted(this.suggestion);

  @override
  List<Object?> get props => [suggestion];
}

/// The Read-as pill was tapped (term 2.14): the number is re-read the
/// other way, and a trig answer after it is rebuilt.
class CalculatorReadAsAccepted extends CalculatorEvent {
  const CalculatorReadAsAccepted();
}

/// A chip of the tape was tapped (Section 1.1: "Tap an input chip to edit
/// it"; rule 4.8): a finished value reopens in place, the chip being edited
/// seals, and a result says it is read, not edited.
class CalculatorChipTapped extends CalculatorEvent {
  /// Index of the chip on the tape, as the display lists it.
  final int index;

  const CalculatorChipTapped(this.index);

  @override
  List<Object?> get props => [index];
}

/// The display's ✕ was tapped: it closes the calculator and returns to
/// Home, whatever is on the tape (Section 1.1). It never clears a value;
/// ⌫ does that.
class CalculatorCloseRequested extends CalculatorEvent {
  const CalculatorCloseRequested();
}

/// A different group of function keys was selected.
class CalculatorGroupSelected extends CalculatorEvent {
  /// Index of the newly selected group.
  final int groupIndex;

  const CalculatorGroupSelected(this.groupIndex);

  @override
  List<Object?> get props => [groupIndex];
}

/// The display was pulled down or pushed back to [stage] (Section 1.6).
class CalculatorHistoryStageChanged extends CalculatorEvent {
  /// The stage the display settled on.
  final DisplayAreaStage stage;

  const CalculatorHistoryStageChanged(this.stage);

  @override
  List<Object?> get props => [stage];
}

/// The keypad was folded away under its handle, or brought back
/// (Section 1.4).
class CalculatorKeypadFoldChanged extends CalculatorEvent {
  /// Whether the keypad is folded away.
  final bool isFolded;

  const CalculatorKeypadFoldChanged(this.isFolded);

  @override
  List<Object?> get props => [isFolded];
}

/// A tape was banked to history and a clean tape started (rule 4.9); the
/// card shows with Undo and View until the next key press. The bloc raises
/// it when the store has taken the tape (U1, CA-1097), after the key event
/// that banked the tape: every key closes the card, so a bank raised before
/// its own key would be closed by that key and the card would never show
/// (decision tree rows 5, 56 and 317).
class CalculatorSessionBanked extends CalculatorEvent {
  /// The tape that went to history, as it was.
  final Tape tape;

  /// The id history keeps the session under, which Undo removes it by;
  /// `null` when nothing was stored.
  final String? sessionId;

  /// Whether its result opened the new tape as a Calc chip (an operator
  /// after a result), so the card reads "carried forward".
  final bool carriedForward;

  const CalculatorSessionBanked(
    this.tape, {
    this.sessionId,
    this.carriedForward = false,
  });

  @override
  List<Object?> get props => [tape, sessionId, carriedForward];
}

/// Undo on the "Saved to history" card: the banked tape comes back exactly
/// and the card closes (Section 1.7).
class CalculatorUndoPressed extends CalculatorEvent {
  const CalculatorUndoPressed();
}

/// View on the "Saved to history" card: the card closes and the display
/// stays on the stage it is on (Section 1.7).
class CalculatorHistoryViewPressed extends CalculatorEvent {
  const CalculatorHistoryViewPressed();
}

/// The order of the function-key groups this phone keeps arrived from the
/// store, at the start and after every change (L3).
class CalculatorGroupOrderArrived extends CalculatorEvent {
  /// The five group ids in the order to show.
  final List<String> order;

  const CalculatorGroupOrderArrived(this.order);

  @override
  List<Object?> get props => [order];
}

/// A group was dragged to a new place in the "View all" sheet (Section 1.5:
/// "The ⠿ handle drags a group into a new order").
class CalculatorGroupsReordered extends CalculatorEvent {
  /// Where the group was in the order the keyboard showed.
  final int oldIndex;

  /// Where the drag left it; the groups between shift by one.
  final int newIndex;

  const CalculatorGroupsReordered({
    required this.oldIndex,
    required this.newIndex,
  });

  @override
  List<Object?> get props => [oldIndex, newIndex];
}

/// The System of units toggle was switched. Refused while anything is on
/// the tape, as the pill is (Section 1.1: the toggle shows only while the
/// tape is empty).
class CalculatorUnitSystemChanged extends CalculatorEvent {
  /// The newly selected system.
  final UnitSystem unitSystem;

  const CalculatorUnitSystemChanged(this.unitSystem);

  @override
  List<Object?> get props => [unitSystem];
}

/// The settings arrived from the repository: the signed-in user's, or a
/// change synced from another device. Every value on screen re-renders
/// under them (rule 4.14).
class CalculatorPreferencesArrived extends CalculatorEvent {
  /// The settings to render by.
  final CalculatorPreferences preferences;

  const CalculatorPreferencesArrived(this.preferences);

  @override
  List<Object?> get props => [preferences];
}

/// A deep link asked for a setting sheet (term 2.20): the sheet for
/// [setting] opens over the keyboard.
class CalculatorSettingSheetOpened extends CalculatorEvent {
  /// The setting the sheet holds.
  final CalculatorSetting setting;

  const CalculatorSettingSheetOpened(this.setting);

  @override
  List<Object?> get props => [setting];
}

/// The setting sheet was closed without Update: nothing changes.
class CalculatorSettingSheetClosed extends CalculatorEvent {
  const CalculatorSettingSheetClosed();
}

/// Update was pressed on a setting sheet: the chosen option is saved, every
/// value on screen re-renders, and a toast says so (Section 1.5).
class CalculatorSettingUpdated extends CalculatorEvent {
  /// The setting the sheet held.
  final CalculatorSetting setting;

  /// The id of the chosen option, one of [CalculatorSetting.optionIds].
  final String optionId;

  const CalculatorSettingUpdated(this.setting, this.optionId);

  @override
  List<Object?> get props => [setting, optionId];
}

/// The System of units pill was tapped (1.1): the other system takes
/// over, with no sheet and no toast. Refused while anything is on the tape,
/// where the pill does not show.
class CalculatorUnitSystemToggled extends CalculatorEvent {
  const CalculatorUnitSystemToggled();
}

/// The calculator should start again with an empty tape.
class CalculatorResetRequested extends CalculatorEvent {
  const CalculatorResetRequested();
}

/// The ✕ of the red Alert was tapped (Section 5: the message closes on its
/// ✕ or the next keypad key).
class CalculatorToastClosed extends CalculatorEvent {
  const CalculatorToastClosed();
}

/// The trade stores answered, or changed, while an area is on the display
/// (requirement R9): the stored sizes the ladder counts it by, in the
/// user's order; empty stores once the area has left the display. Not a
/// key: what the last key said stays.
class CalculatorTradeStoresArrived extends CalculatorEvent {
  /// The stores as the ladder reads them.
  final TradeStores stores;

  const CalculatorTradeStoresArrived(this.stores);

  @override
  List<Object?> get props => [stores];
}

/// History answered, or changed (Section 1.6): the signed-in user's past
/// sessions with their tapes, newest first, under the preferences the bloc
/// watches them by. Not a key: what the last key said stays.
class CalculatorHistoryArrived extends CalculatorEvent {
  /// The past sessions, newest first.
  final List<HistoryEntry> history;

  /// Creates the event of the [history] the store answered.
  const CalculatorHistoryArrived(this.history);

  @override
  List<Object?> get props => [history];
}

/// A row of the detail panel's sheet table was deleted, by its trash
/// button or a swipe (Section 1.4). The row and its chip leave at once and
/// the size is removed from the store; a delete the store refuses puts
/// them back, unless the store has answered since. Not a key: the tape and
/// what the last key said stay.
class CalculatorSizeRowDeleted extends CalculatorEvent {
  /// The [CalculatorSizeRow.id] of the row.
  final String rowId;

  const CalculatorSizeRowDeleted(this.rowId);

  @override
  List<Object?> get props => [rowId];
}

/// Add in the size editor opened from "+ Add size" in the detail panel's
/// sheet table (Section 1.4; term 2.18). [fields] holds the Length and
/// Width fields as typed, and the size, width first, is added to the
/// drywall store; its count reaches the table and the strip through the
/// open watch (R9). The editor waits for [answer]: it closes once the size
/// is in the store, and stays open with every field as typed when the
/// store refused it, showing "Size not added" above the fields (decision
/// tree rows 505 and 525; CA-1538). When the store refuses after the
/// editor has closed, which [isEditorOpen] tells, the page says "Size not
/// added" in its red Alert instead (row 683). Not a key: the tape and what
/// the last key said stay.
class CalculatorSizeSubmitted extends CalculatorEvent {
  /// The editor's fields: Length (the new size's width), then Width (its
  /// height).
  final List<String> fields;

  /// Completed with `null` once the size is in the store, and with nobody
  /// signed in, which the app answers with the sign-in screen; completed
  /// with the words the editor shows when the store refused the size.
  final Completer<CalculatorToast?> answer;

  /// Whether the editor that sent the Add is still open when the store
  /// answers; open unless the caller says otherwise.
  final bool Function() isEditorOpen;

  /// Creates the Add of [fields], answered through [answer].
  const CalculatorSizeSubmitted(
    this.fields,
    this.answer, {
    this.isEditorOpen = _editorStaysOpen,
  });

  static bool _editorStaysOpen() => true;

  @override
  List<Object?> get props => [fields, answer];
}

/// The size editor opened from the pill of the count on the display closed
/// (rule 4.7; term 2.18). Closed with Update, [fields] holds the Length
/// and Width fields as typed: the stored row the count was made from is
/// rewritten to that size, width first, and the count is made again at it
/// in place. Closed any other way, [fields] is empty and nothing changes.
/// Not a key: what the last key said stays.
class CalculatorSizePillEdited extends CalculatorEvent {
  /// The editor's fields: Length (the size's width), then Width (its
  /// height); empty when the editor closed without Update.
  final List<String> fields;

  const CalculatorSizePillEdited(this.fields);

  @override
  List<Object?> get props => [fields];
}

/// "+ Add size" or a row's pencil in the detail panel's sheet table opened
/// the size editor (Section 1.4): it closes the page's red Alert "Size not added" if one
/// shows (row 683). Not a key: the tape and what the last key said stay.
class CalculatorSizeEditorOpened extends CalculatorEvent {
  /// Creates the event.
  const CalculatorSizeEditorOpened();
}

/// Update in the size editor opened from a row's pencil in the detail
/// panel's sheet table (Section 1.4: "edited with the pencil"; walkthrough
/// 11.5; term 2.18). [fields] holds the Length and Width fields as typed,
/// and the stored size behind [row] is rewritten to that size, in its
/// place, so its count and its chip change where they are; a size that
/// left the store while the editor was open is added back as a new row
/// (decision tree row 409). Fields that still hold what the editor started
/// on write nothing. The editor waits for [answer] as it does for Add: it
/// closes once the row is rewritten, and stays open with every field as
/// typed when the store refused it, showing "Size not added" above the
/// fields (decision tree rows 505 and 525). When the store refuses after
/// the editor has closed, which [isEditorOpen] tells, the page says "Size
/// not added" in its red Alert instead, as it does for Add (row 683). Not a
/// key: the tape and what the last key said stay.
class CalculatorSizeRowEdited extends CalculatorEvent {
  /// The row the pencil was tapped on, as it read when the editor opened.
  final CalculatorSizeRow row;

  /// The editor's fields: Length (the size's width), then Width (its
  /// height).
  final List<String> fields;

  /// Completed with `null` once the row is rewritten, when nothing was
  /// changed, and with nobody signed in, which the app answers with the
  /// sign-in screen; completed with the words the editor shows when the
  /// store refused the size.
  final Completer<CalculatorToast?> answer;

  /// Whether the editor that sent the Update is still open when the store
  /// answers; open unless the caller says otherwise.
  final bool Function() isEditorOpen;

  /// Creates the Update of [row] to [fields], answered through [answer].
  const CalculatorSizeRowEdited(
    this.row,
    this.fields,
    this.answer, {
    this.isEditorOpen = CalculatorSizeSubmitted._editorStaysOpen,
  });

  @override
  List<Object?> get props => [row, fields, answer];
}
