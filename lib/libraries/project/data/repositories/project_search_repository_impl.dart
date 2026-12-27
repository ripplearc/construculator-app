import 'dart:async';
import 'dart:io';

import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/global_search/domain/search_error_type.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/project/data/data_source/interfaces/project_search_data_source.dart';
import 'package:construculator/libraries/project/domain/entities/project_entity.dart';
import 'package:construculator/libraries/project/domain/repositories/project_search_repository.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/remote_failure_classifier.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Supabase-backed implementation of [ProjectSearchRepository].
///
/// Delegates all operations to [ProjectSearchDataSource] and maps any thrown
/// exceptions to typed [Failure] values so callers never have to catch.
class ProjectSearchRepositoryImpl implements ProjectSearchRepository {
  final ProjectSearchDataSource _dataSource;
  static final _logger = AppLogger().tag('ProjectSearchRepositoryImpl');

  /// Creates a [ProjectSearchRepositoryImpl] with the given [_dataSource].
  ProjectSearchRepositoryImpl({required this._dataSource});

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

      if (postgresErrorCode == PostgresErrorCode.noDataFound) {
        _logger.warning(
          'No data found $operation: '
          'code=${error.code}',
          error,
        );
        return SearchFailure(errorType: SearchErrorType.notFoundError);
      }

      if (postgresErrorCode == PostgresErrorCode.connectionFailure ||
          postgresErrorCode == PostgresErrorCode.unableToConnect ||
          postgresErrorCode == PostgresErrorCode.connectionDoesNotExist) {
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
  Future<Either<Failure, List<Project>>> searchProjects({
    required String userId,
    required String query,
    DateTime? filterByDateFrom,
    DateTime? filterByDateTo,
    String? filterByTag,
    List<String>? filterByOwners,
  }) async {
    if (query.trim().isEmpty || userId.trim().isEmpty) {
      return Right([]);
    }

    try {
      _logger.debug('Searching projects for query: $query');
      final dtos = await _dataSource.fetchProjectsBySearchQuery(
        userId: userId,
        query: query,
        filterByDateFrom: filterByDateFrom,
        filterByDateTo: filterByDateTo,
        filterByTag: filterByTag,
        filterByOwners: filterByOwners,
      );
      _logger.debug('Search completed: ${dtos.length} projects found');
      return Right(dtos.map((dto) => dto.toDomain()).toList());
    } catch (e, stackTrace) {
      return Left(_handleError(e, stackTrace, 'searching projects'));
    }
  }

  @override
  Future<Either<Failure, void>> saveRecentProjectSearch({
    required String userId,
    required String searchTerm,
    bool hasResults = false,
  }) async {
    if (userId.trim().isEmpty || searchTerm.trim().isEmpty) {
      return const Right(null);
    }

    try {
      _logger.debug(
        'Saving recent project search: $searchTerm, hasResults: $hasResults',
      );
      await _dataSource.saveRecentProjectSearch(
        userId: userId,
        searchTerm: searchTerm,
        hasResults: hasResults,
      );
      return const Right(null);
    } catch (e, stackTrace) {
      return Left(_handleError(e, stackTrace, 'saving recent project search'));
    }
  }

  @override
  Future<Either<Failure, List<String>>> getRecentProjectSearches({
    required String userId,
  }) async {
    if (userId.trim().isEmpty) {
      return Right([]);
    }

    try {
      _logger.debug('Fetching recent project searches for userId: $userId');
      final terms = await _dataSource.getRecentProjectSearches(userId: userId);
      _logger.debug('Fetched ${terms.length} recent project searches');
      return Right(terms);
    } catch (e, stackTrace) {
      return Left(
        _handleError(e, stackTrace, 'fetching recent project searches'),
      );
    }
  }

  @override
  Future<Either<Failure, void>> deleteRecentProjectSearch({
    required String userId,
    required String searchTerm,
  }) async {
    if (userId.trim().isEmpty || searchTerm.trim().isEmpty) {
      return const Right(null);
    }

    try {
      _logger.debug('Deleting recent project search: $searchTerm');
      await _dataSource.deleteRecentProjectSearch(
        userId: userId,
        searchTerm: searchTerm,
      );
      return const Right(null);
    } catch (e, stackTrace) {
      return Left(
        _handleError(e, stackTrace, 'deleting recent project search'),
      );
    }
  }

  @override
  Future<Either<Failure, List<String>>> getProjectSearchSuggestions({
    required String userId,
  }) async {
    if (userId.trim().isEmpty) {
      return Right([]);
    }

    try {
      _logger.debug('Fetching project search suggestions for userId: $userId');
      final suggestions = await _dataSource.getProjectSearchSuggestions(
        userId: userId,
      );
      _logger.debug('Fetched ${suggestions.length} project search suggestions');
      return Right(suggestions);
    } catch (e, stackTrace) {
      return Left(
        _handleError(e, stackTrace, 'fetching project search suggestions'),
      );
    }
  }
}
