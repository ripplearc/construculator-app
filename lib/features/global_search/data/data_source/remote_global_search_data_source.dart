import 'package:construculator/features/global_search/data/data_source/interfaces/global_search_data_source.dart';
import 'package:construculator/features/global_search/data/models/search_params_dto.dart';
import 'package:construculator/features/global_search/data/models/search_results_dto.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/data/models/user_profile_dto.dart';
import 'package:construculator/libraries/estimation/data/models/cost_estimate_dto.dart';
import 'package:construculator/libraries/global_search/data/search_scope_dto.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/project/data/models/project_dto.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';

/// Remote implementation of [GlobalSearchDataSource] using Supabase.
///
/// Executes full-text search via the `global_search` RPC and manages per-user
/// search history in the `search_history` table. All history operations fail
/// silently when no user is authenticated.
class RemoteGlobalSearchDataSource implements GlobalSearchDataSource {
  final SupabaseWrapper _supabaseWrapper;
  final ActiveUserProvider _activeUserProvider;
  static final _logger = AppLogger().tag('RemoteGlobalSearchDataSource');

  const RemoteGlobalSearchDataSource({
    required this._supabaseWrapper,
    required this._activeUserProvider,
  });

  @override
  Future<SearchResultsDto> search(SearchParamsDto params) async {
    try {
      _logger.debug('Performing global search for query: ${params.query}');

      final rpcParams = _toRpcParams(params);
      final response = await _supabaseWrapper.rpc<Map<String, dynamic>>(
        DatabaseConstants.globalSearchRpcFunction,
        params: rpcParams,
      );

      return _parseSearchResponse(response);
    } catch (error, stackTrace) {
      _logger.error(
        'Error while performing global search for query: ${params.query}, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<List<String>> getRecentSearches(SearchScopeDto scope) async {
    try {
      final userId = _activeUserProvider.activeUserId;
      if (userId == null) {
        _logger.debug('No user logged in, returning empty recent searches');
        return [];
      }

      _logger.debug('Getting recent searches for scope: ${scope.name}');

      final rows = await _supabaseWrapper.selectMatch(
        table: DatabaseConstants.searchHistoryTable,
        filters: {
          DatabaseConstants.userIdColumn: userId,
          DatabaseConstants.scopeColumn: scope.name,
        },
        orderBy: DatabaseConstants.createdAtColumn,
        ascending: false,
      );

      return rows
          .map(
            (row) => row[DatabaseConstants.searchTermColumn]?.toString() ?? '',
          )
          .where((term) => term.isNotEmpty)
          .toList();
    } catch (error, stackTrace) {
      _logger.error(
        'Error while getting recent searches for scope: ${scope.name}, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<void> saveRecentSearch(
    String searchTerm,
    SearchScopeDto scope, {
    String? projectId,
    bool hasResults = false,
  }) async {
    try {
      final normalized = searchTerm.toLowerCase().trim();
      if (normalized.isEmpty) return;

      final userId = _activeUserProvider.activeUserId;
      if (userId == null) {
        _logger.debug('No user logged in, skipping save recent search');
        return;
      }

      _logger.debug(
        'Saving recent search: $normalized for scope: ${scope.name}, '
        'projectId: $projectId, hasResults: $hasResults',
      );

      await _supabaseWrapper.upsert(
        table: DatabaseConstants.searchHistoryTable,
        data: {
          DatabaseConstants.userIdColumn: userId,
          DatabaseConstants.searchTermColumn: normalized,
          DatabaseConstants.scopeColumn: scope.name,
          DatabaseConstants.projectIdColumn: projectId,
          DatabaseConstants.hasResultsColumn: hasResults,
          // search_count intentionally omitted — incremented atomically by DB trigger on conflict.
          // created_at intentionally omitted — DB DEFAULT handles insert;
          // trigger preserves OLD.created_at on conflict update.
        },
        onConflict: DatabaseConstants.searchHistoryUpsertConflictColumns,
      );
    } catch (error, stackTrace) {
      _logger.error(
        'Error while saving recent search: $searchTerm, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<void> deleteRecentSearch(
    String searchTerm,
    SearchScopeDto scope,
  ) async {
    try {
      final normalized = searchTerm.toLowerCase().trim();
      if (normalized.isEmpty) return;

      final userId = _activeUserProvider.activeUserId;
      if (userId == null) {
        _logger.debug('No user logged in, skipping delete recent search');
        return;
      }

      _logger.debug(
        'Deleting recent search: $normalized for scope: ${scope.name}',
      );

      await _supabaseWrapper.deleteMatch(
        table: DatabaseConstants.searchHistoryTable,
        filters: {
          DatabaseConstants.userIdColumn: userId,
          DatabaseConstants.scopeColumn: scope.name,
          DatabaseConstants.searchTermColumn: normalized,
        },
      );
    } catch (error, stackTrace) {
      _logger.error(
        'Error while deleting recent search: $searchTerm, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<List<String>> getSearchSuggestions() async {
    try {
      _logger.debug('Fetching search suggestions');
      final userId = _activeUserProvider.activeUserId;
      if (userId == null) {
        _logger.debug('No user logged in, returning empty search suggestions');
        return [];
      }
      final response = await _supabaseWrapper.rpc<List<dynamic>>(
        DatabaseConstants.searchSuggestionsRpcFunction,
        params: {DatabaseConstants.userIdColumn: userId},
      );
      return response.whereType<String>().toList();
    } catch (error, stackTrace) {
      _logger.error(
        'Error fetching search suggestions, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }

  Map<String, dynamic> _toRpcParams(SearchParamsDto params) {
    return {
      'query': params.query,
      'filter_by_tag': params.filterByTag,
      'filter_by_date_from': params.filterByDateFrom?.toIso8601String(),
      'filter_by_date_to': params.filterByDateTo?.toIso8601String(),
      'filter_by_owners': params.filterByOwners,
      'scope': params.scope?.name,
      // The RPC paginates each result domain independently; the app-side
      // pagination offset applies to all three until CA-979 splits them
      // per domain. https://ripplearc.youtrack.cloud/issue/CA-979
      'projects_offset': params.pagination.offset,
      'estimations_offset': params.pagination.offset,
      'members_offset': params.pagination.offset,
      'limit': params.pagination.limit,
    };
  }

  SearchResultsDto _parseSearchResponse(Map<String, dynamic> response) {
    final projectsRaw = response['projects'] as List<dynamic>? ?? [];
    final estimationsRaw = response['estimations'] as List<dynamic>? ?? [];
    final membersRaw = response['members'] as List<dynamic>? ?? [];

    final projects = projectsRaw
        .whereType<Map<String, dynamic>>()
        .map(ProjectDto.fromJson)
        .toList();

    final estimations = estimationsRaw
        .whereType<Map<String, dynamic>>()
        .map(CostEstimateDto.fromJson)
        .toList();

    final members = membersRaw
        .whereType<Map<String, dynamic>>()
        .map(UserProfileDto.fromJson)
        .toList();

    return SearchResultsDto(
      projects: projects,
      estimations: estimations,
      members: members,
    );
  }
}
