import 'package:construculator/libraries/powersync/data/connectors/supabase_powersync_connector.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/sentry_text_expectations.dart';

void main() {
  group('a project contact the phone uploads', () {
    final bootstrap = FakeAppBootstrapFactory.create();
    final server = bootstrap.supabaseWrapper as FakeSupabaseWrapper;
    late SupabasePowerSyncConnector connector;
    late FakePowerSyncDatabase phone;

    setUp(() {
      server
        ..reset()
        ..setCurrentUser(
          FakeUser(id: 'user-1', createdAt: '2026-12-01T00:00:00.000Z'),
        );
      phone = FakePowerSyncDatabase();
      // ignore: no_direct_instantiation, reason: the class under test
      connector = SupabasePowerSyncConnector(
        supabaseWrapper: server,
        envLoader: bootstrap.envLoader,
        clock: FakeClockImpl(),
        activeUserId: () => server.currentUser?.id,
      );
    });

    FakeCrudTransaction queue() {
      final transaction = FakeCrudTransaction([
        CrudEntry(1, UpdateType.put, 'project_contacts', 'contact-1', null, {
          'project_id': 'project-1',
          'name': 'Ana',
          'email': 'a@x.com',
        }),
      ]);
      phone.setNextTransaction(transaction);
      return transaction;
    }

    void refuseWith(PostgresErrorCode code) {
      server
        ..shouldThrowOnUpsert = true
        ..upsertExceptionType = SupabaseExceptionType.postgrest
        ..postgrestErrorCode = code;
    }

    test('is sent with a null for the role it does not have, so the last '
        'upload gives the role', () async {
      queue();

      await connector.uploadData(phone);

      final sent =
          server.getMethodCallsFor('upsert').single['data']
              as Map<String, dynamic>;
      expect(sent.containsKey('role'), isTrue);
      expect(sent['role'], isNull);
      expect(sent.containsKey('other_role'), isTrue);
      expect(sent['other_role'], isNull);
      expect(sent['name'], 'Ana');
      expect(sent['id'], 'contact-1');
    });

    for (final code in [
      PostgresErrorCode.uniqueViolation,
      PostgresErrorCode.checkViolation,
    ]) {
      test('is skipped when the server refuses it with a $code, so the queue '
          'is not blocked', () async {
        final sentry = captureSentryForThisTest();
        refuseWith(code);
        final transaction = queue();

        await connector.uploadData(phone);

        expect(transaction.isCompleted, isTrue);
        expect(
          sentry.exceptions.single.tags!['error_type'],
          'PostgrestException',
        );
      });
    }

    test('stays queued when the server cannot be reached', () async {
      refuseWith(PostgresErrorCode.connectionFailure);
      final transaction = queue();

      await expectLater(connector.uploadData(phone), throwsA(isA<Exception>()));

      expect(transaction.isCompleted, isFalse);
    });

    test(
      'that another table has refused as a duplicate still stays queued',
      () async {
        refuseWith(PostgresErrorCode.uniqueViolation);
        final transaction = FakeCrudTransaction([
          CrudEntry(1, UpdateType.put, 'projects', 'project-1', null, {
            'project_name': 'House',
          }),
        ]);
        phone.setNextTransaction(transaction);

        await expectLater(
          connector.uploadData(phone),
          throwsA(isA<Exception>()),
        );

        expect(transaction.isCompleted, isFalse);
      },
    );
  });
}
