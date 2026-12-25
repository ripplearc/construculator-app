// coverage:ignore-file
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact_role.dart';

/// The contacts of a project.
///
/// Both reads and writes use the phone's own copy, so they need no signal. A
/// failure is a [ProjectContactFailure].
abstract class ProjectContactRepository {
  /// Emits the contacts of [projectId] in the order of
  /// `ProjectContactNameComparator`, A to Z by name with case and accents
  /// ignored, and again each time they change.
  Stream<Either<Failure, List<ProjectContact>>> watchContacts(String projectId);

  /// Adds a contact to [projectId] and returns it.
  ///
  /// The spaces at the ends of [name], [otherRole] and [email] are removed.
  /// A blank [otherRole] is stored as none, and it is kept only when [role] is
  /// [ProjectContactRole.other]. Nothing is added when the email, compared as
  /// `ProjectContactValidator.emailKey` does, already belongs to a contact of
  /// the project; the failure then names that contact.
  Future<Either<Failure, ProjectContact>> addContact({
    required String projectId,
    required String name,
    required String email,
    ProjectContactRole? role,
    String? otherRole,
  });
}
