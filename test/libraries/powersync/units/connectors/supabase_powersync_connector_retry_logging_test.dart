import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/sentry_text_expectations.dart';

void main() {
  final bootstrap = FakeAppBootstrapFactory.create();
  final fakeSupabase = bootstrap.supabaseWrapper as FakeSupabaseWrapper;
  late PowerSyncBackendConnector connector;

  setUp(() {
    Modular.init(_AppModule(bootstrap));
    connector = Modular.get<PowerSyncBackendConnector>();
  });

  tearDown(() {
    fakeSupabase.reset();
    Modular.destroy();
  });

  Future<void> uploadFailingWith(PostgresErrorCode code) {
    fakeSupabase
      ..shouldThrowOnUpsert = true
      ..upsertExceptionType = SupabaseExceptionType.postgrest
      ..upsertErrorMessage = textQuotingEmail
      ..postgrestErrorCode = code;
    final database = FakePowerSyncDatabase()
      ..setNextTransaction(
        FakeCrudTransaction([
          CrudEntry(1, UpdateType.put, 'projects', 'row-1', null, {
            'id': 'row-1',
          }),
        ]),
      );
    return connector.uploadData(database);
  }

  group('uploadData, when the upload will be retried', () {
    test('a server error sends one Sentry event without its text', () async {
      final sentry = captureSentryForThisTest();

      await expectLater(
        uploadFailingWith(PostgresErrorCode.unknownError),
        throwsA(isA<supabase.PostgrestException>()),
      );

      expect(sentry.exceptions.map((call) => call.exception.toString()), [
        'PostgrestException',
      ]);
      expect(
        sentry.exceptions.single.contexts!['log']['message'],
        contains('Transient error during upload: PostgrestException.'),
      );
      expectNoTextReachedSentry(sentry, leakedEmail);
    });

    test('a lost connection sends no Sentry event', () async {
      final sentry = captureSentryForThisTest();

      await expectLater(
        uploadFailingWith(PostgresErrorCode.connectionFailure),
        throwsA(isA<supabase.PostgrestException>()),
      );

      expect(sentry.exceptions, isEmpty);
      expect(sentry.breadcrumbs.map((crumb) => crumb.message), [
        contains('Transient error during upload: PostgrestException.'),
      ]);
      expectNoTextReachedSentry(sentry, leakedEmail);
    });
  });
}

class _AppModule extends Module {
  final AppBootstrap appBootstrap;
  _AppModule(this.appBootstrap);

  @override
  List<Module> get imports => [PowerSyncModule(appBootstrap)];

  @override
  void binds(Injector i) {
    i.addLazySingleton<ActiveUserProvider>(
      () => FakeActiveUserProvider(userIdOf: () => 'user-1'),
    );
  }
}
