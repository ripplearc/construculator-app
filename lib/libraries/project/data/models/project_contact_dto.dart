import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact_role.dart';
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

  /// The stored code of the person's role, or null when not given.
  final String? role;

  /// The person's own words for the role, or null when not given.
  final String? otherRole;

  /// The email address of the person.
  final String email;

  /// Creates a [ProjectContactDto].
  const ProjectContactDto({
    required this.id,
    required this.projectId,
    required this.name,
    required this.email,
    this.role,
    this.otherRole,
  });

  /// Reads a row. A blank role or role words are read as none, because a row
  /// written by another client can hold an empty string. A role code the app
  /// does not list is read as it is.
  factory ProjectContactDto.fromRow(Map<String, dynamic> row) {
    final role = row[DatabaseConstants.roleColumn] as String?;
    final otherRole = row[DatabaseConstants.otherRoleColumn] as String?;
    return ProjectContactDto(
      id: row[DatabaseConstants.idColumn] as String,
      projectId: row[DatabaseConstants.projectIdColumn] as String,
      name: row[DatabaseConstants.nameColumn] as String,
      email: row[DatabaseConstants.emailColumn] as String,
      role: role == null || role.isEmpty ? null : role,
      otherRole: otherRole == null || otherRole.isEmpty ? null : otherRole,
    );
  }

  /// The contact this row holds.
  ProjectContact toDomain() => ProjectContact(
    id: id,
    projectId: projectId,
    name: name,
    email: email,
    role: switch (role) {
      null => null,
      final code => ProjectContactRole(code),
    },
    otherRole: otherRole,
  );

  @override
  List<Object?> get props => [id, projectId, name, role, otherRole, email];
}
