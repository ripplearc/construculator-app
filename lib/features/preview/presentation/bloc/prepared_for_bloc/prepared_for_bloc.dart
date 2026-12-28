import 'package:characters/characters.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact_role.dart';
import 'package:construculator/libraries/project/domain/repositories/project_contact_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'prepared_for_event.dart';
part 'prepared_for_state.dart';

/// Drives the sheet that picks the name printed under Prepared for.
///
/// The estimate keeps the name itself and not the contact, so the first contact
/// with that name is marked, and only that one.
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
          : state.copyWith(saveFailed: true, failedName: name),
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
    final marked = contacts.indexWhere(
      (contact) => contact.name == currentName,
    );
    return [
      for (final (index, contact) in contacts.indexed)
        PreparedForRow(
          contactId: contact.id,
          name: contact.name,
          initials: _initials(contact.name),
          role: contact.role,
          otherRole: contact.otherRole,
          email: (counts[contact.name.toLowerCase()] ?? 0) > 1
              ? contact.email
              : '',
          selected: index == marked,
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
