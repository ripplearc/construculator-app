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
}
