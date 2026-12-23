import 'dart:convert';

import 'package:construculator/features/preview/data/data_source/interfaces/local_user_preferences_data_source.dart';
import 'package:construculator/features/preview/data/mappers/kept_markup_rates_mapper.dart';
import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/repositories/kept_markup_rates_repository.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';

/// [KeptMarkupRatesRepository] over the signed-in profile and the user space
/// of the phone, which a sign-out or a change of user empties.
///
/// Rates are offered from the phone's synced copy of the profile, so they
/// show with no signal. A send reads the profile from the server first.
///
/// What a visit changes is recorded on the phone without waiting for the
/// network. Sends run one after the other, so an older one cannot land over a
/// newer one.
///
/// A write sends only the `markup` key and the server merges it into
/// `user_preferences`, so the other keys cannot be overwritten. The server
/// replaces the whole key, so a write starts from the profile read just
/// before it, to carry over the tab it does not change.
class KeptMarkupRatesRepositoryImpl implements KeptMarkupRatesRepository {
  static final _logger = AppLogger().tag('KeptMarkupRatesRepositoryImpl');

  static const _unsentKey = 'preview.markup_unsent';
  static const _visitKeyPrefix = 'preview.markup_visit.';

  final AuthManager _authManager;
  final StorageService _userSpace;
  final LocalUserPreferencesDataSource _preferences;
  final Map<_Lane, Future<void>> _lastInLane = {};

  /// Creates a repository that writes through [authManager], reads the phone's
  /// profile from [preferences] and holds unsent rates in [userSpace].
  KeptMarkupRatesRepositoryImpl(
    this._authManager,
    this._userSpace,
    this._preferences,
  );

  @override
  Future<Either<Failure, KeptMarkupRates>> getKeptRates() async {
    try {
      final text = await _preferences.loadUserPreferences();
      final json = text == null ? null : jsonDecode(text);
      final stored = KeptMarkupRatesMapper.fromJson(
        json is Map ? json[KeptMarkupRatesMapper.preferencesKey] : null,
      );
      final unsent = await _read(_unsentKey);
      return Right(unsent == null ? stored : stored.keeping(unsent));
    } catch (e, stack) {
      _logger.error('Failed to read the kept markup rates', e, stack);
      return Left(UnexpectedFailure());
    }
  }

  @override
  Future<Either<Failure, void>> sendUnsentRates() =>
      _inOrder(_Lane.send, () async {
        try {
          final unsent = await _read(_unsentKey);
          if (unsent == null) return const Right(null);
          return (await _profile()).fold(
            Left.new,
            (user) => _send(_ratesOf(user), unsent),
          );
        } catch (e, stack) {
          _logger.error('Failed to send the unsent markup rates', e, stack);
          return Left(UnexpectedFailure());
        }
      });

  @override
  Future<Either<Failure, void>> holdVisit(
    String estimationId,
    KeptMarkupRates applied,
  ) => _inOrder(_Lane.record, () async {
    try {
      final key = '$_visitKeyPrefix$estimationId';
      if (await _read(key) == null) await _save(key, applied);
      return const Right(null);
    } catch (e, stack) {
      _logger.error('Failed to record the markup visit', e, stack);
      return Left(UnexpectedFailure());
    }
  });

  @override
  Future<Either<Failure, void>> keepVisit(
    String estimationId,
    KeptMarkupRates applied,
  ) async {
    try {
      await _inOrder(_Lane.record, () => _endVisit(estimationId, applied));
    } catch (e, stack) {
      _logger.error('Failed to keep the markup rates', e, stack);
      return Left(UnexpectedFailure());
    }
    return sendUnsentRates();
  }

  Future<void> _endVisit(String estimationId, KeptMarkupRates applied) async {
    final key = '$_visitKeyPrefix$estimationId';
    final before = await _read(key);
    if (before == null) return;

    if (before != applied) {
      final unsent = await _read(_unsentKey) ?? KeptMarkupRates.none;
      final next = unsent.keeping(applied);
      if (next != KeptMarkupRates.none) await _save(_unsentKey, next);
    }
    await _userSpace.removeData(key);
  }

  Future<Either<Failure, void>> _send(
    KeptMarkupRates stored,
    KeptMarkupRates unsent,
  ) async {
    final next = stored.keeping(unsent);
    if (next != stored) {
      final result = await _authManager.mergeUserPreference(
        KeptMarkupRatesMapper.preferencesKey,
        KeptMarkupRatesMapper.toJson(next),
      );
      if (!result.isSuccess) return Left(_failureOf(result.errorType));
      if (result.data == null) return Left(UserNotFoundFailure());
    }
    await _inOrder(_Lane.record, () async {
      if (await _read(_unsentKey) == unsent) {
        await _userSpace.removeData(_unsentKey);
      }
    });
    return const Right(null);
  }

  Future<T> _inOrder<T>(_Lane lane, Future<T> Function() task) {
    final previous = _lastInLane[lane];
    final next = previous == null ? task() : previous.then((_) => task());
    _lastInLane[lane] = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<KeptMarkupRates?> _read(String key) async {
    final text = await _userSpace.getData<String>(key);
    return text == null
        ? null
        : KeptMarkupRatesMapper.fromJson(jsonDecode(text));
  }

  Future<void> _save(String key, KeptMarkupRates rates) => _userSpace
      .saveData<String>(key, jsonEncode(KeptMarkupRatesMapper.toJson(rates)));

  Future<Either<Failure, User>> _profile() async {
    final credentialId = _authManager.getCurrentCredentials().data?.id;
    if (credentialId == null) return Left(UserNotFoundFailure());

    final result = await _authManager.getUserProfile(credentialId);
    if (!result.isSuccess) return Left(_failureOf(result.errorType));
    final user = result.data;
    return user == null ? Left(UserNotFoundFailure()) : Right(user);
  }

  static Failure _failureOf(AuthErrorType? errorType) =>
      AuthFailure(errorType: errorType ?? AuthErrorType.serverError);

  static KeptMarkupRates _ratesOf(User user) => KeptMarkupRatesMapper.fromJson(
    user.userPreferences[KeptMarkupRatesMapper.preferencesKey],
  );
}

enum _Lane { record, send }
