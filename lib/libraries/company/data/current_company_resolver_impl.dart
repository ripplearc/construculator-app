import 'dart:async';
import 'dart:io';

import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/company/data/data_source/interfaces/local_current_company_data_source.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/company/domain/types/company_error_type.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/remote_failure_classifier.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Supabase-backed [CurrentCompanyResolver].
///
/// Calls the [DatabaseConstants.getMyCompanyIdRpcFunction] RPC (CA-710), or
/// [DatabaseConstants.ensureMyCompanyRpcFunction] at sign-in (CA-1262),
/// directly — there is exactly one caller-scoped value to fetch, so no
/// separate remote data-source layer sits in front of [SupabaseWrapper].
///
/// A non-null id is also kept on the device through a
/// [LocalCurrentCompanyDataSource], and read back from there when the RPC
/// cannot be reached, so a user who has signed in once still resolves with no
/// signal. The kept id answers only that one call: the next call asks the
/// backend again. A missing id is never kept.
///
/// PowerSync's sign-out clear skips local-only tables, so [clearCache] is the
/// only thing that empties the device table.
class CurrentCompanyResolverImpl implements CurrentCompanyResolver {
  final SupabaseWrapper _supabaseWrapper;
  final LocalCurrentCompanyDataSource _localDataSource;
  final ActiveUserProvider _activeUserProvider;
  static final _logger = AppLogger().tag('CurrentCompanyResolverImpl');

  bool _hasResolved = false;
  String? _cachedCompanyId;
  String? _sessionUserId;
  Future<Either<Failure, String?>>? _inFlight;
  static const _functionNotFoundCode = 'PGRST202';

  bool _isEnsurePending = false;
  int _cacheGeneration = 0;

  /// Creates a [CurrentCompanyResolverImpl].
  CurrentCompanyResolverImpl({
    required this._supabaseWrapper,
    required this._localDataSource,
    required this._activeUserProvider,
  });

  @override
  Future<Either<Failure, String?>> resolve() {
    _startSessionForCurrentUser();
    if (_hasResolved) {
      return Future.value(Right(_cachedCompanyId));
    }
    return _inFlight ??= _fetch(
      _cacheGeneration,
      createIfMissing: _isEnsurePending,
    );
  }

  @override
  Future<Either<Failure, String?>> resolveAfterSignIn() {
    _startSessionForCurrentUser();
    if (_hasResolved) {
      return Future.value(Right(_cachedCompanyId));
    }
    _isEnsurePending = true;
    return _inFlight ??= _fetch(_cacheGeneration, createIfMissing: true);
  }

  Future<Either<Failure, String?>> _fetch(
    int requestGeneration, {
    bool createIfMissing = false,
  }) async {
    final userId = _activeUserProvider.activeUserId;
    try {
      _logger.debug('Resolving current company id');
      final companyId = await _lookUpCompanyId(
        requestGeneration: requestGeneration,
        createIfMissing: createIfMissing,
      );

      // A stale fetch (clearCache ran while this one was in flight) must
      // not overwrite a newer caller's session, and a null result (the
      // signup step hasn't run yet) must not be cached permanently, since
      // either can resolve to a real id later in the same session.
      if (requestGeneration == _cacheGeneration) {
        if (companyId != null) {
          _cachedCompanyId = companyId;
          _hasResolved = true;
        }
        await _keepOnDevice(userId: userId, companyId: companyId);
      }
      return Right(companyId);
    } catch (e) {
      final failure = _handleError(e);
      final storedCompanyId = await _readStoredCompanyId(
        userId: userId,
        failure: failure,
      );
      if (storedCompanyId != null) {
        return Right(storedCompanyId);
      }
      return Left(failure);
    } finally {
      if (requestGeneration == _cacheGeneration) {
        _inFlight = null;
      }
    }
  }

  Future<String?> _lookUpCompanyId({
    required int requestGeneration,
    required bool createIfMissing,
  }) async {
    if (createIfMissing) {
      try {
        final companyId = await _supabaseWrapper.rpc<String?>(
          DatabaseConstants.ensureMyCompanyRpcFunction,
        );
        if (requestGeneration == _cacheGeneration) {
          _isEnsurePending = false;
        }
        return companyId;
      } on TimeoutException {
        rethrow;
      } on SocketException {
        rethrow;
      } catch (e) {
        _logEnsureFailure(e);
      }
    }
    return _supabaseWrapper.rpc<String?>(
      DatabaseConstants.getMyCompanyIdRpcFunction,
    );
  }

  void _logEnsureFailure(Object error) {
    final isFunctionNotDeployedYet =
        error is supabase.PostgrestException &&
        error.code == _functionNotFoundCode;
    if (isFunctionNotDeployedYet) {
      _logger.warning(
        'ensure_my_company is not on the server yet, using the lookup',
      );
      return;
    }
    _logger.remoteFailure(
      'Could not ensure the company exists: ${error.runtimeType}',
      error,
    );
  }

  void _startSessionForCurrentUser() {
    final userId = _activeUserProvider.activeUserId;
    if (_sessionUserId != userId) {
      _resetSession();
      _sessionUserId = userId;
    }
  }

  void _resetSession() {
    _hasResolved = false;
    _isEnsurePending = false;
    _cachedCompanyId = null;
    _inFlight = null;
    _cacheGeneration++;
  }

  Future<void> _keepOnDevice({
    required String? userId,
    required String? companyId,
  }) async {
    if (userId == null) return;
    try {
      if (companyId == null) {
        await _localDataSource.clearCompanyId();
      } else {
        await _localDataSource.saveCompanyId(
          userId: userId,
          companyId: companyId,
        );
      }
    } catch (_) {}
  }

  Future<String?> _readStoredCompanyId({
    required String? userId,
    required Failure failure,
  }) async {
    final isUnreachable =
        failure is CompanyFailure &&
        (failure.errorType == CompanyErrorType.connectionError ||
            failure.errorType == CompanyErrorType.timeoutError);
    if (userId == null || !isUnreachable) return null;
    try {
      return await _localDataSource.loadCompanyId(userId);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearCache() async {
    _resetSession();
    try {
      await _localDataSource.clearCompanyId();
    } catch (_) {
      // The data source already logged it. The in-memory state above is
      // already reset, so the next user is not served the old id.
    }
  }

  Failure _handleError(Object error) {
    if (error is TimeoutException) {
      _logger.warning(
        'Timeout error resolving current company id: '
        'duration=${error.duration}',
      );
      return const CompanyFailure(errorType: CompanyErrorType.timeoutError);
    }

    if (error is SocketException) {
      _logger.warning(
        'Connection error resolving current company id: '
        '${error.runtimeType}',
      );
      return const CompanyFailure(errorType: CompanyErrorType.connectionError);
    }

    if (error is supabase.PostgrestException) {
      _logger.remoteFailure(
        'PostgreSQL error resolving current company id: '
        'code=${error.code}',
        error,
      );
      return const CompanyFailure(
        errorType: CompanyErrorType.unexpectedDatabaseError,
      );
    }

    _logger.remoteFailure(
      'Unexpected error resolving current company id: ${error.runtimeType}',
      error,
    );
    return const CompanyFailure(errorType: CompanyErrorType.unexpectedError);
  }
}
