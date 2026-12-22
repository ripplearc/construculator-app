import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:equatable/equatable.dart';

/// A row of the phone's `project_contacts` table.
class ProjectContactDto extends Equatable {
  /// The id of the row.
  final String id;

  /// The project the contact belongs to.
  final String projectId;

  /// The name of the person.
  final String name;

  /// The role of the person, or null when not given.
  final String? role;

  /// The email address of the person.
  final String email;

  /// Creates a [ProjectContactDto].
  const ProjectContactDto({
    required this.id,
    required this.projectId,
    required this.name,
    required this.email,
    this.role,
  });

  /// Reads a row. A blank role is read as none, because a row written by
  /// another client can hold an empty string.
  factory ProjectContactDto.fromRow(Map<String, dynamic> row) {
    final role = row[DatabaseConstants.roleColumn] as String?;
    return ProjectContactDto(
      id: row[DatabaseConstants.idColumn] as String,
      projectId: row[DatabaseConstants.projectIdColumn] as String,
      name: row[DatabaseConstants.nameColumn] as String,
      email: row[DatabaseConstants.emailColumn] as String,
      role: role == null || role.isEmpty ? null : role,
    );
  }

  /// The contact this row holds.
  ProjectContact toDomain() => ProjectContact(
    id: id,
    projectId: projectId,
    name: name,
    email: email,
    role: role,
  );

  @override
  List<Object?> get props => [id, projectId, name, role, email];
}
