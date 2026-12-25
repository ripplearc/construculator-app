import 'package:equatable/equatable.dart';

/// A person on a project that its estimates can be prepared for or sent to.
///
/// A contact belongs to the project, so it shows on every estimate of that
/// project. One email on one project is one contact.
class ProjectContact extends Equatable {
  /// The longest [name] in visible characters.
  static const int maxNameLength = 60;

  /// The longest [role] in visible characters.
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
  final String? role;

  /// The address an estimate is sent to.
  final String email;

  /// Creates a [ProjectContact].
  const ProjectContact({
    required this.id,
    required this.projectId,
    required this.name,
    required this.email,
    this.role,
  });

  @override
  List<Object?> get props => [id, projectId, name, role, email];
}
