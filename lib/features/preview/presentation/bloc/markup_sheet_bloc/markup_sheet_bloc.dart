import 'dart:async';

import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_message_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/mappers/applied_markup_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/markup_message_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/overall_chips_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/kept_markup_rates_repository.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/domain/validators/markup_field_validator.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rxdart/rxdart.dart';

part 'markup_sheet_event.dart';
part 'markup_sheet_state.dart';

/// Runs the Markup sheet of the Preview page: its height, the Overall and Per
/// category buttons, the chips, the switch "Show markup as its own line" and
/// the blue message with its "Back to" link.
///
/// The bloc follows the saved estimate, so what it shows is always what the
/// phone holds. Every change is saved on the estimate at once, and the
/// message of a change appears when the save succeeds. A save that fails
/// shows an error message with a way to try again.
///
/// The rates the account keeps are offered, never applied. Each change first
/// records the rates from before it, and [MarkupSheetLeft] keeps the rates
/// still applied. If the visit changed the rates, the state offers the new ones
/// at once, and a tap does not wait for the send. Opening the sheet sends a kept rate that the account could
/// not take before. Kept rates that cannot be read read as none, and a record
/// that cannot be written does not stop the change itself.
///
/// Saves run one after the other, whatever their event. Each save puts the
/// saved estimate into the state at once, so the next save reads it. Dispose by
/// closing the bloc: it follows the estimate stream until then, and a second
/// start replaces the first.
class MarkupSheetBloc extends Bloc<MarkupSheetEvent, MarkupSheetState> {
  final CostEstimationRepository _estimations;
  final MarkupLinesRepository _lines;
  final KeptMarkupRatesRepository _keptRatesRepository;
  final MarkupChargeCalculator _calculator;
  KeptMarkupRates _keptRates = KeptMarkupRates.none;
  AppliedMarkup? _savedMarkup;
  KeptMarkupRates? _ratesBeforeVisit;
  Completer<void> _leftHandled = Completer<void>();
  Future<void> _lastSave = Future.value();
  List<MarkupLine> _loadedLines = const [];

  MarkupSheetBloc({
    required this._estimations,
    required this._lines,
    required this._keptRatesRepository,
    this._calculator = const MarkupChargeCalculator(),
  }) : super(const MarkupSheetInitial()) {
    on<MarkupSheetStarted>(
      _onStarted,
      transformer: (events, mapper) => events.switchMap(mapper),
    );
    on<MarkupSheetHeightToggled>(_onHeightToggled);
    on<MarkupSheetHeightSet>(_onHeightSet);
    on<MarkupPercentChipTapped>(_onPercentChipTapped);
    on<MarkupAmountChipTapped>(
      (event, emit) => _openForm(
        emit,
        const MarkupFormRequest(
          mode: MarkupMode.overall,
          fieldKind: MarkupFieldKind.amount,
        ),
      ),
    );
    on<MarkupOtherPercentChipTapped>(
      (event, emit) =>
          _openForm(emit, const MarkupFormRequest(mode: MarkupMode.overall)),
    );
    on<MarkupCategoryChipTapped>(
      (event, emit) => _openForm(
        emit,
        MarkupFormRequest(
          mode: MarkupMode.perCategory,
          focusCategory: event.category,
        ),
      ),
    );
    on<MarkupOverallTabTapped>(_onOverallTabTapped);
    on<MarkupPerCategoryTabTapped>(_onPerCategoryTabTapped);
    on<MarkupSwitchTapped>(_onSwitchTapped);
    on<MarkupMessageLinkTapped>(_onMessageLinkTapped);
    on<MarkupMessageClosed>(_onMessageClosed);
    on<MarkupFormApplied>(_onFormApplied);
    on<MarkupFormDismissed>(_onFormDismissed);
    on<MarkupSheetLeft>(_onLeft);
  }

  Future<void> _inOrder(Future<void> Function() save) {
    final run = _lastSave.then((_) => save());
    _lastSave = run.catchError((_) {});
    return run;
  }

  Future<void> _onStarted(
    MarkupSheetStarted event,
    Emitter<MarkupSheetState> emit,
  ) async {
    emit(const MarkupSheetLoading());
    final (failure, lines) = (await _lines.getMarkupLines(event.estimationId))
        .fold<(Failure?, List<MarkupLine>)>(
          (failure) => (failure, const []),
          (lines) => (null, lines),
        );
    if (failure != null) {
      emit(MarkupSheetFailure(failure));
      return;
    }
    _loadedLines = lines;
    unawaited(_keptRatesRepository.sendUnsentRates());
    _keptRates = (await _keptRatesRepository.getKeptRates()).fold(
      (_) => KeptMarkupRates.none,
      (kept) => kept,
    );
    await emit.forEach(
      _estimations.watchEstimation(event.estimationId),
      onData: (result) => result.fold<MarkupSheetState>(
        (failure) =>
            state is MarkupSheetLoaded ? state : MarkupSheetFailure(failure),
        (estimate) => _loadedFrom(estimate, lines),
      ),
    );
  }

  MarkupSheetLoaded _loadedFrom(CostEstimate estimate, List<MarkupLine> lines) {
    final markup = AppliedMarkupMapper.fromConfiguration(
      estimate.markupConfiguration,
    );
    final charge = _calculator.calculate(
      lines: lines,
      configuration: estimate.markupConfiguration,
    );
    _savedMarkup = markup;
    final current = state;
    if (current is MarkupSheetLoaded) {
      return current.copyWith(
        markup: markup,
        showMarkup: estimate.showMarkup,
        charge: charge,
      );
    }
    return MarkupSheetLoaded(
      estimationId: estimate.id,
      projectId: estimate.projectId,
      markup: markup,
      showMarkup: estimate.showMarkup,
      charge: charge,
      keptRates: _keptRates,
      height: markup.isNone
          ? MarkupSheetHeight.expanded
          : MarkupSheetHeight.collapsed,
    );
  }

  void _onHeightToggled(
    MarkupSheetHeightToggled event,
    Emitter<MarkupSheetState> emit,
  ) {
    final current = state;
    if (current is! MarkupSheetLoaded) return;
    emit(
      current.copyWith(
        height: current.height == MarkupSheetHeight.expanded
            ? MarkupSheetHeight.collapsed
            : MarkupSheetHeight.expanded,
      ),
    );
  }

  void _onHeightSet(
    MarkupSheetHeightSet event,
    Emitter<MarkupSheetState> emit,
  ) {
    final current = state;
    if (current is! MarkupSheetLoaded) return;
    emit(current.copyWith(height: event.height));
  }

  Future<void> _onPercentChipTapped(
    MarkupPercentChipTapped event,
    Emitter<MarkupSheetState> emit,
  ) => _inOrder(() async {
    final current = state;
    if (current is! MarkupSheetLoaded) return;
    await _apply(
      emit,
      current.markup.copyWith(
        mode: MarkupMode.overall,
        lastOverall: PercentMarkupRate(event.percent),
      ),
      MarkupChangeSource.chip,
    );
  });

  Future<void> _onOverallTabTapped(
    MarkupOverallTabTapped event,
    Emitter<MarkupSheetState> emit,
  ) => _inOrder(() async {
    final current = state;
    if (current is! MarkupSheetLoaded ||
        current.markup.mode == MarkupMode.overall) {
      return;
    }
    if (current.markup.lastOverall == null) {
      _openForm(emit, const MarkupFormRequest(mode: MarkupMode.overall));
      return;
    }
    await _apply(
      emit,
      current.markup.copyWith(mode: MarkupMode.overall),
      MarkupChangeSource.tab,
    );
  });

  Future<void> _onPerCategoryTabTapped(
    MarkupPerCategoryTabTapped event,
    Emitter<MarkupSheetState> emit,
  ) => _inOrder(() async {
    final current = state;
    if (current is! MarkupSheetLoaded ||
        current.markup.mode == MarkupMode.perCategory) {
      return;
    }
    if (!current.markup.hasSavedPerCategory) {
      _openForm(emit, const MarkupFormRequest(mode: MarkupMode.perCategory));
      return;
    }
    await _apply(
      emit,
      current.markup.copyWith(mode: MarkupMode.perCategory),
      MarkupChangeSource.tab,
    );
  });

  Future<void> _onSwitchTapped(
    MarkupSwitchTapped event,
    Emitter<MarkupSheetState> emit,
  ) => _inOrder(() async {
    final current = state;
    if (current is! MarkupSheetLoaded || !current.isSwitchEnabled) return;
    final saved = await _estimations.updateShowMarkup(
      estimationId: current.estimationId,
      showMarkup: event.showMarkup,
      projectId: current.projectId,
    );
    saved.fold(
      (_) => _emitLoaded(
        emit,
        (loaded) => loaded.copyWith(
          message: const MarkupMessage(kind: MarkupMessageKind.saveFailed),
        ),
      ),
      (estimate) => _emitLoaded(
        emit,
        (_) => _loadedFrom(estimate, _loadedLines).copyWith(
          message: MarkupMessageMapper.forSwitch(
            markup: current.markup,
            showMarkup: event.showMarkup,
            undoTo:
                current.message?.undoTo ??
                current.markup.copyWith(lastOverall: PercentMarkupRate.zero),
          ),
        ),
      ),
    );
  });

  Future<void> _onMessageLinkTapped(
    MarkupMessageLinkTapped event,
    Emitter<MarkupSheetState> emit,
  ) => _inOrder(() async {
    final current = state;
    if (current is! MarkupSheetLoaded) return;
    final message = current.message;
    if (message == null) return;
    final target = message.pending ?? message.undoTo;
    if (target == null) return;
    await _apply(
      emit,
      target,
      message.source ??
          switch (message.kind) {
            MarkupMessageKind.categoryNotApplied =>
              MarkupChangeSource.messageApply,
            MarkupMessageKind.saveFailed
                when target.mode == MarkupMode.perCategory =>
              MarkupChangeSource.formApply,
            _ => MarkupChangeSource.chip,
          },
    );
  });

  void _onMessageClosed(
    MarkupMessageClosed event,
    Emitter<MarkupSheetState> emit,
  ) {
    final current = state;
    if (current is! MarkupSheetLoaded || current.message != event.message) {
      return;
    }
    emit(current.copyWith(message: null));
  }

  Future<void> _onFormApplied(
    MarkupFormApplied event,
    Emitter<MarkupSheetState> emit,
  ) => _inOrder(() async {
    _emitLoaded(emit, (loaded) => loaded.copyWith(formRequest: null));
    await _apply(emit, event.markup, MarkupChangeSource.formApply);
  });

  void _onFormDismissed(
    MarkupFormDismissed event,
    Emitter<MarkupSheetState> emit,
  ) {
    final unapplied = event.unapplied;
    final current = state;
    if (current is! MarkupSheetLoaded) return;
    final changed = unapplied == null
        ? <MarkupCategory>[]
        : current.markup.categoriesChangedBy(
            unapplied,
            kept: current.keptRates.perCategory,
          );
    final message =
        unapplied != null &&
            unapplied.mode == MarkupMode.perCategory &&
            changed.length == 1
        ? MarkupMessage(
            kind: MarkupMessageKind.categoryNotApplied,
            category: changed.first,
            rate: unapplied.perCategory[changed.first],
            pending: unapplied,
          )
        : null;
    emit(current.copyWith(formRequest: null, message: message));
  }

  /// Completes when the next [MarkupSheetLeft] has been fully handled: the
  /// rates of the visit were sent, had not changed, or could not be sent.
  @visibleForTesting
  Future<void> get leftHandled => _leftHandled.future;

  Future<void> _onLeft(MarkupSheetLeft event, Emitter<MarkupSheetState> emit) =>
      _inOrder(() async {
        final current = state;
        final markup = _savedMarkup;
        if (current is! MarkupSheetLoaded || markup == null) {
          _completeLeft();
          return;
        }
        final applied = markup.appliedRates;
        final before = _ratesBeforeVisit;
        _ratesBeforeVisit = null;
        if (before != null && before != applied) {
          _keptRates = current.keptRates.keeping(applied);
          emit(current.copyWith(keptRates: _keptRates));
        }
        unawaited(
          _keptRatesRepository
              .keepVisit(current.estimationId, applied)
              .whenComplete(_completeLeft),
        );
      });

  void _completeLeft() {
    _leftHandled.complete();
    _leftHandled = Completer<void>();
  }

  Future<void> _apply(
    Emitter<MarkupSheetState> emit,
    AppliedMarkup after,
    MarkupChangeSource source,
  ) async {
    final current = state;
    if (current is! MarkupSheetLoaded) return;
    final before = current.markup;
    if (before == after) return;
    _ratesBeforeVisit ??= before.appliedRates;
    await _keptRatesRepository.holdVisit(
      current.estimationId,
      before.appliedRates,
    );
    final saved = await _estimations.updateMarkupConfiguration(
      estimationId: current.estimationId,
      markupConfiguration: AppliedMarkupMapper.toConfiguration(after),
      projectId: current.projectId,
    );
    saved.fold(
      (_) => _emitLoaded(
        emit,
        (loaded) => loaded.copyWith(
          message: MarkupMessage(
            kind: MarkupMessageKind.saveFailed,
            pending: after,
            source: source,
          ),
        ),
      ),
      (estimate) => _emitLoaded(
        emit,
        (_) => _loadedFrom(estimate, _loadedLines).copyWith(
          message: MarkupMessageMapper.forChange(
            before: before,
            after: after,
            showMarkup: current.showMarkup,
            source: source,
            kept: current.keptRates.perCategory,
          ),
        ),
      ),
    );
  }

  void _openForm(Emitter<MarkupSheetState> emit, MarkupFormRequest request) =>
      _emitLoaded(
        emit,
        (loaded) => loaded.copyWith(
          formRequest: request.withKept(loaded.keptRates.perCategory),
          message: null,
        ),
      );

  void _emitLoaded(
    Emitter<MarkupSheetState> emit,
    MarkupSheetLoaded Function(MarkupSheetLoaded loaded) change,
  ) {
    final current = state;
    if (current is MarkupSheetLoaded) emit(change(current));
  }
}
