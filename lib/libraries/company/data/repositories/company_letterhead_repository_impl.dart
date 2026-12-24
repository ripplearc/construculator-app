import 'package:construculator/libraries/company/data/data_source/interfaces/local_company_letterhead_data_source.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/domain/types/company_error_type.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// [CompanyLetterheadRepository] over the phone's own copy of the company.
class CompanyLetterheadRepositoryImpl implements CompanyLetterheadRepository {
  final LocalCompanyLetterheadDataSource _dataSource;

  /// Creates a repository that reads through [_dataSource].
  CompanyLetterheadRepositoryImpl({required this._dataSource});

  static const _storageFailure = CompanyFailure(
    errorType: CompanyErrorType.unexpectedDatabaseError,
  );

  @override
  Future<Either<Failure, String?>> getName() async {
    try {
      return Right(await _dataSource.readName());
    } catch (_) {
      return const Left(_storageFailure);
    }
  }
}
