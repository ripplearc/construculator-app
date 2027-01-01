import 'package:powersync/powersync.dart' show uuid;

/// The id of a project contact, worked out from its project and its email.
///
/// Every phone gives the contact with one email on one project the same id, so
/// two phones that add the same person with no signal end with one row on the
/// server. The upload received last gives its name, and its role when it has
/// one. An upload with no role keeps the saved role. The database
/// works out the same id (`project_contact_id`) and refuses an insert with
/// another one, so the two formulas and their examples change together.
// TODO: [CA-1177] an edit that changes a contact's email keeps the id, so adding the old email again would overwrite the edited contact; settle that with Edit contact.
// https://ripplearc.youtrack.cloud/issue/CA-1177
abstract final class ProjectContactId {
  static const _namespace = '3f6c1f0e-6a0b-4f43-9d0e-9f2a5f4b7c11';

  /// The id of the contact of [projectId] whose email compares as [emailKey].
  static String of({required String projectId, required String emailKey}) =>
      uuid.v5(_namespace, '${projectId.toLowerCase()}|$emailKey');
}
