import 'dart:async';
import 'dart:io';

import 'package:construculator/libraries/auth/domain/entities/user_profile_entity.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/global_search/domain/search_error_type.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/owner/data/data_source/interfaces/owner_data_source.dart';
import 'package:construculator/libraries/owner/domain/repositories/owner_repository.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/remote_failure_classifier.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Supabase-backed implementation of [OwnerRepository].
///
/// Delegates all operations to [OwnerDataSource] and maps any thrown
/// exceptions to typed [Failure] values so callers never have to catch.
/// Owners are consumed by search filter UIs, so errors are mapped to
/// [SearchFailure] with a [SearchErrorType] consistent with the rest of
/// the search domain.
class OwnerRepositoryImpl implements OwnerRepository {
  final OwnerDataSource _dataSource;
  static final _logger = AppLogger().tag('OwnerRepositoryImpl');

  /// Creates an [OwnerRepositoryImpl].
  OwnerRepositoryImpl({required this._dataSource});

  Failure _handleError(Object error, StackTrace stackTrace, String operation) {
    if (error is TimeoutException) {
      _logger.warning(
        'Timeout error $operation: '
        'duration=${error.duration}',
      );
      return SearchFailure(errorType: SearchErrorType.timeoutError);
    }

    if (error is SocketException) {
      _logger.warning(
        'Connection error $operation: '
        '${error.runtimeType}',
      );
      return SearchFailure(errorType: SearchErrorType.connectionError);
    }

    if (error is TypeError) {
      _logger.error(
        'Parsing error $operation: ${error.runtimeType}',
        error,
        stackTrace,
      );
      return SearchFailure(errorType: SearchErrorType.parsingError);
    }

    if (error is supabase.PostgrestException) {
      final postgresErrorCode = PostgresErrorCode.fromCode(error.code);

      if (postgresErrorCode == PostgresErrorCode.connectionFailure ||
          postgresErrorCode == PostgresErrorCode.unableToConnect ||
          postgresErrorCode == PostgresErrorCode.connectionDoesNotExist) {
        // Transient connection failures are expected; log as a breadcrumb
        // (warning) rather than an error to avoid burning Sentry quota,
        // consistent with the timeout/socket branches above.
        _logger.warning(
          'PostgreSQL connection error $operation: '
          'code=${error.code}',
          error,
        );
        return SearchFailure(errorType: SearchErrorType.connectionError);
      }

      _logger.remoteFailure(
        'Unexpected PostgreSQL error $operation: '
        'code=${error.code}',
        error,
        stackTrace,
      );
      return SearchFailure(errorType: SearchErrorType.unexpectedDatabaseError);
    }

    _logger.remoteFailure(
      'Unexpected error $operation: ${error.runtimeType}',
      error,
      stackTrace,
    );
    return UnexpectedFailure();
  }

  @override
  Future<Either<Failure, List<UserProfile>>> getOwners() async {
    try {
      _logger.debug('Fetching owners');
      final dtos = await _dataSource.fetchOwners();
      return Right(dtos.map((dto) => dto.toDomain()).toList());
    } catch (error, stackTrace) {
      return Left(_handleError(error, stackTrace, 'fetching owners'));
    }
  }
}
