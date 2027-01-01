import 'package:construculator/libraries/project/domain/entities/project_contact_role.dart';
import 'package:equatable/equatable.dart';

/// A person on a project that its estimates can be prepared for or sent to.
///
/// A contact belongs to the project, so it shows on every estimate of that
/// project. One email on one project is one contact.
class ProjectContact extends Equatable {
  /// The longest [name] in visible characters.
  static const int maxNameLength = 60;

  /// The longest [otherRole] in visible characters.
  static const int maxRoleLength = 40;

  /// The longest [email] in visible characters.
  static const int maxEmailLength = 254;

  /// The id of the contact.
  final String id;

  /// The project the contact belongs to.
  final String projectId;

  /// The name of the person.
  final String name;

  /// What the person does on the project, or null when not given.
  final ProjectContactRole? role;

  /// The person's own words for the role. Only a contact whose [role] is
  /// [ProjectContactRole.other] has them, and they are optional there too.
  final String? otherRole;

  /// The address an estimate is sent to.
  final String email;

  /// Creates a [ProjectContact].
  const ProjectContact({
    required this.id,
    required this.projectId,
    required this.name,
    required this.email,
    this.role,
    this.otherRole,
  });

  @override
  List<Object?> get props => [id, projectId, name, role, otherRole, email];
}
