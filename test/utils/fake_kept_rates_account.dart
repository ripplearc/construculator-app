import 'dart:convert';

import 'package:construculator/features/preview/data/data_source/interfaces/local_user_preferences_data_source.dart';
import 'package:construculator/features/preview/data/data_source/powersync_local_user_preferences_data_source.dart';
import 'package:construculator/features/preview/data/mappers/kept_markup_rates_mapper.dart';
import 'package:construculator/features/preview/data/repositories/kept_markup_rates_repository_impl.dart';
import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/repositories/kept_markup_rates_repository.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// A signed-in account for tests that run the real
/// [KeptMarkupRatesRepositoryImpl]: only the server, the phone's database and
/// its storage are fake.
class FakeKeptRatesAccount {
  static const _credentialId = 'credential-1';

  /// The fake server that holds the profile.
  final FakeAuthRepository server;

  /// The fake database of the phone.
  final FakePowerSyncDatabaseWrapper phone = FakePowerSyncDatabaseWrapper();

  final FakeAuthNotifier _authNotifier = FakeAuthNotifier();
  final FakeClockImpl _clock;

  /// Creates an account that keeps no rates.
  factory FakeKeptRatesAccount() {
    final clock = FakeClockImpl();
    return FakeKeptRatesAccount._(FakeAuthRepository(clock: clock), clock);
  }

  FakeKeptRatesAccount._(this.server, this._clock);

  /// Binds the repository over this account in the module of a test.
  void bindIn(Injector i) {
    final authManager = FakeAuthManager(
      authNotifier: _authNotifier,
      authRepository: server,
      wrapper: FakeSupabaseWrapper(clock: _clock),
      clock: _clock,
    );
    final credential = UserCredential(
      id: _credentialId,
      email: 'jane@example.com',
      metadata: {},
      createdAt: DateTime(2026, 1, 1),
    );
    server.setCurrentCredentials(credential);
    authManager.setCurrentCredential(credential);
    keep(KeptMarkupRates.none);
    i.addInstance<AuthManager>(authManager);
    i.addInstance<StorageService>(FakeStorageService());
    i.addInstance<PowerSyncDatabaseWrapper>(phone);
    i.addSingleton<LocalUserPreferencesDataSource>(
      PowerSyncLocalUserPreferencesDataSource.new,
    );
    i.addSingleton<KeptMarkupRatesRepository>(
      KeptMarkupRatesRepositoryImpl.new,
    );
  }

  /// Puts [rates] on the server and on the phone.
  void keep(KeptMarkupRates rates) {
    final preferences = {
      KeptMarkupRatesMapper.preferencesKey: KeptMarkupRatesMapper.toJson(rates),
    };
    server.setUserProfile(
      User(
        id: 'user-1',
        credentialId: _credentialId,
        email: 'jane@example.com',
        firstName: 'Jane',
        lastName: 'Smith',
        professionalRole: 'Estimator',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
        userStatus: UserProfileStatus.active,
        userPreferences: preferences,
      ),
    );
    phone.stubGetAll('SELECT user_preferences FROM users LIMIT 1', [
      {'user_preferences': jsonEncode(preferences)},
    ]);
  }

  /// The rates the server holds.
  KeptMarkupRates get rates => KeptMarkupRatesMapper.fromJson(
    server
        .storedProfileOf(_credentialId)
        ?.userPreferences[KeptMarkupRatesMapper.preferencesKey],
  );

  /// Closes what the fakes hold open.
  void dispose() => _authNotifier.dispose();
}
