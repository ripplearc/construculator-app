import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/domain/usecases/undo_company_name_usecase.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/testing/fake_company_letterhead_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../company_name_rows.dart';
import '../../../preview_test_module.dart';

void main() {
  late FakePowerSyncDatabaseWrapper phone;
  late FakeSupabaseWrapper supabase;
  late FakeCompanyLetterheadRepository company;
  late FakeSentEstimateRepository sent;

  setUp(() {
    phone = FakePowerSyncDatabaseWrapper();
    supabase = FakeSupabaseWrapper(clock: FakeClockImpl());
    supabase.setInternalUserId('user-1');
    company = FakeCompanyLetterheadRepository();
    sent = FakeSentEstimateRepository();
    Modular.init(
      PreviewTestModule(
        FakeAppBootstrapFactory.create(supabaseWrapper: supabase),
        FakeMarkupLinesRepository(),
      ),
    );
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(phone);
    Modular.replaceInstance<SupabaseWrapper>(supabase);
    Modular.replaceInstance<CompanyLetterheadRepository>(company);
    Modular.replaceInstance<SentEstimateRepository>(sent);
    phone.stubGetAll(companySql, [
      {'id': 'company-1'},
    ]);
  });

  tearDown(() {
    Modular.destroy();
    phone.dispose();
  });

  List<List<Object?>> writes() => [
    for (final call in phone.executeCalls) [call.sql, ...call.parameters],
  ];

  group('UndoCompanyNameUseCase', () {
    const change = CompanyNameChange(
      estimateId: 'current',
      name: 'Rivera',
      previousAccountName: null,
      previousName: null,
      otherPreviousNames: {
        'restored': 'Before',
        'renamed': 'Before',
        'sent': 'Before',
        'unchanged': 'Rivera',
      },
    );

    void seed() => phone.stubGetAll(estimatesSql, [
      row('current', companyName: 'Rivera', day: 9),
      row('restored', companyName: 'Rivera', day: 8),
      row('renamed', companyName: 'Reyes', day: 7),
      row('sent', companyName: 'Rivera', day: 6),
      row('unchanged', companyName: 'Rivera', day: 5),
      row('later', companyName: 'Rivera', day: 4),
    ]);

    test('restores only drafts that still hold the saved name', () async {
      company.result = const Right('Rivera');
      seed();
      sent.setSnapshot('sent', sentSnapshot());

      final result = await Modular.get<UndoCompanyNameUseCase>()(change);

      expect(result.getRightOrNull(), 1);
      expect(writes(), [
        [updateCompanySql, null, 'company-1'],
        [updateEstimateSql, null, 'current'],
        [updateEstimateSql, 'Before', 'restored'],
      ]);
    });

    test('leaves an account name that has changed since', () async {
      company.result = const Right('Reyes');
      seed();

      await Modular.get<UndoCompanyNameUseCase>()(change);

      expect(
        writes().map((write) => write.first),
        isNot(contains(updateCompanySql)),
      );
    });

    test('writes nothing when the account name cannot be read', () async {
      company.result = const Left(storageFailure);
      seed();

      final result = await Modular.get<UndoCompanyNameUseCase>()(change);

      expect(result.getLeftOrNull(), storageFailure);
      expect(phone.executeCalls, isEmpty);
    });

    test('writes nothing when a send cannot be checked', () async {
      seed();
      sent.failure = storageFailure;

      final result = await Modular.get<UndoCompanyNameUseCase>()(change);

      expect(result.getLeftOrNull(), storageFailure);
      expect(phone.executeCalls, isEmpty);
    });

    test('fails when the write fails', () async {
      seed();
      phone.writeTransactionError = Exception('disk');

      final result = await Modular.get<UndoCompanyNameUseCase>()(change);

      expect(result.getLeftOrNull(), storageFailure);
    });
  });
}
