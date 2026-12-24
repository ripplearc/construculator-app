import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/repositories/project_contact_repository.dart';

/// A [ProjectContactRepository] that answers with a fixed result.
class FakeProjectContactRepository implements ProjectContactRepository {
  /// What [watchContacts] emits.
  Either<Failure, List<ProjectContact>> contacts = const Right([]);

  /// The project ids passed to [watchContacts], in call order.
  final List<String> watchedProjectIds = [];

  @override
  Stream<Either<Failure, List<ProjectContact>>> watchContacts(
    String projectId,
  ) {
    watchedProjectIds.add(projectId);
    return Stream.value(contacts);
  }

  @override
  Future<Either<Failure, ProjectContact>> addContact({
    required String projectId,
    required String name,
    required String email,
    String? role,
  }) => throw UnimplementedError();
}
