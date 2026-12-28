import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/domain/entities/named_estimate_entity.dart';
import 'package:construculator/features/preview/domain/usecases/get_other_draft_estimates_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/save_company_name_usecase.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'company_name_event.dart';
part 'company_name_state.dart';

/// Drives the sheet that sets the company name printed on documents.
///
/// Save is offered once the field holds a name that is not blank and differs
/// from the saved one. Spaces at the ends do not count. The sheet also lists
/// the other draft estimates that get the name.
class CompanyNameBloc extends Bloc<CompanyNameEvent, CompanyNameState> {
  final SaveCompanyNameUseCase _saveName;
  final GetOtherDraftEstimatesUseCase _getOtherDrafts;
  String _estimateId = '';

  /// Creates the bloc.
  CompanyNameBloc({required this._saveName, required this._getOtherDrafts})
    : super(const CompanyNameState()) {
    on<CompanyNameStarted>(_onStarted);
    on<CompanyNameChanged>(
      (event, emit) => emit(
        state.copyWith(
          text: event.text,
          status: state.status == CompanyNameStatus.saving
              ? CompanyNameStatus.saving
              : CompanyNameStatus.editing,
        ),
      ),
    );
    on<CompanyNameSaveRequested>(_onSaveRequested);
  }

  Future<void> _onStarted(
    CompanyNameStarted event,
    Emitter<CompanyNameState> emit,
  ) async {
    _estimateId = event.estimateId;
    final savedName = event.savedName ?? '';
    emit(CompanyNameState(savedName: savedName, text: savedName));
    final drafts = await _getOtherDrafts(event.estimateId);
    // The list only tells the user where the name will go, so a failed read
    // shows none. The data source has logged it, and Save reads again.
    final list = drafts.getRightOrNull();
    if (list != null) emit(state.copyWith(drafts: list));
  }

  Future<void> _onSaveRequested(
    CompanyNameSaveRequested event,
    Emitter<CompanyNameState> emit,
  ) async {
    if (!state.canSave) return;
    final text = state.text;
    emit(state.copyWith(status: CompanyNameStatus.saving));
    final result = await _saveName(estimateId: _estimateId, name: text);
    final change = result.getRightOrNull();
    if (change == null) {
      emit(state.copyWith(status: CompanyNameStatus.failed));
      return;
    }
    // Text typed during the save is not written yet, so the sheet stays open.
    emit(
      state.copyWith(
        savedName: change.name,
        change: change,
        status: state.text.trim() == change.name
            ? CompanyNameStatus.saved
            : CompanyNameStatus.editing,
      ),
    );
  }
}
