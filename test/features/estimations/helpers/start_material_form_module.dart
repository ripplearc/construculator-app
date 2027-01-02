import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_your_rates_database.dart';
import '../../../utils/start_test_session.dart';

/// Starts the estimation module for one test of the Material form, signed in
/// to the company `company-1`, and removes it when the test ends.
///
/// Returns the fakes behind the form: `server` for Supabase and `phone` for the
/// database on the phone. Both start empty.
({FakeSupabaseWrapper server, FakeYourRatesDatabase phone})
startMaterialFormModule() {
  final clock = FakeClockImpl();
  final server = FakeSupabaseWrapper(clock: clock)
    ..setRpcResponse(DatabaseConstants.getMyCompanyIdRpcFunction, 'company-1');
  final phone = FakeYourRatesDatabase();
  Modular.init(
    EstimationModule(FakeAppBootstrapFactory.create(supabaseWrapper: server)),
  );
  addTearDown(Modular.destroy);
  startTestSession();
  Modular.replaceInstance<StorageService>(FakeStorageService());
  Modular.replaceInstance<PowerSyncDatabaseWrapper>(phone);
  Modular.replaceInstance<AuthRepository>(
    FakeAuthRepository(clock: clock)..setCurrentCredentials(
      UserCredential(
        id: 'account-1',
        email: 'a@example.com',
        metadata: const {},
        createdAt: DateTime(2026),
      ),
    ),
  );
  return (server: server, phone: phone);
}
