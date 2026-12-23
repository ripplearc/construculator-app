import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';

/// A phone that has the user's company, so a company name can be saved on it.
FakePowerSyncDatabaseWrapper phoneWithCompany() {
  // ignore: no_direct_instantiation, reason: the fake at the database boundary
  final phone = FakePowerSyncDatabaseWrapper();
  phone.stubGetAll('SELECT id FROM companies LIMIT 1', [
    {'id': 'company-1'},
  ]);
  return phone;
}

/// The names written to the user's account on [phone].
List<Object?> savedAccountNames(FakePowerSyncDatabaseWrapper phone) => [
  for (final call in phone.executeCalls)
    if (call.sql.startsWith('UPDATE companies')) call.parameters.first,
];
