import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/domain/usecases/save_company_name_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/undo_company_name_usecase.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'company_name_message_event.dart';
part 'company_name_message_state.dart';

/// Drives the message that follows a save of the company name, with its Undo
/// and Redo.
class CompanyNameMessageBloc
    extends Bloc<CompanyNameMessageEvent, CompanyNameMessageState> {
  final SaveCompanyNameUseCase _saveName;
  final UndoCompanyNameUseCase _undoName;

  /// Creates the bloc. It starts with no message.
  CompanyNameMessageBloc({required this._saveName, required this._undoName})
    : super(const CompanyNameMessageState()) {
    on<CompanyNameSaved>(
      (event, emit) => emit(
        CompanyNameMessageState(
          change: event.change,
          otherCount: event.change.otherCount,
          estimateWasSent: event.estimateWasSent,
          revision: state.revision + 1,
        ),
      ),
    );
    on<CompanyNameUndoRequested>(_onUndoRequested);
    on<CompanyNameRedoRequested>(_onRedoRequested);
    on<CompanyNameMessageClosed>((event, emit) {
      // The message also reports closed right after its link is tapped, so its
      // own close counts only for the showing it came from.
      final revision = event.revision;
      if (revision != null && (state.isBusy || revision != state.revision)) {
        return;
      }
      emit(CompanyNameMessageState(revision: state.revision));
    });
  }

  Future<void> _onUndoRequested(
    CompanyNameUndoRequested event,
    Emitter<CompanyNameMessageState> emit,
  ) async {
    final change = state.change;
    if (change == null || state.isUndone || state.isBusy) return;
    final busy = state.copyWith(isBusy: true);
    emit(busy);
    final result = await _undoName(change);
    // A newer save replaced the message while this one was being undone.
    if (state != busy) return;
    final count = result.getRightOrNull();
    emit(
      busy.copyWith(
        isBusy: false,
        isUndone: count != null,
        hasFailed: count == null,
        otherCount: count,
        revision: busy.revision + 1,
      ),
    );
  }

  Future<void> _onRedoRequested(
    CompanyNameRedoRequested event,
    Emitter<CompanyNameMessageState> emit,
  ) async {
    final change = state.change;
    if (change == null || !state.isUndone || state.isBusy) return;
    final busy = state.copyWith(isBusy: true);
    emit(busy);
    final result = await _saveName(
      estimateId: change.estimateId,
      name: change.name,
    );
    if (state != busy) return;
    final redone = result.getRightOrNull();
    emit(
      redone == null
          ? busy.copyWith(
              isBusy: false,
              hasFailed: true,
              revision: busy.revision + 1,
            )
          : CompanyNameMessageState(
              change: redone,
              otherCount: redone.changedOtherCount,
              estimateWasSent: state.estimateWasSent,
              revision: busy.revision + 1,
            ),
    );
  }
}
