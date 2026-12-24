import 'package:async/async.dart';
import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/company/company_library_module.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/domain/types/company_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';

class _TestModule extends Module {
  final AppBootstrap appBootstrap;

  _TestModule(this.appBootstrap);

  @override
  List<Module> get imports => [CompanyLibraryModule(appBootstrap)];
}

void main() {
  const selectSql = 'SELECT id, letterhead_name FROM companies LIMIT 1';
  const storageFailure = CompanyFailure(
    errorType: CompanyErrorType.unexpectedDatabaseError,
  );

  late FakePowerSyncDatabaseWrapper phone;
  late CompanyLetterheadRepository repository;

  setUpAll(() {
    phone = FakePowerSyncDatabaseWrapper();
  });

  setUp(() {
    Modular.init(_TestModule(FakeAppBootstrapFactory.create()));
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(phone);
    repository = Modular.get<CompanyLetterheadRepository>();
  });

  tearDown(() {
    Modular.destroy();
    phone.reset();
  });

  tearDownAll(() {
    phone.dispose();
  });

  void seedCompany({String? name}) {
    phone.stubGetAll(selectSql, [
      {'id': 'company-1', 'letterhead_name': name},
    ]);
  }

  group('watchName', () {
    test('emits no name until one is chosen, then each new one once', () async {
      phone.emitWatch(selectSql, []);
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final names = StreamQueue(repository.watchName());

      expect((await names.next).getRightOrNull(), isNull);
      phone.emitWatch(selectSql, [
        {'id': 'company-1', 'letterhead_name': 'Rivera Drywall'},
      ]);
      expect((await names.next).getRightOrNull(), 'Rivera Drywall');
      phone.emitWatch(selectSql, [
        {'id': 'company-1', 'letterhead_name': 'Rivera Drywall'},
      ]);
      phone.emitWatch(selectSql, [
        {'id': 'company-1', 'letterhead_name': 'Rivera & Sons'},
      ]);
      expect((await names.next).getRightOrNull(), 'Rivera & Sons');
      await names.cancel();
    });

    test('a watch error becomes a failure', () async {
      phone.emitWatch(selectSql, []);
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final names = StreamQueue(repository.watchName());
      await names.next;

      phone.emitWatchError(selectSql, Exception('disk'));

      expect((await names.next).getLeftOrNull(), storageFailure);
      await names.cancel();
    });
  });

  group('getName', () {
    test('reads the chosen name', () async {
      seedCompany(name: 'Rivera Drywall');

      expect((await repository.getName()).getRightOrNull(), 'Rivera Drywall');
    });

    test('reads no name when the phone has no company', () async {
      phone.stubGetAll(selectSql, []);

      final result = await repository.getName();

      expect(result.isRight(), isTrue);
      expect(result.getRightOrNull(), isNull);
    });

    test('a failed read becomes a failure', () async {
      phone.getAllError = Exception('disk');

      expect((await repository.getName()).getLeftOrNull(), storageFailure);
    });
  });

  group('saveName', () {
    test('writes the trimmed name on the synced company', () async {
      seedCompany();

      final result = await repository.saveName('  Rivera Drywall  ');

      expect(result.isRight(), isTrue);
      expect(
        phone.executeCalls.single.sql,
        'UPDATE companies SET letterhead_name = ? WHERE id = ?',
      );
      expect(phone.executeCalls.single.parameters, [
        'Rivera Drywall',
        'company-1',
      ]);
    });

    test('a blank name is not written', () async {
      seedCompany();

      final result = await repository.saveName('   ');

      expect(result.getLeftOrNull(), storageFailure);
      expect(phone.executeCalls, isEmpty);
    });

    test('fails when the phone has no company yet', () async {
      phone.stubGetAll(selectSql, []);

      final result = await repository.saveName('Rivera Drywall');

      expect(result.getLeftOrNull(), storageFailure);
      expect(phone.executeCalls, isEmpty);
    });

    test('a failed write becomes a failure', () async {
      seedCompany();
      phone.executeError = Exception('disk');

      final result = await repository.saveName('Rivera Drywall');

      expect(result.getLeftOrNull(), storageFailure);
    });
  });
}
