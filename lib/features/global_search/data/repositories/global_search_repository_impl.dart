import 'dart:async';
import 'dart:io';

import 'package:construculator/features/global_search/data/data_source/interfaces/global_search_data_source.dart';
import 'package:construculator/features/global_search/data/models/pagination_params_dto.dart';
import 'package:construculator/features/global_search/data/models/search_params_dto.dart';
import 'package:construculator/features/global_search/domain/entities/search_params_entity.dart';
import 'package:construculator/features/global_search/domain/entities/search_results.dart';
import 'package:construculator/features/global_search/domain/entities/search_scope_entity.dart';
import 'package:construculator/features/global_search/domain/repositories/global_search_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/global_search/data/search_scope_dto.dart';
import 'package:construculator/libraries/global_search/domain/search_error_type.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/remote_failure_classifier.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Supabase-backed implementation of [GlobalSearchRepository].
///
/// Delegates all operations to [GlobalSearchDataSource] and maps any thrown
/// exceptions to typed [Failure] values so callers never have to catch.
class GlobalSearchRepositoryImpl implements GlobalSearchRepository {
  final GlobalSearchDataSource _dataSource;
  static final _logger = AppLogger().tag('GlobalSearchRepositoryImpl');

  GlobalSearchRepositoryImpl({required this._dataSource});

  SearchScopeDto _toDataScope(SearchScope entity) {
    switch (entity) {
      case SearchScope.dashboard:
        return SearchScopeDto.dashboard;
      case SearchScope.calculation:
        return SearchScopeDto.calculation;
      case SearchScope.estimation:
        return SearchScopeDto.estimation;
      case SearchScope.member:
        return SearchScopeDto.member;
    }
  }

  SearchParamsDto _toDataParams(SearchParams entity) {
    final entityScope = entity.scope;
    return SearchParamsDto(
      query: entity.query,
      filterByTag: entity.filterByTag,
      filterByDateFrom: entity.filterByDateFrom,
      filterByDateTo: entity.filterByDateTo,
      filterByOwners: entity.filterByOwners,
      scope: entityScope != null ? _toDataScope(entityScope) : null,
      pagination: PaginationParamsDto(
        offset: entity.pagination.offset,
        limit: entity.pagination.limit,
      ),
    );
  }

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

      if (postgresErrorCode == PostgresErrorCode.uniqueViolation) {
        _logger.warning(
          'Unique constraint violation $operation: '
          'code=${error.code}',
          error,
        );
        return SearchFailure(errorType: SearchErrorType.duplicateEntryError);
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
  Future<Either<Failure, SearchResults>> search(SearchParams params) async {
    try {
      _logger.debug('Performing global search for query: ${params.query}');
      final dto = await _dataSource.search(_toDataParams(params));
      _logger.debug(
        'Search completed: ${dto.projects.length} projects, '
        '${dto.estimations.length} estimations, '
        '${dto.members.length} members',
      );
      return Right(dto.toDomain());
    } catch (e, stackTrace) {
      return Left(_handleError(e, stackTrace, 'performing global search'));
    }
  }

  @override
  Future<Either<Failure, List<String>>> getRecentSearches(
    SearchScope scope,
  ) async {
    try {
      _logger.debug('Getting recent searches for scope: ${scope.name}');
      final terms = await _dataSource.getRecentSearches(_toDataScope(scope));
      _logger.debug('Retrieved ${terms.length} recent searches');
      return Right(terms);
    } catch (e, stackTrace) {
      return Left(_handleError(e, stackTrace, 'getting recent searches'));
    }
  }

  @override
  Future<Either<Failure, void>> saveRecentSearch(
    String searchTerm,
    SearchScope scope, {
    String? projectId,
    bool hasResults = false,
  }) async {
    try {
      _logger.debug(
        'Saving recent search: $searchTerm for scope: ${scope.name}',
      );
      await _dataSource.saveRecentSearch(
        searchTerm,
        _toDataScope(scope),
        projectId: projectId,
        hasResults: hasResults,
      );
      return const Right(null);
    } catch (e, stackTrace) {
      return Left(_handleError(e, stackTrace, 'saving recent search'));
    }
  }

  @override
  Future<Either<Failure, void>> deleteRecentSearch(
    String searchTerm,
    SearchScope scope,
  ) async {
    try {
      _logger.debug(
        'Deleting recent search: $searchTerm for scope: ${scope.name}',
      );
      await _dataSource.deleteRecentSearch(searchTerm, _toDataScope(scope));
      return const Right(null);
    } catch (e, stackTrace) {
      return Left(_handleError(e, stackTrace, 'deleting recent search'));
    }
  }

  @override
  Future<Either<Failure, List<String>>> getSearchSuggestions() async {
    try {
      _logger.debug('Fetching search suggestions');
      final suggestions = await _dataSource.getSearchSuggestions();
      _logger.debug('Retrieved ${suggestions.length} search suggestions');
      return Right(suggestions);
    } catch (e, stackTrace) {
      return Left(_handleError(e, stackTrace, 'fetching search suggestions'));
    }
  }
}
