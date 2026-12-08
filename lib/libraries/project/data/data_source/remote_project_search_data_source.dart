import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/project/data/data_source/interfaces/project_search_data_source.dart';
import 'package:construculator/libraries/project/data/models/project_dto.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Remote implementation of [ProjectSearchDataSource] using Supabase.
///
/// Delegates to the [global_search] RPC with [scope] locked to [dashboard] and
/// extracts only the projects array from the response. All other result types
/// (estimations, members) are discarded.
///
/// [userId] is used only as an early-exit guard and is not forwarded in the
/// RPC params. The backend derives the caller identity from the Supabase
/// auth session JWT, so no explicit `user_id` param is needed.
class RemoteProjectSearchDataSource implements ProjectSearchDataSource {
  final SupabaseWrapper _supabaseWrapper;
  static final _logger = AppLogger().tag('RemoteProjectSearchDataSource');

  /// Creates a [RemoteProjectSearchDataSource] with the given [_supabaseWrapper].
  const RemoteProjectSearchDataSource({required this._supabaseWrapper});

  @override
  Future<List<ProjectDto>> fetchProjectsBySearchQuery({
    required String userId,
    required String query,
    DateTime? filterByDateFrom,
    DateTime? filterByDateTo,
    String? filterByTag,
    List<String>? filterByOwners,
  }) async {
    if (query.trim().isEmpty || userId.trim().isEmpty) {
      _logger.debug('Empty query or userId — skipping RPC call');
      return [];
    }

    try {
      _logger.debug('Searching projects for query: $query, userId: $userId');

      final response = await _supabaseWrapper.rpc<Map<String, dynamic>>(
        DatabaseConstants.globalSearchRpcFunction,
        params: {
          'query': query,
          'filter_by_tag': filterByTag,
          'filter_by_date_from': filterByDateFrom?.toIso8601String(),
          'filter_by_date_to': filterByDateTo?.toIso8601String(),
          'filter_by_owners': (filterByOwners == null || filterByOwners.isEmpty)
              ? null
              : filterByOwners,
          'scope': DatabaseConstants.globalSearchDashboardScope,
          // Only the projects domain is consumed here; the RPC's other
          // per-domain offsets keep their defaults.
          'projects_offset': DatabaseConstants.globalSearchDefaultOffset,
          'limit': DatabaseConstants.globalSearchDefaultLimit,
        },
      );

      final projectsRaw = response['projects'] as List<dynamic>? ?? [];
      final projects = projectsRaw
          .whereType<Map<String, dynamic>>()
          .map(ProjectDto.fromJson)
          .toList();

      _logger.debug('Found ${projects.length} projects for query: $query');
      return projects;
    } on supabase.PostgrestException catch (error, stackTrace) {
      _logger.warning(
        'Supabase error while searching projects for query: $query, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    } catch (error, stackTrace) {
      _logger.error(
        'Unexpected error while searching projects for query: $query, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<void> saveRecentProjectSearch({
    required String userId,
    required String searchTerm,
    bool hasResults = false,
  }) async {
    final normalized = searchTerm.toLowerCase().trim();
    if (userId.trim().isEmpty || normalized.isEmpty) {
      _logger.debug('Empty userId or searchTerm — skipping save');
      return;
    }

    try {
      _logger.debug(
        'Saving recent project search: $normalized for userId: $userId, '
        'hasResults: $hasResults',
      );

      await _supabaseWrapper.upsert(
        table: DatabaseConstants.projectSearchHistoryTable,
        data: {
          DatabaseConstants.userIdColumn: userId,
          DatabaseConstants.searchTermColumn: normalized,
          DatabaseConstants.hasResultsColumn: hasResults,
          // search_count intentionally omitted — incremented atomically by the
          // BEFORE UPDATE trigger on conflict.
          // created_at intentionally omitted — DB DEFAULT handles insert; the
          // trigger preserves OLD.created_at on conflict update.
        },
        onConflict: DatabaseConstants.projectSearchHistoryUpsertConflictColumns,
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      _logger.warning(
        'Supabase error while saving recent project search: $normalized, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    } catch (error, stackTrace) {
      _logger.warning(
        'Unexpected error while saving recent project search: $normalized, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<List<String>> getRecentProjectSearches({
    required String userId,
  }) async {
    if (userId.trim().isEmpty) {
      _logger.debug('Empty userId — skipping recent project search fetch');
      return [];
    }

    try {
      _logger.debug('Fetching recent project searches for userId: $userId');

      final rows = await _supabaseWrapper.selectMatch(
        table: DatabaseConstants.projectSearchHistoryTable,
        filters: {DatabaseConstants.userIdColumn: userId},
        orderBy: DatabaseConstants.updatedAtColumn,
        ascending: false,
        limit: DatabaseConstants.recentProjectSearchesMaxResults,
      );

      return rows
          .map(
            (row) => row[DatabaseConstants.searchTermColumn]?.toString() ?? '',
          )
          .where((term) => term.isNotEmpty)
          .toList();
    } on supabase.PostgrestException catch (error, stackTrace) {
      _logger.warning(
        'Supabase error while fetching recent project searches for userId: $userId, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    } catch (error, stackTrace) {
      _logger.warning(
        'Unexpected error while fetching recent project searches for userId: $userId, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<void> deleteRecentProjectSearch({
    required String userId,
    required String searchTerm,
  }) async {
    final normalized = searchTerm.toLowerCase().trim();
    if (userId.trim().isEmpty || normalized.isEmpty) {
      _logger.debug('Empty userId or searchTerm — skipping delete');
      return;
    }

    try {
      _logger.debug(
        'Deleting recent project search: $normalized for userId: $userId',
      );

      await _supabaseWrapper.deleteMatch(
        table: DatabaseConstants.projectSearchHistoryTable,
        filters: {
          DatabaseConstants.userIdColumn: userId,
          DatabaseConstants.searchTermColumn: normalized,
        },
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      _logger.warning(
        'Supabase error while deleting recent project search: $normalized, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    } catch (error, stackTrace) {
      _logger.warning(
        'Unexpected error while deleting recent project search: $normalized, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<List<String>> getProjectSearchSuggestions({
    required String userId,
  }) async {
    if (userId.trim().isEmpty) {
      _logger.debug('Empty userId — skipping project search suggestions fetch');
      return [];
    }

    try {
      _logger.debug('Fetching project search suggestions for userId: $userId');

      final response = await _supabaseWrapper.rpc<List<dynamic>>(
        DatabaseConstants.projectSearchSuggestionsRpcFunction,
        params: {
          DatabaseConstants.projectSearchSuggestionsUserIdParam: userId,
        },
      );

      return response.whereType<String>().toList();
    } on supabase.PostgrestException catch (error, stackTrace) {
      _logger.warning(
        'Supabase error while fetching project search suggestions for userId: $userId, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    } catch (error, stackTrace) {
      _logger.warning(
        'Unexpected error while fetching project search suggestions for userId: $userId, error: ${error.runtimeType}',
        error.runtimeType,
        stackTrace,
      );
      rethrow;
    }
  }
}
