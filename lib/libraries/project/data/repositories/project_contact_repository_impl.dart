import 'dart:async';

import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/powersync/models/project_contact_id.dart';
import 'package:construculator/libraries/project/data/data_source/interfaces/local_project_contact_data_source.dart';
import 'package:construculator/libraries/project/data/models/project_contact_dto.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/project_contact_error_type.dart';
import 'package:construculator/libraries/project/domain/repositories/project_contact_repository.dart';
import 'package:construculator/libraries/project/domain/validators/project_contact_validator.dart';

/// [ProjectContactRepository] over the phone's own copy of the contacts.
class ProjectContactRepositoryImpl implements ProjectContactRepository {
  final LocalProjectContactDataSource _dataSource;

  /// Creates a repository that reads and writes through [_dataSource].
  ProjectContactRepositoryImpl({required this._dataSource});

  @override
  Stream<Either<Failure, List<ProjectContact>>> watchContacts(
    String projectId,
  ) {
    return _dataSource
        .watchContactsByProjectId(projectId)
        .transform(
          StreamTransformer.fromHandlers(
            handleData: (rows, sink) => sink.add(Right(_sorted(rows))),
            handleError: (_, _, sink) => sink.add(Left(_storageFailure)),
          ),
        );
  }

  @override
  Future<Either<Failure, ProjectContact>> addContact({
    required String projectId,
    required String name,
    required String email,
    String? role,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = email.trim();
    final trimmedRole = role?.trim();
    final storedRole = trimmedRole == null || trimmedRole.isEmpty
        ? null
        : trimmedRole;
    final brokenRule = ProjectContactValidator.validate(
      name: trimmedName,
      email: trimmedEmail,
      role: storedRole,
    );
    if (brokenRule != null) {
      return Left(ProjectContactFailure(errorType: brokenRule));
    }

    final emailKey = ProjectContactValidator.emailKey(trimmedEmail);
    final contact = ProjectContactDto(
      id: ProjectContactId.of(projectId: projectId, emailKey: emailKey),
      projectId: projectId,
      name: trimmedName,
      email: trimmedEmail,
      role: storedRole,
    );

    try {
      final taken = await _contactWithEmail(projectId, emailKey);
      if (taken != null) return Left(_emailTaken(taken));
      try {
        await _dataSource.insertContact(contact);
      } catch (_) {
        final addedMeanwhile = await _contactWithEmail(projectId, emailKey);
        if (addedMeanwhile == null) rethrow;
        return Left(_emailTaken(addedMeanwhile));
      }
      return Right(contact.toDomain());
    } catch (_) {
      return Left(_storageFailure);
    }
  }

  static const _storageFailure = ProjectContactFailure(
    errorType: ProjectContactErrorType.storageError,
  );

  ProjectContactFailure _emailTaken(ProjectContactDto contact) =>
      ProjectContactFailure(
        errorType: ProjectContactErrorType.emailTaken,
        takenByName: contact.name,
      );

  Future<ProjectContactDto?> _contactWithEmail(
    String projectId,
    String emailKey,
  ) async {
    final contacts = await _dataSource.loadContactsByProjectId(projectId);
    return contacts
        .where(
          (contact) =>
              ProjectContactValidator.emailKey(contact.email) == emailKey,
        )
        .firstOrNull;
  }

  List<ProjectContact> _sorted(List<ProjectContactDto> rows) {
    final contacts = rows.map((row) => row.toDomain()).toList();
    return contacts..sort(_byNameThenEmail);
  }

  int _byNameThenEmail(ProjectContact a, ProjectContact b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0
        ? byName
        : a.email.toLowerCase().compareTo(b.email.toLowerCase());
  }
}
