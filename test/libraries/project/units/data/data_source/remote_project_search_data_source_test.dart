import 'dart:async';
import 'dart:io';

import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/project/data/data_source/remote_project_search_data_source.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../../../utils/sentry_text_expectations.dart';

Map<String, dynamic> _fakeProjectData({
  String? id,
  String? projectName,
  String? creatorUserId,
  String? createdAt,
  String? updatedAt,
  String? status,
}) {
  return {
    DatabaseConstants.idColumn: id ?? 'project-1',
    DatabaseConstants.projectNameColumn: projectName ?? 'Test Project',
    DatabaseConstants.descriptionColumn: 'Test description',
    DatabaseConstants.creatorUserIdColumn: creatorUserId ?? 'user-1',
    DatabaseConstants.owningCompanyIdColumn: null,
    DatabaseConstants.exportFolderLinkColumn: null,
    DatabaseConstants.exportStorageProviderColumn: null,
    DatabaseConstants.createdAtColumn: createdAt ?? '2024-01-01T00:00:00.000Z',
    DatabaseConstants.updatedAtColumn: updatedAt ?? '2024-01-01T00:00:00.000Z',
    DatabaseConstants.globalSearchProjectStatusKey: status ?? 'active',
  };
}

void main() {
  group('RemoteProjectSearchDataSource', () {
    late FakeClockImpl clock;
    late FakeSupabaseWrapper supabaseWrapper;
    late RemoteProjectSearchDataSource dataSource;

    setUp(() {
      clock = FakeClockImpl(DateTime(2025, 1, 1, 8, 0));
      supabaseWrapper = FakeSupabaseWrapper(clock: clock);
      dataSource = RemoteProjectSearchDataSource(
        supabaseWrapper: supabaseWrapper,
      );
    });

    tearDown(() {
      supabaseWrapper.reset();
    });

    group('fetchProjectsBySearchQuery', () {
      test('returns mapped ProjectDto list when RPC succeeds with data', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.globalSearchRpcFunction,
          {
            'projects': [
              _fakeProjectData(id: 'p-1', projectName: 'Foundation Work'),
              _fakeProjectData(id: 'p-2', projectName: 'Steel Frame'),
            ],
            'estimations': [],
            'members': [],
          },
        );

        final result = await dataSource.fetchProjectsBySearchQuery(
          userId: 'user-1',
          query: 'foundation',
        );

        expect(result, hasLength(2));
        expect(result.first.id, equals('p-1'));
        expect(result.first.projectName, equals('Foundation Work'));
        expect(result.last.id, equals('p-2'));
        expect(result.last.projectName, equals('Steel Frame'));
      });

      test('returns empty list when RPC returns empty projects array', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.globalSearchRpcFunction,
          {'projects': [], 'estimations': [], 'members': []},
        );

        final result = await dataSource.fetchProjectsBySearchQuery(
          userId: 'user-1',
          query: 'nothing',
        );

        expect(result, isEmpty);
      });

      test('returns empty list without calling RPC when query is empty', () async {
        final result = await dataSource.fetchProjectsBySearchQuery(
          userId: 'user-1',
          query: '',
        );

        expect(result, isEmpty);
        expect(supabaseWrapper.getMethodCallsFor('rpc'), isEmpty);
      });

      test(
        'returns empty list without calling RPC when query is whitespace only',
        () async {
          final result = await dataSource.fetchProjectsBySearchQuery(
            userId: 'user-1',
            query: '   ',
          );

          expect(result, isEmpty);
          expect(supabaseWrapper.getMethodCallsFor('rpc'), isEmpty);
        },
      );

      test('returns empty list without calling RPC when userId is empty', () async {
        final result = await dataSource.fetchProjectsBySearchQuery(
          userId: '',
          query: 'wall',
        );

        expect(result, isEmpty);
        expect(supabaseWrapper.getMethodCallsFor('rpc'), isEmpty);
      });

      test(
        'returns empty list without calling RPC when userId is whitespace only',
        () async {
          final result = await dataSource.fetchProjectsBySearchQuery(
            userId: '   ',
            query: 'wall',
          );

          expect(result, isEmpty);
          expect(supabaseWrapper.getMethodCallsFor('rpc'), isEmpty);
        },
      );

      test('always passes scope: dashboard in RPC params', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.globalSearchRpcFunction,
          {'projects': [], 'estimations': [], 'members': []},
        );

        await dataSource.fetchProjectsBySearchQuery(userId: 'user-1', query: 'wall');

        final rpcCalls = supabaseWrapper.getMethodCallsFor('rpc');
        expect(rpcCalls, hasLength(1));
        final params = rpcCalls.first['params'] as Map<String, dynamic>?;
        expect(params, isNotNull);
        expect(params!['scope'], equals(DatabaseConstants.globalSearchDashboardScope));
      });

      test('does not forward userId in RPC params — auth scoping is JWT-based', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.globalSearchRpcFunction,
          {'projects': [], 'estimations': [], 'members': []},
        );

        await dataSource.fetchProjectsBySearchQuery(userId: 'user-1', query: 'wall');

        final params = supabaseWrapper.getMethodCallsFor('rpc').first['params']
            as Map<String, dynamic>?;
        expect(params, isNotNull);
        expect(params!.containsKey('user_id'), isFalse);
      });

      test('passes limit and projects_offset constants in RPC params', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.globalSearchRpcFunction,
          {'projects': [], 'estimations': [], 'members': []},
        );

        await dataSource.fetchProjectsBySearchQuery(userId: 'user-1', query: 'wall');

        final params = supabaseWrapper.getMethodCallsFor('rpc').first['params']
            as Map<String, dynamic>?;
        expect(params, isNotNull);
        expect(params!['limit'], equals(DatabaseConstants.globalSearchDefaultLimit));
        expect(
          params['projects_offset'],
          equals(DatabaseConstants.globalSearchDefaultOffset),
        );
      });

      test(
        'sends exactly the param names declared by the global_search RPC — '
        'PostgREST resolves functions by named arguments, so an undeclared '
        'name fails every call with PGRST202 (CA-838)',
        () async {
          supabaseWrapper.setRpcResponse(
            DatabaseConstants.globalSearchRpcFunction,
            {'projects': [], 'estimations': [], 'members': []},
          );

          await dataSource.fetchProjectsBySearchQuery(
            userId: 'user-1',
            query: 'wall',
          );

          final params =
              supabaseWrapper.getMethodCallsFor('rpc').first['params']
                  as Map<String, dynamic>;
          expect(
            params.keys,
            unorderedEquals(const [
              'query',
              'filter_by_tag',
              'filter_by_date_from',
              'filter_by_date_to',
              'filter_by_owners',
              'scope',
              'projects_offset',
              'limit',
            ]),
          );
        },
      );

      test(
        'passes both modification-date range bounds as ISO8601 strings in '
        'RPC params',
        () async {
          supabaseWrapper.setRpcResponse(
            DatabaseConstants.globalSearchRpcFunction,
            {'projects': [], 'estimations': [], 'members': []},
          );

          final filterFrom = DateTime(2024, 6, 1);
          final filterTo = DateTime(2024, 6, 30);
          await dataSource.fetchProjectsBySearchQuery(
            userId: 'user-1',
            query: 'wall',
            filterByDateFrom: filterFrom,
            filterByDateTo: filterTo,
          );

          final params =
              supabaseWrapper.getMethodCallsFor('rpc').first['params']
                  as Map<String, dynamic>?;
          expect(
            params!['filter_by_date_from'],
            equals(filterFrom.toIso8601String()),
          );
          expect(
            params['filter_by_date_to'],
            equals(filterTo.toIso8601String()),
          );
        },
      );

      test('passes filterByTag and filterByOwners in RPC params', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.globalSearchRpcFunction,
          {'projects': [], 'estimations': [], 'members': []},
        );

        await dataSource.fetchProjectsBySearchQuery(
          userId: 'user-1',
          query: 'wall',
          filterByTag: 'structural',
          filterByOwners: const ['owner-42', 'owner-7'],
        );

        final params = supabaseWrapper.getMethodCallsFor('rpc').first['params']
            as Map<String, dynamic>?;
        expect(params!['filter_by_tag'], equals('structural'));
        expect(
          params['filter_by_owners'],
          equals(['owner-42', 'owner-7']),
          reason: 'all selected owners must reach the RPC owner-id array',
        );
      });

      test('sends a null owner array when no owners are selected', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.globalSearchRpcFunction,
          {'projects': [], 'estimations': [], 'members': []},
        );

        await dataSource.fetchProjectsBySearchQuery(
          userId: 'user-1',
          query: 'wall',
          filterByOwners: const [],
        );

        final params = supabaseWrapper.getMethodCallsFor('rpc').first['params']
            as Map<String, dynamic>?;
        expect(params!['filter_by_owners'], isNull);
      });

      test('ignores estimations and members in RPC response', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.globalSearchRpcFunction,
          {
            'projects': [_fakeProjectData(id: 'p-1')],
            'estimations': [
              {'id': 'e-1', 'estimate_name': 'Some Estimate'},
            ],
            'members': [
              {'id': 'm-1', 'first_name': 'John'},
            ],
          },
        );

        final result = await dataSource.fetchProjectsBySearchQuery(
          userId: 'user-1',
          query: 'wall',
        );

        expect(result, hasLength(1));
        expect(result.first.id, equals('p-1'));
      });

      test('rethrows PostgrestException when RPC throws', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.postgrest;
        supabaseWrapper.rpcErrorMessage = 'DB error';

        await expectLater(
          () => dataSource.fetchProjectsBySearchQuery(userId: 'user-1', query: 'wall'),
          throwsA(isA<supabase.PostgrestException>()),
        );
      });

      test('rethrows SocketException when RPC throws', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.socket;
        supabaseWrapper.rpcErrorMessage = 'Network error';

        await expectLater(
          () => dataSource.fetchProjectsBySearchQuery(userId: 'user-1', query: 'wall'),
          throwsA(isA<SocketException>()),
        );
      });

      test('rethrows TimeoutException when RPC throws', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.timeout;
        supabaseWrapper.rpcErrorMessage = 'Timeout';

        await expectLater(
          () => dataSource.fetchProjectsBySearchQuery(userId: 'user-1', query: 'wall'),
          throwsA(isA<TimeoutException>()),
        );
      });
    });

    group('saveRecentProjectSearch', () {
      test('upserts normalized term against project_search_history', () async {
        await dataSource.saveRecentProjectSearch(
          userId: 'user-1',
          searchTerm: '  Foundation  ',
          hasResults: true,
        );

        final calls = supabaseWrapper.getMethodCallsFor('upsert');
        expect(calls, hasLength(1));
        expect(
          calls.first['table'],
          equals(DatabaseConstants.projectSearchHistoryTable),
        );
        expect(
          calls.first['onConflict'],
          equals(DatabaseConstants.projectSearchHistoryUpsertConflictColumns),
        );

        final data = calls.first['data'] as Map<String, dynamic>;
        expect(data[DatabaseConstants.userIdColumn], equals('user-1'));
        expect(data[DatabaseConstants.searchTermColumn], equals('foundation'));
        expect(data[DatabaseConstants.hasResultsColumn], isTrue);
        expect(data.containsKey(DatabaseConstants.searchCountColumn), isFalse);
        expect(data.containsKey(DatabaseConstants.createdAtColumn), isFalse);
      });

      test('defaults hasResults to false when not provided', () async {
        await dataSource.saveRecentProjectSearch(
          userId: 'user-1',
          searchTerm: 'wall',
        );

        final data = supabaseWrapper.getMethodCallsFor('upsert').first['data']
            as Map<String, dynamic>;
        expect(data[DatabaseConstants.hasResultsColumn], isFalse);
      });

      test('does nothing when userId is empty', () async {
        await dataSource.saveRecentProjectSearch(
          userId: '',
          searchTerm: 'wall',
        );

        expect(supabaseWrapper.getMethodCallsFor('upsert'), isEmpty);
      });

      test('does nothing when userId is whitespace only', () async {
        await dataSource.saveRecentProjectSearch(
          userId: '   ',
          searchTerm: 'wall',
        );

        expect(supabaseWrapper.getMethodCallsFor('upsert'), isEmpty);
      });

      test('does nothing when searchTerm is empty', () async {
        await dataSource.saveRecentProjectSearch(
          userId: 'user-1',
          searchTerm: '',
        );

        expect(supabaseWrapper.getMethodCallsFor('upsert'), isEmpty);
      });

      test('does nothing when searchTerm is whitespace only', () async {
        await dataSource.saveRecentProjectSearch(
          userId: 'user-1',
          searchTerm: '   ',
        );

        expect(supabaseWrapper.getMethodCallsFor('upsert'), isEmpty);
      });

      test('rethrows PostgrestException when upsert throws', () async {
        supabaseWrapper.shouldThrowOnUpsert = true;
        supabaseWrapper.upsertExceptionType = SupabaseExceptionType.postgrest;
        supabaseWrapper.upsertErrorMessage = 'DB error';

        await expectLater(
          () => dataSource.saveRecentProjectSearch(
            userId: 'user-1',
            searchTerm: 'wall',
          ),
          throwsA(isA<supabase.PostgrestException>()),
        );
      });

      test('rethrows SocketException when upsert throws', () async {
        supabaseWrapper.shouldThrowOnUpsert = true;
        supabaseWrapper.upsertExceptionType = SupabaseExceptionType.socket;
        supabaseWrapper.upsertErrorMessage = 'Network';

        await expectLater(
          () => dataSource.saveRecentProjectSearch(
            userId: 'user-1',
            searchTerm: 'wall',
          ),
          throwsA(isA<SocketException>()),
        );
      });

      test('rethrows TimeoutException when upsert throws', () async {
        supabaseWrapper.shouldThrowOnUpsert = true;
        supabaseWrapper.upsertExceptionType = SupabaseExceptionType.timeout;
        supabaseWrapper.upsertErrorMessage = 'Timeout';

        await expectLater(
          () => dataSource.saveRecentProjectSearch(
            userId: 'user-1',
            searchTerm: 'wall',
          ),
          throwsA(isA<TimeoutException>()),
        );
      });
    });

    group('getRecentProjectSearches', () {
      test(
        'returns most-recent-first list of terms from project_search_history',
        () async {
          supabaseWrapper.addTableData(
            DatabaseConstants.projectSearchHistoryTable,
            [
              {
                DatabaseConstants.userIdColumn: 'user-1',
                DatabaseConstants.searchTermColumn: 'older',
                DatabaseConstants.updatedAtColumn: '2024-01-01T00:00:00.000Z',
              },
              {
                DatabaseConstants.userIdColumn: 'user-1',
                DatabaseConstants.searchTermColumn: 'newer',
                DatabaseConstants.updatedAtColumn: '2024-06-01T00:00:00.000Z',
              },
            ],
          );

          final result = await dataSource.getRecentProjectSearches(
            userId: 'user-1',
          );

          expect(result, equals(['newer', 'older']));

          final calls = supabaseWrapper.getMethodCallsFor('selectMatch');
          expect(calls, hasLength(1));
          expect(
            calls.first['table'],
            equals(DatabaseConstants.projectSearchHistoryTable),
          );
          expect(
            calls.first['orderBy'],
            equals(DatabaseConstants.updatedAtColumn),
          );
          expect(calls.first['ascending'], isFalse);
          final filters = calls.first['filters'] as Map<String, dynamic>;
          expect(filters[DatabaseConstants.userIdColumn], equals('user-1'));
        },
      );

      test('drops rows with null or empty search_term', () async {
        supabaseWrapper.addTableData(
          DatabaseConstants.projectSearchHistoryTable,
          [
            {
              DatabaseConstants.userIdColumn: 'user-1',
              DatabaseConstants.searchTermColumn: 'kept',
              DatabaseConstants.updatedAtColumn: '2024-06-01T00:00:00.000Z',
            },
            {
              DatabaseConstants.userIdColumn: 'user-1',
              DatabaseConstants.searchTermColumn: '',
              DatabaseConstants.updatedAtColumn: '2024-05-01T00:00:00.000Z',
            },
            {
              DatabaseConstants.userIdColumn: 'user-1',
              DatabaseConstants.searchTermColumn: null,
              DatabaseConstants.updatedAtColumn: '2024-04-01T00:00:00.000Z',
            },
          ],
        );

        final result = await dataSource.getRecentProjectSearches(
          userId: 'user-1',
        );

        expect(result, equals(['kept']));
      });

      test(
        'caps results at recentProjectSearchesMaxResults via DB-level limit',
        () async {
          final overLimit =
              DatabaseConstants.recentProjectSearchesMaxResults + 5;
          supabaseWrapper.addTableData(
            DatabaseConstants.projectSearchHistoryTable,
            List.generate(
              overLimit,
              (i) => {
                DatabaseConstants.userIdColumn: 'user-1',
                DatabaseConstants.searchTermColumn: 'term-$i',
                DatabaseConstants.updatedAtColumn:
                    '2024-01-01T00:00:00.000Z',
              },
            ),
          );

          final result = await dataSource.getRecentProjectSearches(
            userId: 'user-1',
          );

          expect(
            result,
            hasLength(DatabaseConstants.recentProjectSearchesMaxResults),
          );
          final call = supabaseWrapper.getMethodCallsFor('selectMatch').single;
          expect(
            call['limit'],
            equals(DatabaseConstants.recentProjectSearchesMaxResults),
            reason: 'Row-count bounding must happen at the DB level, '
                'not in memory after fetching all rows',
          );
        },
      );

      test('returns empty list without calling wrapper when userId empty', () async {
        final result = await dataSource.getRecentProjectSearches(userId: '');

        expect(result, isEmpty);
        expect(supabaseWrapper.getMethodCallsFor('selectMatch'), isEmpty);
      });

      test(
        'returns empty list without calling wrapper when userId is whitespace only',
        () async {
          final result = await dataSource.getRecentProjectSearches(
            userId: '   ',
          );

          expect(result, isEmpty);
          expect(supabaseWrapper.getMethodCallsFor('selectMatch'), isEmpty);
        },
      );

      test('rethrows PostgrestException when selectMatch throws', () async {
        supabaseWrapper.shouldThrowOnSelectMatch = true;
        supabaseWrapper.selectMatchExceptionType =
            SupabaseExceptionType.postgrest;
        supabaseWrapper.selectMatchErrorMessage = 'DB error';

        await expectLater(
          () => dataSource.getRecentProjectSearches(userId: 'user-1'),
          throwsA(isA<supabase.PostgrestException>()),
        );
      });

      test('rethrows TimeoutException when selectMatch throws', () async {
        supabaseWrapper.shouldThrowOnSelectMatch = true;
        supabaseWrapper.selectMatchExceptionType =
            SupabaseExceptionType.timeout;
        supabaseWrapper.selectMatchErrorMessage = 'Timeout';

        await expectLater(
          () => dataSource.getRecentProjectSearches(userId: 'user-1'),
          throwsA(isA<TimeoutException>()),
        );
      });

      test('rethrows SocketException when selectMatch throws', () async {
        supabaseWrapper.shouldThrowOnSelectMatch = true;
        supabaseWrapper.selectMatchExceptionType =
            SupabaseExceptionType.socket;
        supabaseWrapper.selectMatchErrorMessage = 'Network';

        await expectLater(
          () => dataSource.getRecentProjectSearches(userId: 'user-1'),
          throwsA(isA<SocketException>()),
        );
      });
    });

    group('deleteRecentProjectSearch', () {
      test(
        'deletes against project_search_history with normalized term',
        () async {
          await dataSource.deleteRecentProjectSearch(
            userId: 'user-1',
            searchTerm: '  Foundation  ',
          );

          final calls = supabaseWrapper.getMethodCallsFor('deleteMatch');
          expect(calls, hasLength(1));
          expect(
            calls.first['table'],
            equals(DatabaseConstants.projectSearchHistoryTable),
          );
          final filters = calls.first['filters'] as Map<String, dynamic>;
          expect(filters[DatabaseConstants.userIdColumn], equals('user-1'));
          expect(
            filters[DatabaseConstants.searchTermColumn],
            equals('foundation'),
          );
        },
      );

      test('does nothing when userId is empty', () async {
        await dataSource.deleteRecentProjectSearch(
          userId: '',
          searchTerm: 'wall',
        );

        expect(supabaseWrapper.getMethodCallsFor('deleteMatch'), isEmpty);
      });

      test('does nothing when userId is whitespace only', () async {
        await dataSource.deleteRecentProjectSearch(
          userId: '   ',
          searchTerm: 'wall',
        );

        expect(supabaseWrapper.getMethodCallsFor('deleteMatch'), isEmpty);
      });

      test('does nothing when searchTerm is empty', () async {
        await dataSource.deleteRecentProjectSearch(
          userId: 'user-1',
          searchTerm: '',
        );

        expect(supabaseWrapper.getMethodCallsFor('deleteMatch'), isEmpty);
      });

      test('does nothing when searchTerm is whitespace only', () async {
        await dataSource.deleteRecentProjectSearch(
          userId: 'user-1',
          searchTerm: '   ',
        );

        expect(supabaseWrapper.getMethodCallsFor('deleteMatch'), isEmpty);
      });

      test('rethrows PostgrestException when deleteMatch throws', () async {
        supabaseWrapper.shouldThrowOnDeleteMatch = true;
        supabaseWrapper.deleteMatchExceptionType =
            SupabaseExceptionType.postgrest;
        supabaseWrapper.deleteMatchErrorMessage = 'DB error';

        await expectLater(
          () => dataSource.deleteRecentProjectSearch(
            userId: 'user-1',
            searchTerm: 'wall',
          ),
          throwsA(isA<supabase.PostgrestException>()),
        );
      });

      test('rethrows SocketException when deleteMatch throws', () async {
        supabaseWrapper.shouldThrowOnDeleteMatch = true;
        supabaseWrapper.deleteMatchExceptionType =
            SupabaseExceptionType.socket;
        supabaseWrapper.deleteMatchErrorMessage = 'Network';

        await expectLater(
          () => dataSource.deleteRecentProjectSearch(
            userId: 'user-1',
            searchTerm: 'wall',
          ),
          throwsA(isA<SocketException>()),
        );
      });

      test('rethrows TimeoutException when deleteMatch throws', () async {
        supabaseWrapper.shouldThrowOnDeleteMatch = true;
        supabaseWrapper.deleteMatchExceptionType =
            SupabaseExceptionType.timeout;
        supabaseWrapper.deleteMatchErrorMessage = 'Timeout';

        await expectLater(
          () => dataSource.deleteRecentProjectSearch(
            userId: 'user-1',
            searchTerm: 'wall',
          ),
          throwsA(isA<TimeoutException>()),
        );
      });
    });

    group('getProjectSearchSuggestions', () {
      test('returns string suggestions from RPC, dropping non-strings', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.projectSearchSuggestionsRpcFunction,
          <dynamic>['foundation', 'wall', 42, null, 'steel'],
        );

        final result = await dataSource.getProjectSearchSuggestions(
          userId: 'user-1',
        );

        expect(result, equals(['foundation', 'wall', 'steel']));

        final calls = supabaseWrapper.getMethodCallsFor('rpc');
        expect(calls, hasLength(1));
        expect(
          calls.first['functionName'],
          equals(DatabaseConstants.projectSearchSuggestionsRpcFunction),
        );
        final params = calls.first['params'] as Map<String, dynamic>?;
        expect(params, isNotNull);
        expect(
          params![DatabaseConstants.projectSearchSuggestionsUserIdParam],
          equals('user-1'),
        );
      });

      test('returns empty list without calling RPC when userId is empty', () async {
        final result = await dataSource.getProjectSearchSuggestions(
          userId: '',
        );

        expect(result, isEmpty);
        expect(supabaseWrapper.getMethodCallsFor('rpc'), isEmpty);
      });

      test(
        'returns empty list without calling RPC when userId is whitespace only',
        () async {
          final result = await dataSource.getProjectSearchSuggestions(
            userId: '   ',
          );

          expect(result, isEmpty);
          expect(supabaseWrapper.getMethodCallsFor('rpc'), isEmpty);
        },
      );

      test('rethrows PostgrestException when RPC throws', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.postgrest;
        supabaseWrapper.rpcErrorMessage = 'DB error';

        await expectLater(
          () => dataSource.getProjectSearchSuggestions(userId: 'user-1'),
          throwsA(isA<supabase.PostgrestException>()),
        );
      });

      test('rethrows TimeoutException when RPC throws', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.timeout;
        supabaseWrapper.rpcErrorMessage = 'Timeout';

        await expectLater(
          () => dataSource.getProjectSearchSuggestions(userId: 'user-1'),
          throwsA(isA<TimeoutException>()),
        );
      });

      test('rethrows SocketException when RPC throws', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.socket;
        supabaseWrapper.rpcErrorMessage = 'Network';

        await expectLater(
          () => dataSource.getProjectSearchSuggestions(userId: 'user-1'),
          throwsA(isA<SocketException>()),
        );
      });
    });

    group('Sentry', () {
      final operations =
          <String, Future<void> Function(RemoteProjectSearchDataSource)>{
            'fetchProjectsBySearchQuery': (source) => source
                .fetchProjectsBySearchQuery(userId: 'user-1', query: 'wall'),
            'saveRecentProjectSearch': (source) => source
                .saveRecentProjectSearch(userId: 'user-1', searchTerm: 'wall'),
            'getRecentProjectSearches': (source) =>
                source.getRecentProjectSearches(userId: 'user-1'),
            'deleteRecentProjectSearch': (source) =>
                source.deleteRecentProjectSearch(
                  userId: 'user-1',
                  searchTerm: 'wall',
                ),
            'getProjectSearchSuggestions': (source) =>
                source.getProjectSearchSuggestions(userId: 'user-1'),
          };

      for (final exceptionType in [
        SupabaseExceptionType.postgrest,
        SupabaseExceptionType.unknown,
      ]) {
        for (final operation in operations.entries) {
          test('${operation.key} keeps the text of a $exceptionType error out '
              'of Sentry', () async {
            final sentry = captureSentryForThisTest();
            supabaseWrapper
              ..shouldThrowOnRpc = true
              ..rpcExceptionType = exceptionType
              ..rpcErrorMessage = textQuotingEmail
              ..shouldThrowOnSelectMatch = true
              ..selectMatchExceptionType = exceptionType
              ..selectMatchErrorMessage = textQuotingEmail
              ..shouldThrowOnUpsert = true
              ..upsertExceptionType = exceptionType
              ..upsertErrorMessage = textQuotingEmail
              ..shouldThrowOnDeleteMatch = true
              ..deleteMatchExceptionType = exceptionType
              ..deleteMatchErrorMessage = textQuotingEmail;

            await expectLater(operation.value(dataSource), throwsA(anything));

            expectNoTextReachedSentry(sentry, leakedEmail);
          });
        }
      }
    });

    group('Sentry messages', () {
      const searchText = 'Jane.Doe@Example.com';
      const logTag = '[RemoteProjectSearchDataSource]';
      late FakeSentryWrapper sentry;

      setUp(() {
        sentry = FakeSentryWrapper();
        AppLogger.setSentryWrapper(sentry);
      });

      tearDown(() => AppLogger.setSentryWrapper(null));

      String firstBreadcrumb() => sentry.breadcrumbs.first.message;

      String capturedLogMessage() =>
          (sentry.exceptions.single.contexts!['log'] as Map)['message']
              as String;

      test('a failed search logs the operation without the query', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.postgrest;
        supabaseWrapper.rpcErrorMessage = 'DB error';

        await expectLater(
          () => dataSource.fetchProjectsBySearchQuery(
            userId: 'user-1',
            query: searchText,
          ),
          throwsA(isA<supabase.PostgrestException>()),
        );

        expect(
          firstBreadcrumb(),
          startsWith('$logTag Supabase error while searching projects, code:'),
        );
        expectNoTextReachedSentry(sentry, searchText);
      });

      test('an unexpected search failure reaches Sentry without the query', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.socket;
        supabaseWrapper.rpcErrorMessage = 'Network error';

        await expectLater(
          () => dataSource.fetchProjectsBySearchQuery(
            userId: 'user-1',
            query: searchText,
          ),
          throwsA(isA<SocketException>()),
        );

        expect(
          capturedLogMessage(),
          startsWith('$logTag Unexpected error while searching projects, error type:'),
        );
        expectNoTextReachedSentry(sentry, searchText);
      });

      test('a failed save logs the operation without the term', () async {
        supabaseWrapper.shouldThrowOnUpsert = true;
        supabaseWrapper.upsertExceptionType = SupabaseExceptionType.postgrest;
        supabaseWrapper.upsertErrorMessage = 'DB error';

        await expectLater(
          () => dataSource.saveRecentProjectSearch(
            userId: 'user-1',
            searchTerm: searchText,
          ),
          throwsA(isA<supabase.PostgrestException>()),
        );

        expect(
          firstBreadcrumb(),
          startsWith(
            '$logTag Supabase error while saving recent project search, code:',
          ),
        );
        expectNoTextReachedSentry(sentry, searchText);
      });

      test('an unexpected save failure logs the operation without the term', () async {
        supabaseWrapper.shouldThrowOnUpsert = true;
        supabaseWrapper.upsertExceptionType = SupabaseExceptionType.socket;
        supabaseWrapper.upsertErrorMessage = 'Network error';

        await expectLater(
          () => dataSource.saveRecentProjectSearch(
            userId: 'user-1',
            searchTerm: searchText,
          ),
          throwsA(isA<SocketException>()),
        );

        expect(
          firstBreadcrumb(),
          startsWith(
            '$logTag Unexpected error while saving recent project search, error type:',
          ),
        );
        expectNoTextReachedSentry(sentry, searchText);
      });

      test('a failed recents fetch logs the code, not the echoed term', () async {
        supabaseWrapper.shouldThrowOnSelectMatch = true;
        supabaseWrapper.selectMatchExceptionType =
            SupabaseExceptionType.postgrest;
        supabaseWrapper.selectMatchErrorMessage = 'invalid input "$searchText"';

        await expectLater(
          () => dataSource.getRecentProjectSearches(userId: 'user-1'),
          throwsA(isA<supabase.PostgrestException>()),
        );

        expect(
          firstBreadcrumb(),
          startsWith(
            '$logTag Supabase error while fetching recent project searches',
          ),
        );
        expectNoTextReachedSentry(sentry, searchText);
      });

      test('an unexpected recents fetch failure logs only the type', () async {
        supabaseWrapper.shouldThrowOnSelectMatch = true;
        supabaseWrapper.selectMatchExceptionType = SupabaseExceptionType.socket;
        supabaseWrapper.selectMatchErrorMessage = 'reset "$searchText"';

        await expectLater(
          () => dataSource.getRecentProjectSearches(userId: 'user-1'),
          throwsA(isA<SocketException>()),
        );

        expect(
          firstBreadcrumb(),
          endsWith(', error type: SocketException'),
        );
        expectNoTextReachedSentry(sentry, searchText);
      });

      test('a failed suggestions fetch logs the code, not the echoed term', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.postgrest;
        supabaseWrapper.rpcErrorMessage = 'invalid input "$searchText"';

        await expectLater(
          () => dataSource.getProjectSearchSuggestions(userId: 'user-1'),
          throwsA(isA<supabase.PostgrestException>()),
        );

        expect(
          firstBreadcrumb(),
          startsWith(
            '$logTag Supabase error while fetching project search suggestions',
          ),
        );
        expectNoTextReachedSentry(sentry, searchText);
      });

      test('an unexpected suggestions failure logs only the type', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.socket;
        supabaseWrapper.rpcErrorMessage = 'reset "$searchText"';

        await expectLater(
          () => dataSource.getProjectSearchSuggestions(userId: 'user-1'),
          throwsA(isA<SocketException>()),
        );

        expect(
          firstBreadcrumb(),
          endsWith(', error type: SocketException'),
        );
        expectNoTextReachedSentry(sentry, searchText);
      });

      test('a failed delete logs the operation without the term', () async {
        supabaseWrapper.deleteMatchErrorBuilder = (table, filters) =>
            supabase.PostgrestException(
              message: 'update or delete violates a constraint',
              code: '23503',
              details: 'Key (search_term)=(${filters[DatabaseConstants.searchTermColumn]}) is still referenced',
            );

        await expectLater(
          () => dataSource.deleteRecentProjectSearch(
            userId: 'user-1',
            searchTerm: searchText,
          ),
          throwsA(isA<supabase.PostgrestException>()),
        );

        expect(
          firstBreadcrumb(),
          '$logTag Supabase error while deleting recent project search, code: 23503',
        );
        expectNoTextReachedSentry(sentry, searchText);
      });

      test('an unexpected delete failure logs the operation without the term', () async {
        supabaseWrapper.deleteMatchErrorBuilder = (table, filters) =>
            http.ClientException(
              'Connection reset',
              Uri.https('project.supabase.co', '/rest/v1/$table', {
                for (final filter in filters.entries)
                  filter.key: 'eq.${filter.value}',
              }),
            );

        await expectLater(
          () => dataSource.deleteRecentProjectSearch(
            userId: 'user-1',
            searchTerm: searchText,
          ),
          throwsA(isA<http.ClientException>()),
        );

        expect(
          firstBreadcrumb(),
          '$logTag Unexpected error while deleting recent project search, error type: ClientException',
        );
        expectNoTextReachedSentry(sentry, searchText);
      });
    });
  });
}
