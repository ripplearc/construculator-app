import 'package:construculator/features/preview/data/data_source/interfaces/local_company_name_data_source.dart';
import 'package:construculator/features/preview/domain/entities/named_estimate_entity.dart';
import 'package:construculator/features/preview/domain/repositories/company_name_repository.dart';
import 'package:construculator/libraries/company/domain/types/company_error_type.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';

/// [CompanyNameRepository] over the phone's own copy of the data.
class CompanyNameRepositoryImpl implements CompanyNameRepository {
  final LocalCompanyNameDataSource _dataSource;
  final SupabaseWrapper _supabaseWrapper;

  /// Creates a repository. [_supabaseWrapper] only says who is signed in,
  /// which needs no signal.
  CompanyNameRepositoryImpl({
    required this._dataSource,
    required this._supabaseWrapper,
  });

  static const _failure = CompanyFailure(
    errorType: CompanyErrorType.unexpectedDatabaseError,
  );

  @override
  Future<Either<Failure, List<NamedEstimate>>> getEstimates(
    String estimateId,
  ) async {
    final userId = _supabaseWrapper.getInternalUserId();
    if (userId == null) return const Left(_failure);
    try {
      final rows = await _dataSource.readEstimates(
        estimateId: estimateId,
        creatorUserId: userId,
      );
      final sorted = [...rows]
        ..sort((a, b) => _changedAt(b).compareTo(_changedAt(a)));
      return Right([
        for (final row in sorted)
          NamedEstimate(
            id: row[DatabaseConstants.idColumn] as String,
            estimateName:
                row[DatabaseConstants.estimateNameColumn] as String? ?? '',
            preparedForName:
                row[DatabaseConstants.preparedForNameColumn] as String?,
            companyName: row[DatabaseConstants.companyNameColumn] as String?,
          ),
      ]);
    } catch (_) {
      return const Left(_failure);
    }
  }

  @override
  Future<Either<Failure, void>> saveNames({
    required Map<String, String?> estimateNames,
    required bool writeAccountName,
    String? accountName,
  }) async {
    try {
      final saved = await _dataSource.writeNames(
        estimateNames: estimateNames,
        writeAccountName: writeAccountName,
        accountName: accountName,
      );
      return saved ? const Right(null) : const Left(_failure);
    } catch (_) {
      return const Left(_failure);
    }
  }

  // Server and phone write timestamps differently, so they are compared as
  // times and not as text.
  DateTime _changedAt(Map<String, dynamic> row) =>
      DateTime.tryParse(
        row[DatabaseConstants.updatedAtColumn] as String? ?? '',
      ) ??
      DateTime.utc(0);
}
