import 'dart:async';

import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantities_note_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/mappers/preview_document_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/preview_send_status_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/quantities_note_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/domain/repositories/quantity_lines_repository.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_opening_detail_level_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/save_detail_level_usecase.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rxdart/rxdart.dart';

part 'preview_event.dart';
part 'preview_state.dart';

/// Builds the document the Preview page shows and keeps it current while the
/// estimate changes.
///
/// The cost lines, the quantity lines and the last send are read once when the
/// page opens, at every level, so a failed read fails the page. The estimate
/// is followed, so a change to the markup or the markup switch shows at once,
/// while a change to a quantity shows after the page is opened again.
///
/// The page opens at the level [GetOpeningDetailLevelUseCase] picks, and a tap
/// on the switch shows the new level before it is saved. The opening level is
/// read once, and the estimates stay in order while it is read. A second
/// start, such as a retry, replaces the watch of the first, and taps on the
/// switch are saved one after the other.
class PreviewBloc extends Bloc<PreviewEvent, PreviewState> {
  final CostEstimationRepository _estimates;
  final MarkupLinesRepository _markupLines;
  final QuantityLinesRepository _quantityLines;
  final SentEstimateRepository _sentEstimates;
  final GetOpeningDetailLevelUseCase _getOpeningLevel;
  final SaveDetailLevelUseCase _saveLevel;
  final MarkupChargeCalculator _calculator;
  final PreviewDocumentMapper _documentMapper;
  final QuantitiesNoteMapper _quantitiesNoteMapper;
  final PreviewSendStatusMapper _sendStatusMapper;
  final Clock _clock;

  List<MarkupLine> _lines = const [];
  List<QuantityLine> _costQuantityLines = const [];
  SentEstimateSnapshot? _sent;
  CostEstimate? _estimate;
  EstimateDetailLevel? _level;
  Completer<void> _tapHandled = Completer<void>();

  /// Creates the bloc.
  PreviewBloc({
    required this._estimates,
    required this._markupLines,
    required this._quantityLines,
    required this._sentEstimates,
    required this._getOpeningLevel,
    required this._saveLevel,
    required this._calculator,
    required this._documentMapper,
    required this._quantitiesNoteMapper,
    required this._sendStatusMapper,
    required this._clock,
  }) : super(const PreviewLoading()) {
    on<PreviewStarted>(
      _onStarted,
      transformer: (events, mapper) => events.switchMap(mapper),
    );
    on<PreviewDetailLevelSelected>(
      _onLevelSelected,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
  }

  Future<void> _onStarted(
    PreviewStarted event,
    Emitter<PreviewState> emit,
  ) async {
    _estimate = null;
    emit(const PreviewLoading());
    final lines = await _markupLines.getMarkupLines(event.estimateId);
    final quantityLines = await _quantityLines.getQuantityLines(
      event.estimateId,
    );
    final sent = await _sentEstimates.getLastSentSnapshot(event.estimateId);
    final failure =
        lines.getLeftOrNull() ??
        quantityLines.getLeftOrNull() ??
        sent.getLeftOrNull();
    if (failure != null) {
      emit(PreviewFailure(failure));
      return;
    }
    _lines = lines.getRightOrNull() ?? const [];
    _costQuantityLines = quantityLines.getRightOrNull() ?? const [];
    _sent = sent.getRightOrNull();
    await emit.onEach(
      _estimates.watchEstimation(event.estimateId).asyncMap(_withLevel),
      onData: (opened) {
        final (result, level) = opened;
        final estimate = result.getRightOrNull();
        if (estimate == null || level == null) {
          _estimate = null;
          emit(PreviewFailure(result.getLeftOrNull() ?? UnexpectedFailure()));
          return;
        }
        _estimate = estimate;
        emit(_loaded(estimate, level));
      },
      // The repository maps stream errors to Left, so this only guards a
      // repository that breaks that contract.
      onError: (_, _) => emit(PreviewFailure(UnexpectedFailure())),
    );
  }

  Future<(Either<Failure, CostEstimate>, EstimateDetailLevel?)> _withLevel(
    Either<Failure, CostEstimate> result,
  ) async {
    final estimate = result.getRightOrNull();
    if (estimate == null) return (result, null);
    final level =
        _level ?? await _getOpeningLevel.execute(estimate.detailLevel);
    _level = level;
    return (result, level);
  }

  /// Completes when the next level tap has been fully handled, whether it
  /// was saved, ignored or failed.
  @visibleForTesting
  Future<void> get levelTapHandled => _tapHandled.future;

  Future<void> _onLevelSelected(
    PreviewDetailLevelSelected event,
    Emitter<PreviewState> emit,
  ) async {
    try {
      await _showAndSaveLevel(event, emit);
    } finally {
      _tapHandled.complete();
      _tapHandled = Completer<void>();
    }
  }

  Future<void> _showAndSaveLevel(
    PreviewDetailLevelSelected event,
    Emitter<PreviewState> emit,
  ) async {
    final estimate = _estimate;
    if (estimate == null) return;
    _level = event.level;
    emit(_loaded(estimate, event.level));
    final saved = await _saveLevel.execute(
      estimate: estimate,
      level: event.level,
    );
    final failure = saved.getLeftOrNull();
    final current = _estimate;
    if (failure != null && current != null) {
      emit(_loaded(current, _level ?? event.level, levelSaveFailure: failure));
    }
  }

  PreviewLoaded _loaded(
    CostEstimate estimate,
    EstimateDetailLevel level, {
    Failure? levelSaveFailure,
  }) {
    // TODO: [CA-1613] Read the company name and the name under Prepared for. https://ripplearc.youtrack.cloud/issue/CA-1613
    // TODO: [CA-1614] Read the scope of work and the terms. https://ripplearc.youtrack.cloud/issue/CA-1614
    final content = PreviewContent(
      estimateName: estimate.estimateName,
      lines: _lines,
      quantityLines: _costQuantityLines,
      markupConfiguration: estimate.markupConfiguration,
      showMarkup: estimate.showMarkup,
      detailLevel: level,
    );
    final charge = _calculator.calculate(
      lines: _lines,
      configuration: estimate.markupConfiguration,
    );
    return PreviewLoaded(
      level: level,
      document: _documentMapper.map(
        content: content,
        charge: charge,
        sent: _sent,
      ),
      sendStatus: _sendStatusMapper.map(
        sent: _sent,
        content: content,
        now: _clock.now(),
      ),
      quantitiesNote: level == EstimateDetailLevel.quantities
          ? _quantitiesNoteMapper.map(estimate.markupConfiguration)
          : null,
      levelSaveFailure: levelSaveFailure,
    );
  }
}
