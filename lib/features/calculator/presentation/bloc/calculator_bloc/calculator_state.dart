part of 'calculator_bloc.dart';

/// The icon the display draws for each operator: a bracket chip carries the
/// operator that leads into it as its factor, and the label formatter reads
/// the operator back from the icon through the same map, so the two can
/// never disagree.
const Map<Operator, CoreIconData> operatorIcons = {
  Operator.add: CoreIcons.addOperator,
  Operator.subtract: CoreIcons.subtractOperator,
  Operator.multiply: CoreIcons.multiplyOperator,
  Operator.divide: CoreIcons.divide,
};

/// The calculator as the display area reads it: the engine's tape, which
/// group of function keys is up, and what the last key press said.
///
/// The tape is the engine's own [Tape] value (UX Design Doc Sections 1.1 and
/// 4; CA-1087): every typed value, every answer and every bracket, with the
/// active chip at its end while one is being typed. The bloc never derives
/// a second copy of it. A key the tape refuses leaves the tape as it was and
/// is carried as [refusal] for the toast; a key the tape takes with a word
/// about it carries that word as [notice]. Both are those of the last key
/// only: the next key clears them. The same refusal twice in a row is one
/// state, so a listener that must speak twice listens to the key, not the
/// state (S1b).
///
/// The getters at the end are what the page renders, read straight off the
/// tape with its formatter: the label and value rows, the chips, and the
/// strip (CA-1088, S1b), which the engine's ladder chooses for the tape
/// over the stores (G1, CA-1072; G2, CA-1073; rule 4.4) — its error state,
/// the sheet counts of the area on screen, the rule answers, the value's
/// cost and a volume's weights (E1, CA-1067), the value's conversions and
/// the placeholder, with no bind offers and no remembered values (G3,
/// CA-1074). T1a (CA-1092) owns the display's final shape.
class CalculatorState extends Equatable {
  /// The label the equals key reads while a chain continues from a result
  /// (rule 4.9: "only the equals key relabels to Ans while the chain is
  /// open"); never a chip's key.
  static const String ansKey = 'Ans';

  /// The label the equals key reads while a chip is reopened for edit and
  /// the tape has a result: pressing it finishes the edit and the result is
  /// worked out again, the word the value editor sheet uses (product
  /// decision of 13 November 2026). With no result yet the key shows the =
  /// sign, and the press still lands what [equalsLands] names.
  static const String updateKey = 'Update';

  /// The tape of chips, with the preferences it is rendered by.
  final Tape tape;

  /// Index into [groupOrder] of the group of function keys shown above the
  /// number pad.
  final int currentGroupIndex;

  /// The five function-key groups by id, in the order the keyboard shows
  /// them: Appendix B's until the user drags one to a new place in the
  /// "View all" sheet (Section 1.5). Kept for the screen only; the order
  /// that survives a restart is CA-1307's.
  final List<String> groupOrder;

  /// How far the display is pulled down: the collapsed tape, the whole
  /// current tape, the previous session above it, or the full-screen list
  /// (UX Design Doc Section 1.6, rule 4.13). Kept for the screen only.
  final DisplayAreaStage historyStage;

  /// Whether the keypad is folded away under its handle, so the detail
  /// panel can show under the collapsed display (Section 1.4).
  final bool isKeypadFolded;

  /// The tape the last bank took to history, kept in memory for Undo until
  /// the next key press or Undo (Section 1.7, term 2.19); `null` until a
  /// bank and after either. View keeps it too when the card has Undo
  /// ([cardWaitsBehindHistory]). The card has no ✕: it closes only after its
  /// Undo or View.
  final Tape? bankedTape;

  /// The id history keeps [bankedTape] under, so that Undo takes the
  /// session out of history again (walkthrough 13.2: "Undo rolls the
  /// history entry back as well as restoring the tape"); `null` with no
  /// bank pending.
  final String? bankedSessionId;

  /// The session View opened the history on, or `null`: while it is
  /// [bankedSessionId], the card waits ([cardWaitsBehindHistory]).
  final String? viewedSessionId;

  /// Whether the last bank carried its result forward into the new tape
  /// (rule 4.9: an operator after a result), so the card says so.
  final bool bankedCarriedForward;

  /// The tape history refused to take when a key, C, ✕ or leaving the page
  /// banked it, which the red Alert "Not saved to history" names; `null`
  /// once the next key closed the Alert (CA-1555; decision tree row 600,
  /// case A).
  final Tape? unsavedTape;

  /// The tape Undo brought back while history refused to take its session
  /// out, so it is on screen and still in history, which the red Alert
  /// "Still in history" names; `null` once the next key closed the Alert
  /// (CA-1555; decision tree row 600, case B).
  final Tape? tapeLeftInHistory;

  /// What the tape said when it took the last key, or `null`.
  final TapeNotice? notice;

  /// The last key's refusal, or `null` when the tape took it. Never a
  /// [TapeChanged].
  final TapeOutcome? refusal;

  /// Whether the last key was ✕, which closes the calculator in every state
  /// and returns to Home (Section 1.1; Section 5, "Closes the
  /// calculator"). Only that key sets it, and it leaves the tape as it was.
  /// The next key clears it, as it does [notice] and [refusal].
  final bool closesCalculator;

  /// The setting whose sheet is open (term 2.20), or `null`. S2b (CA-1091)
  /// takes it over with the other sheets.
  final CalculatorSetting? openSettingSheet;

  /// The setting Update just saved, for the toast titled with its name
  /// (Appendix C), or `null`; the next key clears it, as it clears
  /// [refusal]. The System of units pill saves with no toast (1.1).
  final CalculatorSetting? settingSaved;

  /// Why the last save did not reach the repository, or `null`; the next
  /// key clears it. The screen keeps the chosen setting meanwhile.
  final Failure? settingSaveFailure;

  /// The ids of the result chips the last key's edit removed, in tape
  /// order, for the message of Section 5.5 ("Arcsine removed"); empty
  /// otherwise, and cleared by the next key like [notice].
  final List<String> removedResults;

  /// Whether the store refused the size the size editor sent, so the page
  /// says it was not added (requirement N2 of CA-1095 3/3); the next key
  /// clears it, as it does [notice] and [refusal].
  final bool sizeNotAdded;

  /// How many times a key has raised a message ([toast]) since the screen
  /// opened. The same guard raised twice leaves the same [toast] in the
  /// state twice over, so the page watches this count to announce it again
  /// (rule 4.12: no key is ever silently dead).
  final int toastsRaised;

  /// Whether the message's own ✕ closed it. The next keypad key clears it
  /// with [toast] (Section 5: a red Alert closes on its ✕ or the next key,
  /// never by a timer), so the page draws [toast] while this is false.
  final bool toastClosed;

  /// The unit the last key stood for while the tape refused it, so that the
  /// toast can spell it out ("Can't append yards here", Section 5.2);
  /// `null` when the tape took the key or the key was not a unit.
  final Unit? refusedUnit;

  /// The id of the function, trig or D:M:S key the tape refused last because
  /// the open bracket is over the limit, so that the Alert can name it
  /// ("Last SIN press did nothing", decision tree row 616); `null` for any
  /// other key and any other refusal.
  final String? refusedKey;

  /// How many times a closed bracket has been reopened on this screen — C
  /// starts a fresh tape, not a fresh screen — so that the "Editing this
  /// group" toast shows for the first [groupEditToastsShown] of them only
  /// (Section 5.6).
  final int groupEditsNoticed;

  /// How many reopenings of a bracket are told how to close it.
  static const int groupEditToastsShown = 3;

  /// Whether the last key landed the error chip the tape now ends on, a
  /// new one rather than the one it already ended on, so that the red Alert
  /// of Section 5.3 is raised by the key that failed (78 Lbs ÷ 12 Feet =)
  /// and not again by a tape that comes back to it with no key failing,
  /// as Undo brings a banked error tape back. The next key clears it, as it
  /// does [notice] and [refusal].
  final bool landedAnError;

  /// The trade stores as the ladder reads them (G1, CA-1072; requirement
  /// R9): the stored sizes the bloc last read while an area is on the
  /// display, in the user's order; empty until the store answers and once
  /// the area has left.
  final TradeStores stores;

  /// The history on this phone as the history stage shows it (Section
  /// 1.6, rule 4.13): the signed-in user's past sessions, newest first,
  /// each with its tape restored under the tape's preferences; empty until
  /// the store answers and while nobody is signed in.
  final List<HistoryEntry> history;

  /// Whether the last read of the [history] failed: a list with nothing to
  /// show says "Unable to load calculations" then (Section 1.6), until a
  /// list arrives.
  final bool historyLoadFailed;

  /// Creates a [CalculatorState].
  const CalculatorState({
    this.tape = const Tape(),
    this.currentGroupIndex = 0,
    this.groupOrder = CalculatorGroupId.defaultOrder,
    this.historyStage = DisplayAreaStage.collapsed,
    this.isKeypadFolded = false,
    this.bankedTape,
    this.bankedSessionId,
    this.viewedSessionId,
    this.bankedCarriedForward = false,
    this.unsavedTape,
    this.tapeLeftInHistory,
    this.notice,
    this.refusal,
    this.closesCalculator = false,
    this.openSettingSheet,
    this.settingSaved,
    this.settingSaveFailure,
    this.removedResults = const [],
    this.toastsRaised = 0,
    this.toastClosed = false,
    this.refusedUnit,
    this.refusedKey,
    this.groupEditsNoticed = 0,
    this.stores = const TradeStores(),
    this.sizeNotAdded = false,
    this.landedAnError = false,
    this.history = const [],
    this.historyLoadFailed = false,
  });

  /// An empty tape, the first group up, nothing said.
  factory CalculatorState.initial() => const CalculatorState();

  /// A copy with the given fields replaced. [notice] and [refusal] take a
  /// `Function()?` so that `null` (clear it) and absent (keep it) are told
  /// apart.
  CalculatorState copyWith({
    Tape? tape,
    int? currentGroupIndex,
    List<String>? groupOrder,
    DisplayAreaStage? historyStage,
    bool? isKeypadFolded,
    Tape? Function()? bankedTape,
    String? Function()? bankedSessionId,
    String? Function()? viewedSessionId,
    bool? bankedCarriedForward,
    Tape? Function()? unsavedTape,
    Tape? Function()? tapeLeftInHistory,
    TapeNotice? Function()? notice,
    TapeOutcome? Function()? refusal,
    bool? closesCalculator,
    CalculatorSetting? Function()? openSettingSheet,
    CalculatorSetting? Function()? settingSaved,
    Failure? Function()? settingSaveFailure,
    List<String>? removedResults,
    int? toastsRaised,
    bool? toastClosed,
    Unit? Function()? refusedUnit,
    String? Function()? refusedKey,
    int? groupEditsNoticed,
    TradeStores? stores,
    bool? sizeNotAdded,
    bool? landedAnError,
    List<HistoryEntry>? history,
    bool? historyLoadFailed,
  }) => CalculatorState(
    tape: tape ?? this.tape,
    currentGroupIndex: currentGroupIndex ?? this.currentGroupIndex,
    groupOrder: groupOrder ?? this.groupOrder,
    historyStage: historyStage ?? this.historyStage,
    isKeypadFolded: isKeypadFolded ?? this.isKeypadFolded,
    bankedTape: bankedTape != null ? bankedTape() : this.bankedTape,
    bankedSessionId: bankedSessionId != null
        ? bankedSessionId()
        : this.bankedSessionId,
    viewedSessionId: viewedSessionId != null
        ? viewedSessionId()
        : this.viewedSessionId,
    bankedCarriedForward: bankedCarriedForward ?? this.bankedCarriedForward,
    unsavedTape: unsavedTape != null ? unsavedTape() : this.unsavedTape,
    tapeLeftInHistory: tapeLeftInHistory != null
        ? tapeLeftInHistory()
        : this.tapeLeftInHistory,
    notice: notice != null ? notice() : this.notice,
    refusal: refusal != null ? refusal() : this.refusal,
    closesCalculator: closesCalculator ?? this.closesCalculator,
    openSettingSheet: openSettingSheet != null
        ? openSettingSheet()
        : this.openSettingSheet,
    settingSaved: settingSaved != null ? settingSaved() : this.settingSaved,
    settingSaveFailure: settingSaveFailure != null
        ? settingSaveFailure()
        : this.settingSaveFailure,
    removedResults: removedResults ?? this.removedResults,
    toastsRaised: toastsRaised ?? this.toastsRaised,
    toastClosed: toastClosed ?? this.toastClosed,
    refusedUnit: refusedUnit != null ? refusedUnit() : this.refusedUnit,
    refusedKey: refusedKey != null ? refusedKey() : this.refusedKey,
    groupEditsNoticed: groupEditsNoticed ?? this.groupEditsNoticed,
    stores: stores ?? this.stores,
    sizeNotAdded: sizeNotAdded ?? this.sizeNotAdded,
    landedAnError: landedAnError ?? this.landedAnError,
    history: history ?? this.history,
    historyLoadFailed: historyLoadFailed ?? this.historyLoadFailed,
  );

  /// The same state with what the last key said cleared — the notice, the
  /// refusal, the saved setting and the save failure — as every key starts
  /// from.
  CalculatorState get silenced => copyWith(
    notice: () => null,
    refusal: () => null,
    refusedKey: () => null,
    settingSaved: () => null,
    settingSaveFailure: () => null,
  );

  /// This state with its message over, so that a later message of history
  /// brings back neither one the user closed nor one it takes the place of
  /// (decision tree row 457: "X or the next key closes it"). A refusal that
  /// raised no message stays: a note of the strip may speak for it.
  CalculatorState get withoutMessage => toast == null
      ? this
      : silenced.copyWith(
          refusedUnit: () => null,
          landedAnError: false,
          removedResults: const [],
          sizeNotAdded: false,
          unsavedTape: () => null,
          tapeLeftInHistory: () => null,
          bankedTape: () => null,
          bankedSessionId: () => null,
          bankedCarriedForward: false,
        );

  /// Whether View closed the "Saved to history" card and the history is
  /// still open: the card comes back with its Undo once the display is
  /// closed again and nothing changed (messages note of 21 December 2026).
  bool get cardWaitsBehindHistory =>
      bankedSessionId != null && viewedSessionId == bankedSessionId;

  /// This state with no "Saved to history" card, shown or waiting.
  CalculatorState get withoutCard => copyWith(
    bankedTape: () => null,
    bankedSessionId: () => null,
    bankedCarriedForward: false,
  );

  /// This state over the [arrived] history. A card that waits is dropped
  /// unless its session still heads the list and no other session came or
  /// went; the list that brings its session in for the first time is no
  /// change.
  CalculatorState withHistory(List<HistoryEntry> arrived) {
    final changed =
        cardWaitsBehindHistory &&
        (arrived.firstOrNull?.session.id != bankedSessionId ||
            history.any((entry) => entry.session.id == bankedSessionId) &&
                history.length != arrived.length);
    return (changed ? withoutCard : this).copyWith(
      history: arrived,
      historyLoadFailed: false,
    );
  }

  /// This state with a card that waited shown again, or dropped when
  /// another message is on screen; the same state when no card waits.
  CalculatorState get withTheCardBack {
    if (!cardWaitsBehindHistory) return this;
    if (toast != null) return withoutCard;
    return copyWith(
      viewedSessionId: () => null,
      toastClosed: false,
      toastsRaised: toastsRaised + 1,
    );
  }

  /// This state with its card, shown or waiting, and no other message under
  /// it, so that an Alert the user closed before the card came is not drawn
  /// again once the card goes (decision tree row 457).
  CalculatorState get withTheCardAlone => withoutMessage.copyWith(
    bankedTape: () => bankedTape,
    bankedSessionId: () => bankedSessionId,
    bankedCarriedForward: bankedCarriedForward,
  );

  /// Whether the System of units pill shows: only while the tape is empty
  /// (1.1: "hidden as soon as anything is typed and while a bracket is
  /// open", and an open bracket is a chip on the tape).
  bool get showsUnitsPill => tape.isEmpty;

  /// The System of units the tape renders by, as the keyboard names it.
  UnitSystem get currentUnitSystem => switch (tape.preferences.system) {
    MeasurementSystem.imperial => UnitSystem.imperial,
    MeasurementSystem.metric => UnitSystem.metric,
  };

  /// The id the label row names: the function key of the value being typed
  /// (`null` for a bare number, as every value inside a bracket is), else
  /// the key of the last answer or the error the last chip carries, else
  /// nothing.
  String? get labelKeyId => switch (_chipRead) {
    ValueChip(:final key) => key,
    ResultChip(:final key) => key,
    ErrorChip(:final error) => error.name,
    BracketChip() || null => null,
  };

  /// The text of the value row: the value being typed, inside an open
  /// bracket too, with the reading of a bare number written after it (30°,
  /// 7%, 8in/12in) and without the operator that leads it, which the label
  /// names ("Addition" over 12); else the last chip — a closed bracket is
  /// worth its inside's value (Section 7: "Addition · (3×4)" over 12); an
  /// error chip has no value of its own: the row reads "Error" under its
  /// title (Section 5, "Dimension Error", "Division by zero"), a word the
  /// page supplies when [valueReadsError] is true.
  String get valueText => switch (_chipRead) {
    null || ErrorChip() || BracketChip(isOpen: true) => '',
    final ValueChip chip => _entryTextOf(chip),
    BracketChip(isOpen: false, :final inner) => switch (tape.evaluator.fold(
      inner,
    )) {
      ChainValue(:final value) => _offeredText(value),
      ChainFailed() || ChainEmpty() => '',
    },
    final chip => _valueTextOf(chip),
  };

  /// What the label row names for the chip on the display (Section 1.1):
  /// the key, the operator of a chip with no key, or a bare value ("Value"
  /// over a finished 12ft as over a 12 still typed, term 2.6: the label
  /// shows always); the reading of a bare number (rule 4.10); the inside
  /// of a closed bracket (Section 7); and whether the value is still being
  /// typed. `null` when there is no chip to read: an empty tape, or an open
  /// bracket with no value being typed in it, just opened (Section 7:
  /// "Label and value are empty") or holding a Too large chip, whether or
  /// not other chips follow it.
  CalculatorDisplayLabel? get displayLabel => switch (_chipRead) {
    null => null,
    ValueChip() when _readsTheReopenedDivisor => CalculatorDisplayLabel(
      keyId: CalculationError.divisionByZero.name,
    ),
    final ValueChip chip => CalculatorDisplayLabel(
      keyId: chip.key,
      operator: chip.operator,
      reading: _readingOf(chip),
      isTyping: _isStillTyping(chip),
    ),
    ResultChip(:final key) => CalculatorDisplayLabel(keyId: key),
    ErrorChip(:final error) => CalculatorDisplayLabel(keyId: error.name),
    BracketChip(isOpen: true) => null,
    BracketChip(:final operator, :final inner) => CalculatorDisplayLabel(
      operator: operator,
      bracketExpression: inner.map(_valueTextOf).join(),
    ),
  };

  /// Whether the value row reads "Error": the chip read is an error chip,
  /// or the empty divisor that ÷ 0 reopened after its Division by zero
  /// chip, so there is no number to write under the title until the next
  /// digit (Section 5; decision tree rows 143, 144, 190). While that
  /// divisor is read, the label is the error's title too, "Division by
  /// zero" over Error, with no typing dots, until a digit retypes the
  /// divisor and the label goes back to Division (product decision of 13
  /// November 2026; Section 5.3).
  bool get valueReadsError => switch (_chipRead) {
    ErrorChip() => true,
    ValueChip() => _readsTheReopenedDivisor,
    _ => false,
  };

  bool get _readsTheReopenedDivisor => switch (_chipRead) {
    ValueChip(
      entry: EntryBuffer(isEmpty: true),
      operator: Operator.divide,
      key: null,
    ) =>
      tape.openBracket == null &&
          tape.chips.length > 1 &&
          tape.chips[tape.chips.length - 2] ==
              const ErrorChip(CalculationError.divisionByZero),
    _ => false,
  };

  /// The pills under the value (Section 1.1): the Read-as offer the tape
  /// makes for the number on the display (term 2.14), and under a count
  /// the stored size it was made at, "Sheet size: 48in x 96in" (rule 4.7).
  /// A pitch answer carries no pill: the strip lists its other two
  /// readings and Pitch cycles them (Section 8, "There is no 'Pitch
  /// written as' pill").
  List<CalculatorDependentKey> get dependentKeys => [
    if (tape.readAsOffer case final offer?)
      if (tape.chips[offer.chipIndex] case final ValueChip chip)
        CalculatorReadAsPill(
          offer: offer,
          sourceText: _entryTextOf(chip),
          targetText: _withReadingSuffix(offer.next.text, offer.to),
        ),
    if (countOnDisplay case (:final trade, :final size)?)
      CalculatorStoredSizePill(
        id: switch (trade) {
          Trade.drywall => DependentKeyId.sheetSize,
          Trade.masonry => DependentKeyId.pieceSize,
        },
        sizeText: tape.formatter.formatPieceSize(size),
        editorFields: [sizeEntryFaces(size.width), sizeEntryFaces(size.height)],
      ),
  ];

  /// The count on the display with the stored size it was made at (rule
  /// 4.7): the trade that counted it and the size its pill states. `null`
  /// when the display reads anything else, a count that names no size
  /// included.
  ({Trade trade, PieceSize size})? get countOnDisplay {
    if (_chipRead case ResultChip(:final key, size: final size?)) {
      for (final trade in Trade.values) {
        if (trade.resultKey == key) return (trade: trade, size: size);
      }
    }
    return null;
  }

  TapeChip? get _chipRead =>
      tape.beingTyped ?? tape.openBracket ?? tape.chips.lastOrNull;

  NumberReading? _readingOf(ValueChip chip) {
    if (chip.trigFunction case final function?) {
      if (function.isInverse) return NumberReading.ratio;
      return chip.entry.isDegreesMinutesSeconds
          ? NumberReading.degreesMinutesSeconds
          : NumberReading.degrees;
    }
    if (chip.entry.isDegreesMinutesSeconds) {
      return NumberReading.degreesMinutesSeconds;
    }
    return switch (chip.key) {
      PlainNumberKeys.pitch => switch (chip.value(tape.parser)) {
        Angle(spelling: AngleSpelling.risePerFoot) ||
        Length(unit: Unit.inch) => NumberReading.risePerFoot,
        Angle() => NumberReading.degrees,
        _ => null,
      },
      PlainNumberKeys.slope when chip.bareNumber != null => NumberReading.grade,
      _ => null,
    };
  }

  bool _isStillTyping(ValueChip chip) =>
      !chip.entry.isComplete &&
      !(chip.key == null &&
          chip.trigFunction == null &&
          chip.operator != null &&
          chip.bareNumber != null);

  String _entryTextOf(ValueChip chip) {
    if (chip.readsPlainNumberAsRise) {
      return _withReadingSuffix(
        '${chip.entry.text}${Unit.inch.suffix}',
        NumberReading.risePerFoot,
      );
    }
    final reading = _readingOf(chip);
    if (reading == NumberReading.risePerFoot &&
        _isAFinishedRiseFraction(chip)) {
      return switch (chip.value(tape.parser)) {
        final value? when !tape.formatter.isTooLarge(value) =>
          tape.formatter.format(value),
        _ => chip.entry.text,
      };
    }
    if (reading == null || !_writesItsReading(chip, reading)) {
      return chip.entry.text;
    }
    return _withReadingSuffix(chip.entry.text, reading);
  }

  static bool _isAFinishedRiseFraction(ValueChip chip) =>
      switch (chip.entry.tokens) {
        [Token(denominator: _?, unit: null)] => !chip.isActive,
        [Token(denominator: _?, unit: Unit.inch)] => chip.readsRiseInTwelve,
        _ => false,
      };

  static bool _writesItsReading(ValueChip chip, NumberReading reading) =>
      switch (reading) {
        NumberReading.degrees || NumberReading.grade => chip.bareNumber != null,
        NumberReading.risePerFoot => switch (chip.entry.tokens) {
          [Token(unit: Unit.inch)] => true,
          _ => false,
        },
        NumberReading.ratio || NumberReading.degreesMinutesSeconds => false,
      };

  static String _withReadingSuffix(String text, NumberReading reading) {
    if (text.isEmpty || text.endsWith('.')) return text;
    return switch (reading) {
      NumberReading.degrees => '$text°',
      NumberReading.degreesMinutesSeconds => text,
      NumberReading.risePerFoot => '$text/${Angle.inchesPerFootOfRun}in',
      NumberReading.grade || NumberReading.ratio => '$text%',
    };
  }

  // What the engine's ladder chooses for the tape over the stores (rule
  // 4.4): the rung it stopped at, row 1 of the strip, and the area it
  // counts.
  Arbitration get _arbitration => const Arbiter().arbitrate(tape, stores);

  /// The rungs the ladder asked for this strip and whether each answered,
  /// in order: what the golden replayer prints beside a failed checkpoint
  /// (G1, CA-1072).
  List<LadderStep> get ladderTrace => _arbitration.trace;

  /// Row 1 of the strip (Section 1.2), as the ladder chose it (rule 4.4):
  /// a pending trig chip's answer leading, the running total as Calc while
  /// an operator has values on both sides (term 2.15), the sheet counts of
  /// the area on screen with the rule answers behind them, and once a
  /// count is accepted the other sizes alone. Empty while the chain holds
  /// an error or a bracket is open, which is the ladder's first rung, and
  /// while a note takes the place of the suggestions (Section 1.8).
  List<CalculatorSuggestion> get suggestions => stripNote != null
      ? const []
      : [for (final offer in _arbitration.offers) _suggestion(offer)];

  /// The area the trade follow-ons count (rule 4.4): the finished area on
  /// the display — an accepted Area or a typed 180ft², never a Calc — or,
  /// while the tape ends on the counts accepted from it, the area before
  /// them; `null` when nothing on the display is an area. A silent strip
  /// still names it, so the table under the strip stays. The bloc reads
  /// the stores while this names an area.
  Area? get areaForCounts => _arbitration.countedArea;

  /// Every count of [areaForCounts] at the stored sizes, the accepted ones
  /// included, in the store's order; empty while the store's answer is
  /// still on its way.
  List<TradeCount> get materialCounts => _arbitration.counts;

  /// The volume the implications rung weighs (rule 4.4; term 2.10): a
  /// volume result the tape ends on, or a typed one no operator leads;
  /// `null` when nothing on the display is one. The bloc reads the stores
  /// while this names a volume, as it does while [areaForCounts] names an
  /// area.
  Volume? get volumeForWeights => _arbitration.weighedVolume;

  CalculatorSuggestion _suggestion(StripOffer offer) => CalculatorSuggestion(
    key: offer.key,
    value: offer.value,
    kind: switch (offer.kind) {
      StripOfferKind.answer => CalculatorSuggestionKind.answer,
      StripOfferKind.runningTotal => CalculatorSuggestionKind.runningTotal,
      StripOfferKind.materialCount => CalculatorSuggestionKind.materialCount,
      StripOfferKind.materialWeight => CalculatorSuggestionKind.materialWeight,
      StripOfferKind.cost => CalculatorSuggestionKind.cost,
    },
    text: tape.formatter.format(offer.value),
    count: offer.count,
    weight: offer.weight,
    cost: offer.cost,
    basis: switch ((offer.count, offer.weight, offer.cost)) {
      (final count?, _, _) => tape.formatter.formatPieceSize(count.size),
      (null, final weight?, _) => weight.density.name,
      (null, null, final cost?) => tape.formatter.formatRate(cost.rate),
      (null, null, null) => null,
    },
  );

  /// Whether the strip shows its placeholder, "Suggestions" (Section 1.2):
  /// no rung of the ladder answered and no note takes the strip. A silent
  /// strip shows nothing at all ("after an error the area stays empty on
  /// purpose"; decision tree row 122).
  bool get showsStripPlaceholder =>
      stripNote == null && _arbitration.showsPlaceholder;

  /// Whether row 2 of the strip is not drawn, so the strip is one row and
  /// the keypad does not move: while dependent key pills show under the
  /// value (Section 1.2, "Row 2 comes back when the pills go"; decision
  /// tree rows 355 and 455).
  bool get conversionsRowYields => dependentKeys.isNotEmpty;

  /// The sheet table of the detail panel (Section 1.4: "sheet sizes with
  /// the count for each"; walkthrough 11.3): every count of
  /// [materialCounts], the ones already landed included, since the table
  /// is the store and not the strip. `null` while nothing on the display
  /// is an area.
  CalculatorSizeTable? get sizeTable {
    final area = areaForCounts;
    if (area == null) return null;
    final seenSizes = <String, int>{};
    return CalculatorSizeTable(
      areaText: tape.formatter.format(area),
      rows: [for (final count in materialCounts) _sizeRow(count, seenSizes)],
    );
  }

  CalculatorSizeRow _sizeRow(TradeCount count, Map<String, int> seenSizes) {
    final sizeText = tape.formatter.formatPieceSize(count.size);
    final before = seenSizes[sizeText] ?? 0;
    seenSizes[sizeText] = before + 1;
    return CalculatorSizeRow(
      id: count.size.id ?? '$sizeText#$before',
      sizeText: sizeText,
      countText: tape.formatter.format(count.value),
      count: count,
    );
  }

  /// What a field of the size editor spells under the unit system in force
  /// (term 2.18: Length and Width for a size): the length, read by the
  /// calculator's own entry rules, or why the editor refuses the field.
  SizeEntry sizeEntry(String text) =>
      const SizeEntryParser().read(text, tape.preferences.system);

  /// The field of the size editor that spells [length] under the unit
  /// system in force, as the editor opened from a pill starts on it
  /// ("48Inch"); the number is the one the pill writes.
  String sizeEntryFaces(Length length) =>
      const SizeEntryParser().facesOf(length, tape.preferences.system);

  /// The length a field of the size editor spells, or `null` for a field
  /// the editor refuses ([sizeEntry]).
  Length? sizeEntryLength(String text) => switch (sizeEntry(text)) {
    SizeEntryLength(:final length) => length,
    SizeEntryRefused() => null,
  };

  /// Whether the detail panel has anything to show: dimension tiles or the
  /// sheet table.
  bool get hasDetails => dimensions.isNotEmpty || sizeTable != null;

  /// The tiles of the detail panel (Section 1.4: "Diagonal, Perimeter and
  /// the other derived values of the current inputs"): every answer the
  /// rules compute from the named values, minus the ones already landed as
  /// result chips, so that once Area 180ft² is accepted the tiles read
  /// Diagonal 21.93ft and Perimeter 58ft (walkthrough 11.3; decision tree
  /// row 224). They are read off the tape ("the dimension tiles for the
  /// current tape"), so they stay while Calc or a note takes row 1 of the
  /// strip.
  List<CalculatorSuggestion> get dimensions => [
    for (final offer in const Arbiter().ruleAnswersFor(tape))
      _suggestion(offer),
  ];

  /// Row 2 of the strip: the value on screen in its other units (term
  /// 2.12; Section 6, "Where conversions show"), as plain values with no
  /// label, as the ladder reads them ([Arbiter.conversionsFor]). Empty
  /// while the chain holds an error and while a bracket is open, as row 1
  /// is, and while a note shows, since the note takes the place of both
  /// rows (Section 1.8) and the display draws it only when the strip has
  /// nothing else to show.
  List<CalculatorSuggestion> get conversions {
    if (stripNote != null) return const [];
    return [
      for (final spelling in _arbitration.conversions)
        CalculatorSuggestion(
          key: null,
          value: spelling,
          kind: CalculatorSuggestionKind.conversion,
          text: tape.formatter.format(spelling),
        ),
    ];
  }

  /// The suggestion = lands (Section 1.2): the first one on the strip,
  /// unless an operator still waits for its number, where = says why
  /// instead of landing anything. Once the tape has a result, = lands only a
  /// running total or a trig answer, never a rule answer the named values
  /// earned nor a sheet count, a weight or a cost read from it: "= still
  /// lands that suggestion.
  /// This is true only before the tape has a result" (term 2.15). So a tape
  /// that ends on a result lands nothing, after Length 12 ft Width 10 ft =
  /// 5 ft the equals key reads = and Diagonal stays a chip to tap, and after
  /// an accepted Area the counts lead row 1 under the = sign.
  CalculatorSuggestion? get equalsLands {
    if (tape.endsWithOperator) return null;
    final leading = suggestions.firstOrNull;
    if (leading == null || _isARuleAnswerAfterAResult(leading)) return null;
    return leading;
  }

  static const Set<CalculatorSuggestionKind> _earnedByTheRules = {
    CalculatorSuggestionKind.answer,
    CalculatorSuggestionKind.materialCount,
    CalculatorSuggestionKind.materialWeight,
    CalculatorSuggestionKind.cost,
  };

  bool _isARuleAnswerAfterAResult(CalculatorSuggestion suggestion) =>
      _earnedByTheRules.contains(suggestion.kind) &&
      suggestion.key != tape.trigAnswer?.key &&
      tape.chips.any((chip) => chip is ResultChip);

  /// The id the equals key is named by: the key of the suggestion = lands
  /// ([equalsLands]; term 2.15: "the equals key takes the name of the first
  /// suggestion"; whether the name fits on the key is the page's call),
  /// [ansKey] when that suggestion is the Calc of a chain continuing from
  /// a result (rule 4.9; a chip with no operator starts a chain and a result
  /// chip restarts it, Section 7), `null` for the = sign, so the key never
  /// names an answer that pressing it would not land. While a chip is
  /// reopened for edit the key reads [updateKey] over a tape with a result
  /// and the = sign over one without (product decision of 13 November
  /// 2026), whatever the strip offers.
  String? get equalsKeyId {
    if (tape.editing != null) return _hasAResult ? updateKey : null;
    return switch (equalsLands) {
      null => null,
      CalculatorSuggestion(kind: CalculatorSuggestionKind.runningTotal)
          when _chainStartsOnAResult =>
        ansKey,
      CalculatorSuggestion(:final key) => key,
    };
  }

  bool get _hasAResult => tape.chips.any((chip) => chip is ResultChip);

  bool get _stripIsSilent => _arbitration.silence != null;

  /// The note that takes the place of the suggestions (Section 1.8), or
  /// `null`: a warning first — a pitch, a slope or a Sides count the rules
  /// cannot use (Sections 5.4 and 1.8; the Sides note only once the count
  /// is finished, or holds a 0 or a decimal part), a prefix trig chip its
  /// function cannot answer — then the D:M:S key that changed nothing on a
  /// pitch answer, which the next key closes, then the tip of a percent just
  /// pressed on + or − (CA-1376). An open bracket silences the suggestions
  /// but not that tip, which is of the bracket's own total (decision tree
  /// row 393).
  CalculatorStripNote? get stripNote {
    if (_stripIsSilent) {
      return tape.openBracket != null ? _percentTip : null;
    }
    switch (const DeterministicRules().refusalFor(
      tape.namedValues,
      sidesStillTyped: tape.beingTyped?.key == PlainNumberKeys.sides,
    )) {
      case RuleRefusal.pitchOutOfRange:
        return CalculatorPitchOutOfRangeNote(
          isAtLeastARightAngle: _pitchDegrees >= DeterministicRules.rightAngle,
        );
      case RuleRefusal.flatPitchHasNoRun:
        return const CalculatorFlatPitchHasNoRunNote();
      case RuleRefusal.slopeOutOfRange:
        return const CalculatorSlopeOutOfRangeNote();
      case RuleRefusal.sidesNotWhole:
        return const CalculatorSidesNotWholeNote();
      case null:
        break;
    }
    if (tape.beingTyped case ValueChip(
      asksAnUndefinedTrig: true,
      :final trigFunction?,
    )) {
      return CalculatorTrigCannotAnswerNote(trigFunction);
    }
    if (refusal == const TapeRefused(TapeRefusal.pitchHasNoDms)) {
      return const CalculatorPitchHasNoDmsNote();
    }
    return _percentTip;
  }

  /// The tip of a percent just pressed on + or −, or `null`: the chain the
  /// percent sits in (the open bracket's, or the tape's) ends on it, and no
  /// key has been refused since (Section 1.8: it closes on the next key).
  CalculatorPercentTipNote? get _percentTip {
    if (refusal != null) return null;
    final openIndex = tape.openBracketIndex;
    final chain = switch (openIndex) {
      final index? => switch (tape.chips[index]) {
        BracketChip(:final inner) => inner,
        _ => const <TapeChip>[],
      },
      null => tape.chips,
    };
    final (operator, percent) = switch (chain.lastOrNull) {
      ValueChip(:final operator, isPercent: true, :final entry) => (
        operator,
        '${entry.text}%',
      ),
      final BracketChip bracket when bracket.isPercent => (
        bracket.operator,
        _valueTextOf(bracket).substring(_lead(bracket.operator).length),
      ),
      _ => (null, ''),
    };
    if (operator != Operator.add && operator != Operator.subtract) return null;
    final evaluator = tape.evaluator;
    final before = evaluator.fold(chain.sublist(0, chain.length - 1));
    final after = evaluator.fold(chain);
    if ((before, after) case (
      ChainValue(value: final total),
      ChainValue(value: final withPercent),
    )) {
      final adds = operator == Operator.add;
      final amount = adds
          ? evaluator.arithmetic.combine(withPercent, Operator.subtract, total)
          : evaluator.arithmetic.combine(total, Operator.subtract, withPercent);
      if (amount case ArithmeticValue(:final value)) {
        final formatter = tape.formatter;
        final offered =
            formatter.isTooLarge(total) || formatter.isTooLarge(value)
            ? formatter.asLanded(total)
            : total;
        return CalculatorPercentTipNote(
          addsToTheTotal: adds,
          percent: percent,
          total: formatter.format(offered),
          amount: formatter.format(_tipAmount(value, offered)),
          ofTheBracket: openIndex != null,
        );
      }
    }
    return null;
  }

  String _offeredText(Quantity value) =>
      tape.formatter.format(tape.formatter.asOffered(value));

  double get _pitchDegrees => switch (tape.namedValues[DimensionKey.pitch.id]) {
    Angle(:final degrees) => degrees,
    Scalar(:final value) => value,
    final Length rise => Angle.ofRiseOverRun(
      rise.preciseTicks / Length.ticksPerInch / Angle.inchesPerFootOfRun,
    ).degrees,
    _ => 0,
  };

  bool get _chainStartsOnAResult {
    for (final chip in tape.chips.reversed) {
      final operator = switch (chip) {
        ValueChip(:final operator) => operator,
        ResultChip(:final operator) => operator,
        BracketChip(:final operator) => operator,
        ErrorChip() => null,
      };
      if (operator == null) return chip is ResultChip;
    }
    return false;
  }

  /// The tape as chips the display area draws: a value chip is its key over
  /// its text, an answer its key over the formatted value, each led by the
  /// operator that joins it to the chain, as the prototype's tape reads
  /// (2 | +(3×4) | ×5 | Calc70); an error chip carries its error as the
  /// label the page titles it by. A bracket is one chip in the face of its
  /// state (term 2.22): open while the keypad types inside it, closed once
  /// it has its ")"; it holds what was typed inside — the chip draws the
  /// parentheses — and the operator that leads it is its factor. The chips
  /// other than an open bracket are inert — dimmed and deaf to a tap until
  /// it closes ("Chips before an open bracket are dimmed and cannot be
  /// tapped"; Section 7, "The chips after it wait, dimmed") — and a result
  /// after a reopened bracket keeps its chip but reads a dash.
  /// While a chip is being edited in place the results after it are drawn
  /// dashed (rule 4.8: "results downstream show dashed while the edit is
  /// open"); they keep their value, which recomputes as the edit goes.
  List<CoreCalculatorChip> get chipsList {
    final openIndex = tape.openBracketIndex;
    final editedIndex = tape.editing?.index;
    return [
      for (final (index, chip) in tape.chips.indexed)
        CoreCalculatorChip(
          key: ValueKey('calc_chip_$index'),
          label: switch (chip) {
            ValueChip(:final key) => key,
            ResultChip(:final key) => key,
            ErrorChip(:final error) => error.name,
            BracketChip() => null,
          },
          value: switch (chip) {
            ErrorChip() => null,
            BracketChip(isPercent: true, isOpen: false, :final inner) =>
              '(${inner.map(_valueTextOf).join()})%',
            BracketChip(:final inner) => inner.map(_valueTextOf).join(),
            ResultChip() when openIndex != null && index > openIndex =>
              staleResultDash,
            _ => _valueTextOf(chip),
          },
          factor: switch (chip) {
            BracketChip(:final operator?) => operatorIcons[operator],
            _ => null,
          },
          type: switch (chip) {
            ValueChip(isActive: true) => CoreCalculatorChipType.active,
            ValueChip() => CoreCalculatorChipType.editable,
            ResultChip() when editedIndex != null && index > editedIndex =>
              CoreCalculatorChipType.dashed,
            BracketChip(isOpen: true) => CoreCalculatorChipType.bracketOpen,
            // the closed-bracket chip draws its own "(…)" and has no place
            // for a % after its ")", so a percent bracket is a plain chip
            BracketChip(isPercent: true) => CoreCalculatorChipType.editable,
            BracketChip() => CoreCalculatorChipType.bracketClosed,
            ResultChip() => CoreCalculatorChipType.result,
            ErrorChip() => CoreCalculatorChipType.error,
          },
          inert: openIndex != null && index != openIndex,
        ),
    ];
  }

  static CalculatorSavedToHistoryToast _savedToHistoryToast(
    Tape banked, {
    bool carriedForward = false,
  }) {
    final chips = banked.chips;
    switch (chips.lastOrNull) {
      case ResultChip(:final key, :final value):
        return CalculatorSavedToHistoryToast(
          resultKey: key,
          resultText: banked.formatter.format(value),
          carriedForward: carriedForward,
        );
      case ErrorChip(:final error):
        // the card names the keys of the chain that failed and the error
        // (decision tree rows 35 and 153), led by the result the chain went
        // on from, never the raw number
        final start = chips.lastIndexWhere((chip) => chip is ResultChip);
        final from = start < 0 ? null : chips[start] as ResultChip;
        return CalculatorSavedToHistoryToast(
          resultKey: from?.key,
          resultText: [
            if (from != null) banked.formatter.format(from.value),
            for (final chip in chips.sublist(start + 1, chips.length - 1))
              _typedStepOf(chip),
          ].join(' '),
          error: error,
          carriedForward: carriedForward,
        );
      default:
        return CalculatorSavedToHistoryToast(
          resultKey: null,
          resultText: null,
          carriedForward: carriedForward,
        );
    }
  }

  static CalculatorTapeName _nameInHistory(Tape tape) => CalculatorTapeName(
    card: _savedToHistoryToast(tape),
    steps: [
      for (final chip in tape.chips)
        switch (chip) {
          ValueChip(:final operator, :final key, :final text) =>
            CalculatorTypedStep(operator: operator, key: key, text: text),
          BracketChip(:final operator) => CalculatorTypedStep(
            operator: operator,
            text: _typedBracketOf(chip),
          ),
          ResultChip(:final operator, :final key, :final value) =>
            CalculatorTypedStep(
              operator: operator,
              key: key,
              text: tape.formatter.format(value),
            ),
          ErrorChip(:final error) => CalculatorTypedStep(
            key: error.name,
            text: '',
          ),
        },
    ],
  );

  static String _typedBracketOf(BracketChip bracket) {
    final inside = [
      for (final chip in bracket.inner) _typedStepOf(chip),
    ].where((step) => step.isNotEmpty).join(' ').trimRight();
    final closing = switch (bracket) {
      BracketChip(isOpen: true) => '',
      BracketChip(isPercent: true) => ')%',
      BracketChip() => ')',
    };
    return '($inside$closing';
  }

  static String _typedStepOf(TapeChip chip) {
    final (operator, body) = switch (chip) {
      ValueChip(:final operator, :final text) => (operator, text),
      final BracketChip bracket => (
        bracket.operator,
        bracket.copyWith(operator: () => null).expression,
      ),
      ResultChip() || ErrorChip() => (null, ''),
    };
    return operator == null ? body : '${operator.symbol} $body';
  }

  /// What a result after a reopened bracket reads while the bracket is open
  /// (Section 7: "shows a dash, 'Calc —', so that no out-of-date number can
  /// be read"); the page writes it as it is, with no unit word after it.
  static const String staleResultDash = '—';

  String _valueTextOf(TapeChip chip) => switch (chip) {
    final ValueChip chip =>
      '${_lead(chip.operator)}${_entryTextOf(chip)}${_percentSign(chip.isPercent)}',
    ResultChip(:final operator, :final value) =>
      '${_lead(operator)}${tape.formatter.format(value)}',
    BracketChip(
      :final operator,
      :final inner,
      :final isOpen,
      :final isPercent,
    ) =>
      '${_lead(operator)}(${inner.map(_valueTextOf).join()}${isOpen ? '' : ')'}'
          '${_percentSign(isPercent && !isOpen)}',
    ErrorChip() => '',
  };

  static String _lead(Operator? operator) => operator?.symbol ?? '';

  static String _percentSign(bool isPercent) => isPercent ? '%' : '';

  // What a percent of a length total is worth, as the percent tip writes
  // it: in inches under a foot of a total in feet (decision tree row 390:
  // 5ft + 10 % "Adds 10% of the total 5ft = 6in"), else in the total's
  // own unit (10ft + 10 % adds 1ft).
  static Quantity _tipAmount(Quantity amount, Quantity total) => switch ((
    amount,
    total,
  )) {
    (Length(:final ticks), Length(unit: Unit.foot || Unit.footInch))
        when ticks.abs() < Length.ticksPerFoot =>
      Length(ticks, unit: Unit.inch),
    (Length(:final ticks), Length(:final unit)) => Length(ticks, unit: unit),
    (final Volume amount, Volume(:final unit)) => amount.spelledIn(unit),
    _ => amount,
  };

  @override
  List<Object?> get props => [
    tape,
    currentGroupIndex,
    groupOrder,
    historyStage,
    isKeypadFolded,
    landedAnError,
    bankedTape,
    bankedSessionId,
    viewedSessionId,
    bankedCarriedForward,
    unsavedTape,
    tapeLeftInHistory,
    notice,
    refusal,
    sizeNotAdded,
    closesCalculator,
    openSettingSheet,
    settingSaved,
    settingSaveFailure,
    removedResults,
    refusedUnit,
    refusedKey,
    groupEditsNoticed,
    toastsRaised,
    toastClosed,
    stores,
    history,
    historyLoadFailed,
  ];

  /// The cards of the history stage, oldest first (Section 1.6): the
  /// display area peeks at its last card and lists the cards top to bottom
  /// down to the tape, so the newest session is the one at the peek and
  /// the one beside the tape (row 322). Each card holds the past tape's
  /// chips drawn as the display draws a tape with nothing open and nothing
  /// being edited, and the result it was banked with. Built once per
  /// history that lands: every state that keeps the history reads the
  /// same cards, so a key press builds none.
  List<CalculatorHistoryCard> get historyCards =>
      _cards[history] ??= _cardsOf(history);

  static final _cards = Expando<List<CalculatorHistoryCard>>();

  static List<CalculatorHistoryCard> _cardsOf(List<HistoryEntry> history) => [
    for (final entry in history.reversed)
      CalculatorHistoryCard(
        id: entry.session.id,
        isToday: entry.isToday,
        bankedAt: entry.session.lastCalculationAt,
        chips: CalculatorState(tape: entry.tape).chipsList,
        resultText: entry.session.resultText,
      ),
  ];

  /// Whether leaving the calculator banks the tape (term 2.19, "leaving
  /// the page"; Section 5.1: "the open tape is saved to history, finished
  /// or not"): it holds more than a value still being typed. An empty tape
  /// banks nothing, and a lone number that never sealed has nothing to
  /// keep (rule 4.13); a bracket that stands alone and open is judged by
  /// what is inside it, so a bare "(" is an empty tape.
  bool get holdsWorkToBank {
    final beingTyped = tape.beingTyped == null ? 0 : 1;
    final bracket = tape.openBracket;
    if (bracket != null && tape.chips.length == 1) {
      return bracket.inner.length > beingTyped;
    }
    return tape.chips.length > beingTyped;
  }

  /// Whether the tape Undo brought back in [broughtBack] is gone from the
  /// screen in this state: it held work and this one holds none, or nothing
  /// is left on the tape. A lone value that is still there, typed on or not,
  /// has not left, whatever came after it and went again.
  bool leavesTheTapeOf(CalculatorState broughtBack) =>
      broughtBack.holdsWorkToBank && !holdsWorkToBank || _isBlank;

  bool get _isBlank => tape.chips.every(
    (chip) => chip is ValueChip && chip.entry.isEmpty && chip.key == null,
  );

  /// Whether the detail panel shows under the display: the keypad is
  /// folded away and the display is collapsed (Section 1.4: the panel takes
  /// the room the keys leave; a pulled-down display takes it back).
  bool get showsDetailPanel =>
      isKeypadFolded && historyStage == DisplayAreaStage.collapsed;

  /// The message the page shows above the key sheet, or `null`: what the
  /// last key left to say in a red Alert (Section 5), the "Editing this
  /// group" note, or the "Saved to history" card that a bank raises and no
  /// key does (Section 1.7), which gives way to the results an edit
  /// removed, the size not added and that note. The red Alerts are
  /// the results an edit removed; the editing guard, with the incomplete
  /// number as the value row shows it, which is nothing for an empty chip;
  /// ⌫ again on the emptied first chip of a chain (rule 4.8);
  /// and the unit guards, named for the unit the key stood for — "takes a
  /// length, not `<kind>`" (one message whether the unit came first or after
  /// a finished length) and "keeps" under a dimension key on fresh entry
  /// and on a reopened chip alike, "Can't append" on a reopened compound.
  /// Under Pitch the "keeps" words name the rise the Inch key made, not the
  /// pitch it reads as: [Pitch] 6 [Inch] [Inch] and [Pitch] 6/12 [Inch]
  /// [Inch] both say "Pitch keeps 6in" and "would make this 6in²", never
  /// 6in/12in² (decision tree rows 456 and 622).
  /// A chip tapped while ÷ waits for its divisor reads "Type a divisor first"
  /// (row 554).
  /// = with no operator and no suggestion says "Nothing to compute yet" and
  /// names the value, on fresh entry (row 304) and when it closes an edit
  /// (row 644), also with an operator waiting behind the value; with a
  /// calculation or an answer of the strip before that operator the Alert
  /// asks for its number, as = does with no edit open (row 108).
  /// Where the strip warns about a pitch or a slope the Alert
  /// repeats the warning instead (row 375), and after an error chip the
  /// Alert of that error comes back, if it has one. It stays silent on an
  /// empty tape, under the Sides note, and when = closed a named inch part
  /// and the strip now has an answer to land. A digit on a reopened chip
  /// that ends in an inch fraction is named as not added (row 642).
  /// Pitch is no length: a weight or the lumber unit under it reads "Pitch
  /// cannot use a weight" (rule 4.10), with words that say the number
  /// stays a rise where an Imperial phone reads it as one (8 stays as
  /// 8in/12in; product decision of 6 December 2026), and a unit refused
  /// after a rise already typed there has no words in the doc and none
  /// here. Neither has a fraction under Pitch: the body would name what
  /// Inch and = give for a bare number, and = on Pitch 1/4 is refused while
  /// on Pitch 6/12 it gives 26.57°, the angle of that rise in 12.
  /// "Calculation can't be processed" names the two values that did not
  /// fit, with their kinds (Section 5.3; decision tree row 598): for a
  /// bracket that cannot close and for the Dimension Error chip the last
  /// key landed ([landedAnError]), while no chip is reopened, and again on
  /// a second = that has nothing more to land; a typed value as the tape
  /// writes it, a worked-out one with no 0in part. A tape that comes back
  /// to the error chip with no key landing it, as Undo brings one back,
  /// raises nothing. A bracket that cannot close because its inside divides
  /// by zero (( 1 ÷ 0 then =) reads "Division by zero" and how to change the
  /// 0. A unit refused inside a chip edit because its chain
  /// would fail names the step that would fail and ends on ⌫ for the edited
  /// chip (rows 416 and 598); a chip edit's recompute that lands the error
  /// chip has no message here yet. The key-named guards speak only while a
  /// chip under a key is being typed. On a result the unit key it is already
  /// in reads "Already in feet", "Already in square feet" or "Already in
  /// pounds" (decision tree rows 48, 303 and 653); a unit key of another kind
  /// refused on a result stays silent here. Any other refusal has no message
  /// here yet; a result, an error and a bracket chip take no tap on the page,
  /// so the tape's refusal of one never reaches a message.
  /// A digit or a unit key past the limit, and a sixteenth digit, say so
  /// (Section 5.1), and so does every key a bracket over the limit refuses, a
  /// function, trig or D:M:S key by its name (Section 5.3; rows 46 and 616).
  CalculatorToast? get toast {
    if (sizeNotAdded) return const CalculatorSizeNotAddedToast();
    if (removedResults.isNotEmpty) {
      return CalculatorResultRemovedToast(keys: removedResults);
    }
    if (notice == TapeNotice.editingThisGroup &&
        groupEditsNoticed <= groupEditToastsShown) {
      return const CalculatorEditingGroupToast();
    }
    if (unsavedTape case final unsaved?) {
      return CalculatorNotSavedToHistoryToast(_nameInHistory(unsaved));
    }
    if (tapeLeftInHistory case final left?) {
      return CalculatorStillInHistoryToast(_nameInHistory(left));
    }
    if (notice == TapeNotice.bracketWentTooLarge) {
      return CalculatorBracketTooLargeToast(
        isBelow: tape.openBracketIsBelowTheLimit,
      );
    }
    if (bankedTape case final banked? when !cardWaitsBehindHistory) {
      return _savedToHistoryToast(banked, carriedForward: bankedCarriedForward);
    }
    if (notice == TapeNotice.entryClosedNothingToCompute) {
      return _nothingToComputeToast ?? _clashOfTheFailedStep;
    }
    if (notice == TapeNotice.editClosedOperatorNeedsANumber) {
      return _toastOfTheWaitingOperator;
    }
    if (notice == TapeNotice.editClosedAnswerNeedsANumber) {
      return CalculatorTypeANumberFirstToast(
        operator: _lead(tape.beingTyped?.operator),
      );
    }
    final typed = tape.beingTyped;
    final partHasNoUnitYet = _partHasNoUnitYet(
      typed,
      refusedEquals:
          refusal == const TapeRefused(TapeRefusal.partTooLargeToClose),
    );
    final key = typed?.key;
    return switch ((refusal, refusedUnit, key)) {
      (
        TapeRefused(
          reason: TapeRefusal.finishThisValueFirst ||
              TapeRefusal.partTooLargeToClose,
        ),
        _,
        _,
      )
          when partHasNoUnitYet != null =>
        partHasNoUnitYet,
      (TapeRefused(reason: TapeRefusal.finishThisValueFirst), _, _) =>
        CalculatorFinishValueToast(value: valueText),
      (
        TapeEntryRefused(reason: EntryRefusal.compoundPartNeedsItsUnit),
        final refused?,
        _,
      )
          when partHasNoUnitYet != null &&
              (refused.dimension == Dimension.weight ||
                  refused.isMetric && !partHasNoUnitYet.unit.isMetric) =>
        CalculatorPartRefusesUnitToast(
          refusedUnit: refused,
          typed: valueText,
          value: partHasNoUnitYet.value,
          unit: partHasNoUnitYet.unit,
        ),
      (TapeEntryRefused(reason: EntryRefusal.compoundPartNeedsItsUnit), _, _) ||
      (
        TapeRefused(reason: TapeRefusal.dmsNeedsAPlainAngle),
        _,
        _,
      ) when partHasNoUnitYet != null => partHasNoUnitYet,
      (
        TapeEntryRefused(reason: EntryRefusal.fractionAfterFeetNeedsInch),
        _,
        _,
      ) =>
        _fractionHasNoUnitYet(typed),
      (TapeEntryRefused(reason: EntryRefusal.compoundPartNeedsItsUnit), _, _) ||
      (TapeRefused(reason: TapeRefusal.dmsNeedsAPlainAngle), _, _)
          when typed != null && typed.entry.endsWithFractionAfterFeet =>
        _fractionHasNoUnitYet(typed, refused: refusedUnit),
      (TapeRefused(reason: TapeRefusal.sidesTakesACount), final unit?, _) =>
        CalculatorSidesTakesACountToast(
          unit: unit,
          count: typed?.entry.text ?? '',
          hasItsSize: [
            DimensionKey.diameter.id,
            DimensionKey.radius.id,
          ].any(tape.namedValues.containsKey),
        ),
      (TapeRefused(reason: TapeRefusal.typeANewFirstValue), _, _) =>
        const CalculatorTypeNewFirstValueToast(),
      (TapeDigitRefused(:final digit), _, _) => CalculatorDigitNotAddedToast(
        digit: digit,
        value: key == PlainNumberKeys.pitch ? _riseOf(valueText) : valueText,
      ),
      (
        TapeEntryRefused(reason: EntryRefusal.cannotAppendUnit),
        final unit?,
        _,
      ) =>
        CalculatorCannotAppendUnitToast(value: valueText, unit: unit),
      (
        TapeEntryRefused(reason: EntryRefusal.needsLength),
        final unit?,
        PlainNumberKeys.pitch,
      )
          when _isABareNumber(typed) =>
        CalculatorPitchUnitToast(
          unit: unit,
          value: typed?.entry.text ?? '',
          readsRise: typed?.readsPlainNumberAsRise ?? false,
        ),
      (
        TapeEntryRefused(
          reason: EntryRefusal.needsLength || EntryRefusal.tailNeedsLength,
        ),
        _,
        PlainNumberKeys.pitch,
      ) =>
        null,
      (
        TapeEntryRefused(reason: EntryRefusal.needsLength),
        final unit?,
        final key?,
      ) =>
        CalculatorNeedsLengthToast(key: key, unit: unit),
      (TapeEntryRefused(reason: EntryRefusal.tailNeedsLength), final unit?, _)
          when typed != null && partHasNoUnitYet != null =>
        CalculatorPartNeedsItsLengthUnitToast(
          refusedUnit: unit,
          finished: EntryBuffer(
            typed.entry.tokens.sublist(0, typed.entry.tokens.length - 1),
          ).text,
          number: partHasNoUnitYet.number,
          value: partHasNoUnitYet.value,
          unit: partHasNoUnitYet.unit,
        ),
      (
        TapeEntryRefused(reason: EntryRefusal.tailNeedsLength),
        final unit?,
        final key?,
      ) =>
        CalculatorNeedsLengthToast(key: key, unit: unit),
      (
        TapeUnitRefused(
          refusal: UnitKeyRefused(reason: UnitKeyRefusal.keepsLength),
        ),
        final unit?,
        final key?,
      ) =>
        CalculatorKeepsLengthToast(
          key: key,
          unit: unit,
          value: key == PlainNumberKeys.pitch ? _riseOf(valueText) : valueText,
        ),
      (
        TapeUnitRefused(
          refusal: UnitKeyRefused(
            reason: UnitKeyRefusal.alreadyInUnit,
            :final alternative,
          ),
        ),
        final unit?,
        _,
      ) =>
        _alreadyInUnit(unit, alternative),
      (TapeEntryRefused(reason: EntryRefusal.partOfSixtyOrMore), _, _) =>
        const CalculatorPartUnderSixtyToast(),
      (TapeEntryRefused(reason: EntryRefusal.minutesHaveTwoDigits), _, _) =>
        const CalculatorMinutesTwoDigitsToast(),
      (TapeEntryRefused(reason: EntryRefusal.minutesHaveAThirdDigit), _, _) =>
        const CalculatorMinutesThirdDigitToast(),
      (TapeEntryRefused(reason: EntryRefusal.secondsHaveTwoDigits), _, _) =>
        const CalculatorSecondsTwoDigitsToast(),
      (TapeEntryRefused(reason: EntryRefusal.angleHasThreeParts), _, _) =>
        const CalculatorAngleThreePartsToast(),
      (TapeEntryRefused(reason: EntryRefusal.tooLarge), _, _) =>
        const CalculatorTooLargeToast(),
      (TapeEntryRefused(reason: EntryRefusal.tooManyDigits), _, _) =>
        const CalculatorTooManyDigitsToast(),
      (TapeRefused(reason: TapeRefusal.bracketHoldsTooLarge), _, _) =>
        CalculatorBracketTooLargeToast(
          key: refusedKey,
          isBelow: tape.openBracketIsBelowTheLimit,
        ),
      (TapeRefused(reason: TapeRefusal.nothingToCompute), _, _) =>
        _nothingToComputeToast ?? _landedClash,
      (TapeRefused(reason: TapeRefusal.areaMustBeMoreThanZero), _, _) =>
        const CalculatorAreaMoreThanZeroToast(),
      (TapeBracketFailed(:final failure), _, _) => _clashOf(
        failure,
        insideABracket: true,
      ),
      (
        TapeEditFailed(:final failure, :final edited, :final workedFrom),
        _,
        _,
      ) =>
        _clashOf(
          failure,
          insideABracket: false,
          edited: edited,
          workedFrom: workedFrom,
        ),
      (null, _, _) when landedAnError => _landedClash,
      (TapeRefused(reason: TapeRefusal.noSheetSizes), _, _) =>
        const CalculatorNoSizesToast(Trade.drywall),
      (TapeRefused(reason: TapeRefusal.noPieceSizes), _, _) =>
        const CalculatorNoSizesToast(Trade.masonry),
      (TapeRefused(reason: TapeRefusal.lengthMustBeMoreThanZero), _, _) =>
        const CalculatorLengthMoreThanZeroToast(),
      (TapeRefused(reason: TapeRefusal.volumeMustBeMoreThanZero), _, _) =>
        const CalculatorVolumeMoreThanZeroToast(),
      (
        TapeMaterialsKeyRefused(
          :final key,
          :final shown,
          :final value,
          :final afterDivisionByZero,
        ),
        _,
        _,
      ) =>
        CalculatorMaterialsKeyNeedsToast(
          key: key,
          amount: value,
          amountText: value == null ? null : _clashTextOf(shown, value),
          afterDivisionByZero: afterDivisionByZero,
        ),
      (TapeRefused(reason: TapeRefusal.areaBesideNamedSizes), final unit?, _) =>
        _besideNamedSizes(unit),
      (TapeRefused(reason: TapeRefusal.volumeBesideHeight), final unit?, _) =>
        _besideNamedSizes(unit, raisesToAVolume: true),
      (
        TapeKeyRefused(
          reason: TapeRefusal.onlyHeightGoesWithAnArea,
          :final key,
        ),
        _,
        _,
      ) =>
        _besideATypedArea(key),
      (
        TapeKeyRefused(reason: TapeRefusal.noSizeGoesWithAVolume, :final key),
        _,
        _,
      ) =>
        _besideAVolume(key),
      (TapeRefused(reason: TapeRefusal.percentNeedsANumber), _, _) =>
        CalculatorPercentNeedsANumberToast(
          operator: _lead(tape.beingTyped?.operator),
        ),
      (TapeRefused(reason: TapeRefusal.operatorNeedsANumber), _, _) =>
        CalculatorEqualsNeedsANumberToast(
          operator: _lead(tape.beingTyped?.operator),
        ),
      (TapeRefused(reason: TapeRefusal.bracketNeedsANumber), _, _) =>
        CalculatorBracketNeedsANumberToast(
          operator: _lead(tape.beingTyped?.operator),
        ),
      (TapeRefused(reason: TapeRefusal.answerNeedsANumber), _, _) =>
        CalculatorTypeANumberFirstToast(
          operator: _lead(tape.beingTyped?.operator),
        ),
      (TapeRefused(reason: TapeRefusal.typeADivisorFirst), _, _)
          when tape.editing == null =>
        const CalculatorTypeADivisorFirstToast(),
      (TapeRefused(reason: TapeRefusal.noBracketInsideAnEdit), _, _) =>
        const CalculatorFinishTheEditToast(),
      (TapeRefused(reason: TapeRefusal.addAnOperatorFirst), _, _) =>
        const CalculatorAddAnOperatorFirstToast(),
      (TapeRefused(reason: TapeRefusal.percentNeedsAnOperator), _, _) =>
        CalculatorPercentNeedsAnOperatorToast(
          insideABracket: tape.openBracket != null,
        ),
      (TapeRefused(reason: TapeRefusal.alreadyAPercent), _, _) =>
        const CalculatorAlreadyAPercentToast(),
      (TapeRefused(reason: TapeRefusal.percentTakesNoUnit), _, _) =>
        const CalculatorPercentTakesNoUnitToast(),
      (TapeRefused(reason: TapeRefusal.percentHasNoUnit), _, _) =>
        const CalculatorPercentHasNoUnitToast(),
      (TapeRefused(reason: TapeRefusal.percentDividesByZero), _, _) =>
        CalculatorPercentDividesByZeroToast(
          bracket: switch (tape.chips.lastOrNull) {
            BracketChip(:final inner) => '(${inner.map(_valueTextOf).join()})',
            _ => '',
          },
        ),
      _ => null,
    };
  }

  CalculatorToast? _alreadyInUnit(Unit unit, Quantity? alternative) =>
      switch (_chipRead) {
        ResultChip(:final value) => CalculatorAlreadyInUnitToast(
          value: value,
          valueText: tape.formatter.format(value),
          unit: unit,
          otherUnit: switch (alternative) {
            Volume(:final unit) || Length(:final unit) => unit,
            _ => null,
          },
        ),
        final ValueChip open when tape.editing != null || tape.endsWithResult =>
          switch (open.value(tape.parser)) {
            final value? => CalculatorAlreadyInUnitToast(
              value: value,
              valueText: _entryTextOf(open),
              unit: unit,
            ),
            null => null,
          },
        _ => null,
      };

  static String _riseOf(String pitch) {
    const perFootOfRun = '/${Angle.inchesPerFootOfRun}in';
    return pitch.endsWith(perFootOfRun)
        ? pitch.substring(0, pitch.length - perFootOfRun.length)
        : pitch;
  }

  CalculatorToast? get _landedClash =>
      switch ((tape.editing, tape.chips.lastOrNull, tape.failedStep)) {
        (null, ErrorChip(replacesAResult: false), final failure?) => _clashOf(
          failure,
          insideABracket: false,
        ),
        _ => null,
      };

  CalculatorToast? get _clashOfTheFailedStep => switch (tape.failedStep) {
    final failure? => _clashOf(failure, insideABracket: false),
    null => null,
  };

  CalculatorToast? _clashOf(
    ChainFailed failure, {
    required bool insideABracket,
    ValueChip? edited,
    List<TapeChip> workedFrom = const [],
  }) => switch (failure) {
    ChainFailed(
      error: CalculationError.dimensionError,
      :final left?,
      :final leftChip,
      :final right,
      :final rightChip,
    ) =>
      CalculatorIncompatibleKindsToast(
        left: left,
        leftText: _clashTextOf(leftChip, left),
        right: right,
        rightText: _clashTextOf(rightChip, right),
        insideABracket: insideABracket,
        editedText: edited == null ? null : _entryTextOf(edited),
        leftSource: workedFrom.isEmpty
            ? null
            : workedFrom.map(_spacedTextOf).join(' '),
      ),
    ChainFailed(error: CalculationError.divisionByZero) when insideABracket =>
      const CalculatorBracketDividesByZeroToast(),
    ChainFailed() => null,
  };

  String _spacedTextOf(TapeChip chip) {
    final lead = _lead(switch (chip) {
      ValueChip(:final operator) ||
      BracketChip(:final operator) ||
      ResultChip(:final operator) => operator,
      ErrorChip() => null,
    });
    final text = switch (chip) {
      ResultChip() => _withoutZeroInches(_valueTextOf(chip)),
      _ => _valueTextOf(chip),
    };
    return lead.isEmpty ? text : '$lead ${text.substring(lead.length)}';
  }

  String _clashTextOf(TapeChip? chip, Quantity value) => switch (chip) {
    final ValueChip typed => _entryTextOf(typed),
    final BracketChip bracket => _valueTextOf(
      bracket,
    ).substring(_lead(bracket.operator).length),
    ResultChip() ||
    ErrorChip() ||
    null => _withoutZeroInches(_offeredText(value)),
  };

  static String _withoutZeroInches(String text) => text.endsWith(_zeroInches)
      ? text.substring(0, text.length - _zeroInches.length)
      : text;

  static final String _zeroInches = ' 0${Unit.inch.suffix}';

  CalculatorToast _besideATypedArea(String key) {
    final read = tape.readForANewChip;
    final area = read.typedAreaOnItsOwn?.entry.text ?? '';
    final volume = read.volumeWithHeight;
    final height = read.namedSizes
        .where((chip) => chip.key == DimensionKey.height.id)
        .firstOrNull;
    if (height == null) {
      return CalculatorOnlyHeightGoesWithAnAreaToast(key: key, area: area);
    }
    if (volume == null) {
      return CalculatorSizeDoesNotGoWithAnAreaToast(key: key, area: area);
    }
    return CalculatorAreaAndHeightMakeAVolumeToast(
      key: key,
      height: height.entry.text,
      area: area,
      volume: tape.formatter.format(volume),
    );
  }

  CalculatorSizeDoesNotGoWithAVolumeToast _besideAVolume(String key) {
    final read = tape.readForANewChip;
    final found = read.volumeOnItsOwn;
    return CalculatorSizeDoesNotGoWithAVolumeToast(
      key: key,
      volume: switch (found) {
        (:final index, :final volume) => switch (read.chips[index]) {
          final ValueChip chip => chip.entry.text,
          _ => tape.formatter.format(volume),
        },
        null => '',
      },
      area: key == DimensionKey.height.id
          ? tape.areaOneBackspaceAway?.entry.text
          : null,
    );
  }

  CalculatorBesideNamedSizesToast _besideNamedSizes(
    Unit unit, {
    bool raisesToAVolume = false,
  }) {
    final sides = tape.sidesOfAnArea;
    final sizesMakeAnArea = sides.length >= 2;
    final sizes = sizesMakeAnArea ? sides : tape.namedSizes;
    return CalculatorBesideNamedSizesToast(
      unit: unit,
      raisesToAVolume: raisesToAVolume,
      sizesMakeAnArea: sizesMakeAnArea,
      sizeKeys: [
        for (final chip in sizes)
          if (chip case ValueChip(:final key?)) key,
      ],
      sizeValues: [for (final chip in sizes) chip.entry.text],
      number: [
        for (final token in tape.beingTyped?.entry.tokens ?? const <Token>[])
          token.digits,
      ].join(' '),
      value: valueText,
    );
  }

  static CalculatorPartHasNoUnitYetToast? _partHasNoUnitYet(
    ValueChip? typed, {
    required bool refusedEquals,
  }) {
    if (typed == null || typed.isEditing) return null;
    final unit = typed.entry.openPartUnit;
    if (unit == null) return null;
    return CalculatorPartHasNoUnitYetToast(
      number: typed.entry.tokens.last.digits,
      value: '${typed.entry.text}${unit.suffix}',
      unit: unit,
      offersEquals: typed.key != null && typed.entry.openInchPartFitsAFoot,
      refusedEquals: refusedEquals,
    );
  }

  CalculatorToast? _fractionHasNoUnitYet(ValueChip? typed, {Unit? refused}) {
    if (typed == null) return null;
    if (typed.isEditing) return CalculatorFinishValueToast(value: valueText);
    final value = '${typed.entry.text}${Unit.inch.suffix}';
    if (refused != null &&
        (refused.dimension == Dimension.weight || refused.isMetric)) {
      return CalculatorPartRefusesUnitToast(
        refusedUnit: refused,
        typed: valueText,
        value: value,
        unit: Unit.inch,
      );
    }
    final Token(:digits, :denominator) = typed.entry.tokens.last;
    return CalculatorFractionHasNoUnitYetToast(
      fraction: '$digits/$denominator',
      value: value,
    );
  }

  static bool _isABareNumber(ValueChip? typed) =>
      typed != null &&
      typed.entry.tokens.every((token) => token.denominator == null);

  CalculatorToast? get _nothingToComputeToast => switch (stripNote) {
    CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true) =>
      const CalculatorRangeWarningToast(
        CalculatorRangeWarning.pitchUnderRightAngle,
      ),
    CalculatorPitchOutOfRangeNote() => const CalculatorRangeWarningToast(
      CalculatorRangeWarning.pitchAtLeastZero,
    ),
    CalculatorFlatPitchHasNoRunNote() => const CalculatorRangeWarningToast(
      CalculatorRangeWarning.flatPitchHasNoRun,
    ),
    CalculatorSlopeOutOfRangeNote() => const CalculatorRangeWarningToast(
      CalculatorRangeWarning.slopeAboveZero,
    ),
    // = closed the inch part of a named value and the strip now has an
    // answer to land, so there is something to compute after all
    null when valueText.isNotEmpty && equalsLands == null =>
      CalculatorNothingToComputeToast(value: valueText),
    _ => null,
  };

  CalculatorToast get _toastOfTheWaitingOperator {
    final chips = tape.chips.sublist(0, tape.chips.length - 1);
    final before = copyWith(
      tape: Tape(
        chips: [
          ...chips.take(chips.length - 1),
          switch (chips.last) {
            final ValueChip last => last.copyWith(isActive: true),
            final last => last,
          },
        ],
        preferences: tape.preferences,
      ),
    );
    final nothingToCompute = before.tape.runningTotal is ChainFailed
        ? null
        : before._nothingToComputeToast;
    return nothingToCompute ??
        CalculatorEqualsNeedsANumberToast(
          operator: _lead(tape.beingTyped?.operator),
        );
  }
}
