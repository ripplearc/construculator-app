import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/repositories/project_contact_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter_bloc/flutter_bloc.dart';

part 'prepared_for_event.dart';
part 'prepared_for_state.dart';

/// Drives the sheet that picks the name printed under Prepared for.
///
/// The estimate keeps the name itself, so the row of every contact with that
/// name is marked.
class PreparedForBloc extends Bloc<PreparedForEvent, PreparedForState> {
  final ProjectContactRepository _contacts;
  final CostEstimationRepository _estimates;

  String _projectId = '';
  String _estimateId = '';

  /// Creates the bloc.
  PreparedForBloc({required this._contacts, required this._estimates})
    : super(const PreparedForState()) {
    on<PreparedForStarted>(_onStarted);
    on<PreparedForNamePicked>(_onNamePicked);
    on<PreparedForNameRemoved>((_, emit) => _save(null, emit));
  }

  Future<void> _onStarted(
    PreparedForStarted event,
    Emitter<PreparedForState> emit,
  ) async {
    _projectId = event.projectId;
    _estimateId = event.estimateId;
    emit(PreparedForState(currentName: event.currentName));
    await emit.onEach(
      _contacts.watchContacts(event.projectId),
      onData: (result) => result.fold(
        (_) => emit(state.copyWith(loadFailed: true)),
        (contacts) => emit(
          state.copyWith(
            rows: _rows(contacts, state.currentName),
            loadFailed: false,
          ),
        ),
      ),
    );
  }

  Future<void> _onNamePicked(
    PreparedForNamePicked event,
    Emitter<PreparedForState> emit,
  ) async {
    if (event.name == state.currentName) {
      emit(state.copyWith(done: true));
      return;
    }
    await _save(event.name, emit);
  }

  Future<void> _save(String? name, Emitter<PreparedForState> emit) async {
    emit(state.copyWith(saveFailed: false));
    final result = await _estimates.updatePreparedForName(
      estimationId: _estimateId,
      name: name,
      projectId: _projectId,
    );
    emit(
      result.isRight()
          ? state.copyWith(done: true)
          : state.copyWith(saveFailed: true),
    );
  }

  List<PreparedForRow> _rows(
    List<ProjectContact> contacts,
    String? currentName,
  ) {
    final counts = <String, int>{};
    for (final contact in contacts) {
      final key = contact.name.toLowerCase();
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return [
      for (final contact in contacts)
        PreparedForRow(
          contactId: contact.id,
          name: contact.name,
          initials: _initials(contact.name),
          detail: [
            ?contact.role,
            if ((counts[contact.name.toLowerCase()] ?? 0) > 1) contact.email,
          ].join(' · '),
          selected: contact.name == currentName,
        ),
    ];
  }

  static final RegExp _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

  String _initials(String name) => name
      .split(RegExp(r'\s+'))
      .map(
        (word) => word.characters
            .where((character) => _letterOrDigit.hasMatch(character))
            .take(1)
            .toString(),
      )
      .where((initial) => initial.isNotEmpty)
      .take(2)
      .join()
      .toUpperCase();
}
