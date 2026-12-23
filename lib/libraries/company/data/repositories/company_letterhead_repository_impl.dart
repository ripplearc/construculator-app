import 'dart:async';

import 'package:construculator/libraries/company/data/data_source/interfaces/local_company_letterhead_data_source.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/domain/types/company_error_type.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// [CompanyLetterheadRepository] over the phone's own copy of the company.
class CompanyLetterheadRepositoryImpl implements CompanyLetterheadRepository {
  final LocalCompanyLetterheadDataSource _dataSource;

  /// Creates a repository that reads and writes through [_dataSource].
  CompanyLetterheadRepositoryImpl({required this._dataSource});

  static const _storageFailure = CompanyFailure(
    errorType: CompanyErrorType.unexpectedDatabaseError,
  );

  @override
  Stream<Either<Failure, String?>> watchName() =>
      _dataSource.watchName().distinct().transform(
        StreamTransformer.fromHandlers(
          handleData: (name, sink) => sink.add(Right(name)),
          handleError: (_, _, sink) => sink.add(const Left(_storageFailure)),
        ),
      );

  @override
  Future<Either<Failure, String?>> getName() async {
    try {
      return Right(await _dataSource.readName());
    } catch (_) {
      return const Left(_storageFailure);
    }
  }

  @override
  Future<Either<Failure, void>> saveName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return const Left(_storageFailure);
    try {
      final saved = await _dataSource.saveName(trimmed);
      return saved ? const Right(null) : const Left(_storageFailure);
    } catch (_) {
      return const Left(_storageFailure);
    }
  }
}
