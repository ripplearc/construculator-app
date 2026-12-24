import 'dart:async';

import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// A [CompanyLetterheadRepository] held in memory.
class FakeCompanyLetterheadRepository implements CompanyLetterheadRepository {
  /// What [getName] answers.
  Either<Failure, String?> result = const Right(null);

  /// While set, [getName] waits for it to complete.
  Completer<void>? hold;

  @override
  Future<Either<Failure, String?>> getName() async {
    await hold?.future;
    return result;
  }
}
