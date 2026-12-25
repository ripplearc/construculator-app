// coverage:ignore-file
import 'package:construculator/libraries/project/data/models/project_contact_dto.dart';

/// The project contacts in the phone's own database.
abstract class LocalProjectContactDataSource {
  /// Emits the contacts of [projectId] the phone holds, in no set order, and
  /// again each time they change.
  Stream<List<ProjectContactDto>> watchContactsByProjectId(String projectId);

  /// The contacts of [projectId] the phone holds, in no set order.
  Future<List<ProjectContactDto>> loadContactsByProjectId(String projectId);

  /// Writes [contact] to the phone, to be uploaded when the phone can.
  ///
  /// Throws when a row with the same id exists.
  Future<void> insertContact(ProjectContactDto contact);
}
