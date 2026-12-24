import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'company_name_event.dart';
part 'company_name_state.dart';

/// Drives the sheet that sets the company name printed on documents.
///
/// Save is offered once the field holds a name that is not blank and differs
/// from the saved one. Spaces at the ends do not count.
class CompanyNameBloc extends Bloc<CompanyNameEvent, CompanyNameState> {
  final CompanyLetterheadRepository _companyLetterhead;

  /// Creates the bloc.
  CompanyNameBloc({required this._companyLetterhead})
    : super(const CompanyNameState()) {
    on<CompanyNameStarted>(
      (event, emit) => emit(
        CompanyNameState(
          savedName: event.savedName ?? '',
          text: event.savedName ?? '',
        ),
      ),
    );
    on<CompanyNameChanged>(
      (event, emit) => emit(
        CompanyNameState(
          savedName: state.savedName,
          text: event.text,
          status: state.status == CompanyNameStatus.saving
              ? CompanyNameStatus.saving
              : CompanyNameStatus.editing,
        ),
      ),
    );
    on<CompanyNameSaveRequested>(_onSaveRequested);
  }

  Future<void> _onSaveRequested(
    CompanyNameSaveRequested event,
    Emitter<CompanyNameState> emit,
  ) async {
    if (!state.canSave) return;
    final savedName = state.savedName;
    final text = state.text;
    emit(
      CompanyNameState(
        savedName: savedName,
        text: text,
        status: CompanyNameStatus.saving,
      ),
    );
    final result = await _companyLetterhead.saveName(text);
    if (result.isLeft()) {
      emit(
        CompanyNameState(
          savedName: savedName,
          text: state.text,
          status: CompanyNameStatus.failed,
        ),
      );
      return;
    }
    // Text typed during the save is not written yet, so the sheet stays open.
    final written = text.trim();
    emit(
      CompanyNameState(
        savedName: written,
        text: state.text,
        status: state.text.trim() == written
            ? CompanyNameStatus.saved
            : CompanyNameStatus.editing,
      ),
    );
  }
}
